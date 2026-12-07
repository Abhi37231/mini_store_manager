import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/cart_item.dart';
import '../models/sale_transaction.dart';
import '../utils/formatters.dart';

/// Handles billing checkout, bill editing/deletion, and sales history queries in Firestore.
class BillingService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  String get _uid {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      throw Exception('User must be signed in to access billing.');
    }
    return uid;
  }

  CollectionReference<Map<String, dynamic>> get _productsRef =>
      _firestore.collection('users').doc(_uid).collection('products');

  CollectionReference<Map<String, dynamic>> get _salesRef =>
      _firestore.collection('users').doc(_uid).collection('sales');

  DocumentReference<Map<String, dynamic>> get _counterDocRef => _firestore
      .collection('users')
      .doc(_uid)
      .collection('metadata')
      .doc('billing');

  /// Streams all completed sales ordered from newest to oldest.
  Stream<List<SaleTransaction>> watchSales() {
    return _salesRef
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs
              .map((doc) => SaleTransaction.fromMap(doc.id, doc.data()))
              .toList();
        });
  }

  /// Completes a sale inside an atomic Firestore transaction:
  /// 1. Generates sequential bill numbers like INV-001, INV-002, INV-003.
  /// 2. Verifies live stock for every cart item.
  /// 3. Deducts sold quantities from inventory.
  /// 4. Saves the bill record in users/{uid}/sales with discount & GST breakdown.
  Future<SaleTransaction> completeSale({
    required List<CartItem> cartItems,
    String customerName = 'Walk-in Customer',
    double discountAmount = 0.0,
    double billTaxPercent = 0.0,
    bool isPaid = true,
  }) async {
    if (cartItems.isEmpty) {
      throw Exception('Cart is empty.');
    }

    final cleanCustomer = customerName.trim().isEmpty
        ? 'Walk-in Customer'
        : customerName.trim();

    final now = DateTime.now();
    final saleDocRef = _salesRef.doc();

    final subtotal = cartItems.fold<double>(
      0.0,
      (sum, item) => sum + item.baseAmount,
    );

    final safeDiscount = discountAmount.clamp(0.0, subtotal);

    // Group item-level GST rates (e.g. "GST at 5%" -> 5.00)
    final taxSummary = <String, double>{};
    double totalItemTax = 0.0;

    for (final item in cartItems) {
      if (item.taxPercent > 0) {
        final label = 'GST at ${Formatters.quantity(item.taxPercent)}%';
        taxSummary[label] = (taxSummary[label] ?? 0.0) + item.taxAmount;
        totalItemTax += item.taxAmount;
      }
    }

    // Optional bill-level GST applied on (subtotal - discount)
    double billTaxAmount = 0.0;
    if (billTaxPercent > 0) {
      final taxableBase = (subtotal - safeDiscount).clamp(0.0, double.infinity);
      billTaxAmount = taxableBase * (billTaxPercent / 100.0);
      final label = 'Bill GST (${Formatters.quantity(billTaxPercent)}%)';
      taxSummary[label] = (taxSummary[label] ?? 0.0) + billTaxAmount;
    }

    final totalTax = totalItemTax + billTaxAmount;
    final grandTotal = (subtotal - safeDiscount + totalTax).clamp(
      0.0,
      double.infinity,
    );

    final saleItems = cartItems
        .map(
          (item) => SaleItem(
            productId: item.product.id,
            name: item.product.name,
            unit: item.product.unit,
            originalPrice: item.product.price,
            unitPrice: item.unitPrice,
            quantity: item.quantity,
            taxPercent: item.taxPercent,
            taxAmount: item.taxAmount,
            lineTotal: item.lineTotal,
          ),
        )
        .toList();

    final existingCountSnap = await _salesRef.count().get();
    final existingCount = existingCountSnap.count ?? 0;

    late String billNumber;

    await _firestore.runTransaction((transaction) async {
      final counterSnap = await transaction.get(_counterDocRef);
      final lastNumber = counterSnap.exists
          ? ((counterSnap.data()?['lastBillNumber'] as num?)?.toInt() ?? 0)
          : existingCount;
      final nextNumber = lastNumber + 1;
      billNumber = 'INV-${nextNumber.toString().padLeft(3, '0')}';

      final snapshots = <String, DocumentSnapshot<Map<String, dynamic>>>{};
      for (final item in cartItems) {
        final docRef = _productsRef.doc(item.product.id);
        final snap = await transaction.get(docRef);
        if (!snap.exists) {
          throw Exception('${item.product.name} no longer exists.');
        }
        final available = (snap.data()?['quantity'] as num?)?.toDouble() ?? 0.0;
        if (available + 1e-9 < item.quantity) {
          throw Exception(
            'Not enough stock for ${item.product.name} (Available: $available ${item.product.unit}).',
          );
        }
        snapshots[item.product.id] = snap;
      }

      for (final item in cartItems) {
        final snap = snapshots[item.product.id]!;
        final available = (snap.data()?['quantity'] as num?)?.toDouble() ?? 0.0;
        final updatedQty = double.parse(
          (available - item.quantity)
              .clamp(0.0, double.infinity)
              .toStringAsFixed(3),
        );
        transaction.update(_productsRef.doc(item.product.id), {
          'quantity': updatedQty,
        });
      }

      transaction.set(
        _counterDocRef,
        {'lastBillNumber': nextNumber},
        SetOptions(merge: true),
      );
      transaction.set(saleDocRef, {
        'billNumber': billNumber,
        'customerName': cleanCustomer,
        'items': saleItems.map((e) => e.toMap()).toList(),
        'subtotal': subtotal,
        'discountAmount': safeDiscount,
        'taxAmount': totalTax,
        'taxSummary': taxSummary,
        'totalAmount': grandTotal,
        'isPaid': isPaid,
        'createdAt': Timestamp.fromDate(now),
      });
    });

    return SaleTransaction(
      id: saleDocRef.id,
      billNumber: billNumber,
      customerName: cleanCustomer,
      items: saleItems,
      subtotal: subtotal,
      discountAmount: safeDiscount,
      taxAmount: totalTax,
      taxSummary: taxSummary,
      totalAmount: grandTotal,
      isPaid: isPaid,
      createdAt: now,
    );
  }

  /// Updates an existing bill and adjusts product stock by the quantity difference.
  Future<void> updateSale({
    required SaleTransaction originalSale,
    required String customerName,
    required List<SaleItem> updatedItems,
    double? discountAmount,
    bool? isPaid,
  }) async {
    if (updatedItems.isEmpty) {
      throw Exception('A bill must contain at least one item.');
    }

    final cleanCustomer = customerName.trim().isEmpty
        ? 'Walk-in Customer'
        : customerName.trim();

    final newSubtotal = updatedItems.fold<double>(
      0.0,
      (sum, item) => sum + (item.unitPrice * item.quantity),
    );
    final newDiscount = (discountAmount ?? originalSale.discountAmount).clamp(
      0.0,
      newSubtotal,
    );

    final newTaxSummary = <String, double>{};
    double newItemTax = 0.0;
    for (final item in updatedItems) {
      if (item.taxPercent > 0) {
        final itemTax = (item.unitPrice * item.quantity) * (item.taxPercent / 100);
        final label = 'GST at ${Formatters.quantity(item.taxPercent)}%';
        newTaxSummary[label] = (newTaxSummary[label] ?? 0.0) + itemTax;
        newItemTax += itemTax;
      }
    }

    final newTotal = (newSubtotal - newDiscount + newItemTax).clamp(
      0.0,
      double.infinity,
    );

    final oldQtyByProduct = <String, double>{};
    for (final item in originalSale.items) {
      oldQtyByProduct[item.productId] =
          (oldQtyByProduct[item.productId] ?? 0.0) + item.quantity;
    }

    final newQtyByProduct = <String, double>{};
    for (final item in updatedItems) {
      newQtyByProduct[item.productId] =
          (newQtyByProduct[item.productId] ?? 0.0) + item.quantity;
    }

    final allProductIds = <String>{
      ...oldQtyByProduct.keys,
      ...newQtyByProduct.keys,
    };

    await _firestore.runTransaction((transaction) async {
      final productSnapshots =
          <String, DocumentSnapshot<Map<String, dynamic>>>{};

      for (final productId in allProductIds) {
        if (productId.isEmpty) continue;
        final snap = await transaction.get(_productsRef.doc(productId));
        if (!snap.exists) continue;

        final oldQty = oldQtyByProduct[productId] ?? 0.0;
        final newQty = newQtyByProduct[productId] ?? 0.0;
        final extraNeeded = newQty - oldQty;
        final available = (snap.data()?['quantity'] as num?)?.toDouble() ?? 0.0;

        if (extraNeeded > 0 && available + 1e-9 < extraNeeded) {
          final productName = (snap.data()?['name'] ?? 'Product').toString();
          throw Exception(
            'Not enough stock for $productName to increase quantity.',
          );
        }
        productSnapshots[productId] = snap;
      }

      for (final entry in productSnapshots.entries) {
        final productId = entry.key;
        final snap = entry.value;
        final oldQty = oldQtyByProduct[productId] ?? 0.0;
        final newQty = newQtyByProduct[productId] ?? 0.0;
        final delta = newQty - oldQty;
        if (delta.abs() < 1e-9) continue;

        final available = (snap.data()?['quantity'] as num?)?.toDouble() ?? 0.0;
        final updatedStock = double.parse(
          (available - delta).clamp(0.0, double.infinity).toStringAsFixed(3),
        );
        transaction.update(_productsRef.doc(productId), {
          'quantity': updatedStock,
        });
      }

      transaction.update(_salesRef.doc(originalSale.id), {
        'customerName': cleanCustomer,
        'items': updatedItems.map((e) => e.toMap()).toList(),
        'subtotal': newSubtotal,
        'discountAmount': newDiscount,
        'taxAmount': newItemTax,
        'taxSummary': newTaxSummary,
        'totalAmount': newTotal,
        'isPaid': isPaid ?? originalSale.isPaid,
      });
    });
  }

  /// Deletes a bill from Firestore and optionally restores sold quantities to stock.
  Future<void> deleteSale(
    SaleTransaction sale, {
    bool restoreStock = true,
  }) async {
    await _firestore.runTransaction((transaction) async {
      final productSnapshots =
          <String, DocumentSnapshot<Map<String, dynamic>>>{};

      if (restoreStock) {
        for (final item in sale.items) {
          if (item.productId.isEmpty) continue;
          final snap = await transaction.get(_productsRef.doc(item.productId));
          if (snap.exists) {
            productSnapshots[item.productId] = snap;
          }
        }

        for (final item in sale.items) {
          final snap = productSnapshots[item.productId];
          if (snap == null) continue;
          final available =
              (snap.data()?['quantity'] as num?)?.toDouble() ?? 0.0;
          final restoredQty = double.parse(
            (available + item.quantity).toStringAsFixed(3),
          );
          transaction.update(_productsRef.doc(item.productId), {
            'quantity': restoredQty,
          });
        }
      }

      transaction.delete(_salesRef.doc(sale.id));
    });
  }
}
