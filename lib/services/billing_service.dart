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

  CollectionReference<Map<String, dynamic>> get _customersRef =>
      _firestore.collection('users').doc(_uid).collection('customers');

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
    String customerPhone = '',
    double discountAmount = 0.0,
    double billTaxPercent = 0.0,
    bool isPaid = true,
    String paymentMethod = 'Cash',
  }) async {
    if (cartItems.isEmpty) {
      throw Exception('Cart is empty.');
    }

    final cleanCustomer = customerName.trim().isEmpty
        ? 'Walk-in Customer'
        : customerName.trim();
    final cleanPhone = customerPhone.trim().replaceAll(RegExp(r'\s+'), '');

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

      final initialPaid = isPaid ? grandTotal : 0.0;
      final initialPayments = isPaid
          ? [
              PaymentEntry(
                amount: grandTotal,
                method: paymentMethod,
                paidAt: now,
              ),
            ]
          : <PaymentEntry>[];

      transaction.set(saleDocRef, {
        'billNumber': billNumber,
        'customerName': cleanCustomer,
        'customerPhone': cleanPhone,
        'items': saleItems.map((e) => e.toMap()).toList(),
        'subtotal': subtotal,
        'discountAmount': safeDiscount,
        'taxAmount': totalTax,
        'taxSummary': taxSummary,
        'totalAmount': grandTotal,
        'paidAmount': initialPaid,
        'isPaid': isPaid,
        'paymentMethod': paymentMethod,
        'payments': initialPayments.map((e) => e.toMap()).toList(),
        'createdAt': Timestamp.fromDate(now),
      });

      if (cleanPhone.isNotEmpty) {
        transaction.set(_customersRef.doc(cleanPhone), {
          'name': cleanCustomer,
          'phone': cleanPhone,
          'createdAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
    });

    final initialPaid = isPaid ? grandTotal : 0.0;
    final initialPayments = isPaid
        ? [
            PaymentEntry(
              amount: grandTotal,
              method: paymentMethod,
              paidAt: now,
            ),
          ]
        : <PaymentEntry>[];

    return SaleTransaction(
      id: saleDocRef.id,
      billNumber: billNumber,
      customerName: cleanCustomer,
      customerPhone: cleanPhone,
      items: saleItems,
      subtotal: subtotal,
      discountAmount: safeDiscount,
      taxAmount: totalTax,
      taxSummary: taxSummary,
      totalAmount: grandTotal,
      paidAmount: initialPaid,
      isPaid: isPaid,
      paymentMethod: paymentMethod,
      payments: initialPayments,
      createdAt: now,
    );
  }

  /// Updates an existing bill and adjusts product stock by the quantity difference.
  Future<void> updateSale({
    required SaleTransaction originalSale,
    required String customerName,
    String? customerPhone,
    required List<SaleItem> updatedItems,
    double? discountAmount,
    bool? isPaid,
    String? paymentMethod,
  }) async {
    if (updatedItems.isEmpty) {
      throw Exception('A bill must contain at least one item.');
    }

    final cleanCustomer = customerName.trim().isEmpty
        ? 'Walk-in Customer'
        : customerName.trim();
    final cleanPhone = (customerPhone ?? originalSale.customerPhone)
        .trim()
        .replaceAll(RegExp(r'\s+'), '');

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

      final nextIsPaid = isPaid ?? originalSale.isPaid;
      final nextMethod = paymentMethod ?? originalSale.paymentMethod;
      final double nextPaidAmount;
      final List<PaymentEntry> nextPayments;

      if (!nextIsPaid) {
        // Switching to Unpaid clears paidAmount & payments so due shows under customer.
        nextPaidAmount = 0.0;
        nextPayments = [];
      } else {
        nextPaidAmount = newTotal;
        nextPayments = [
          PaymentEntry(
            amount: newTotal,
            method: nextMethod,
            paidAt: originalSale.isPaid ? originalSale.createdAt : DateTime.now(),
          ),
        ];
      }

      transaction.update(_salesRef.doc(originalSale.id), {
        'customerName': cleanCustomer,
        'customerPhone': cleanPhone,
        'items': updatedItems.map((e) => e.toMap()).toList(),
        'subtotal': newSubtotal,
        'discountAmount': newDiscount,
        'taxAmount': newItemTax,
        'taxSummary': newTaxSummary,
        'totalAmount': newTotal,
        'paidAmount': nextPaidAmount,
        'isPaid': nextIsPaid,
        'paymentMethod': nextMethod,
        'payments': nextPayments.map((e) => e.toMap()).toList(),
      });
    });
  }

  /// Creates a separate Dues Payment bill/receipt (PAY-001, PAY-002...)
  /// without altering the customer's original unpaid purchase bills.
  Future<SaleTransaction> createDuePaymentBill({
    required String customerName,
    required String customerPhone,
    required double amount,
    required String paymentMethod,
    String itemLabel = 'Pending Dues Payment',
  }) async {
    if (amount <= 0) {
      throw Exception('Payment amount must be greater than 0.');
    }

    final cleanCustomer = customerName.trim().isEmpty
        ? 'Walk-in Customer'
        : customerName.trim();
    final cleanPhone = customerPhone.trim().replaceAll(RegExp(r'\s+'), '');
    final cleanAmount = double.parse(amount.toStringAsFixed(2));
    final now = DateTime.now();
    final saleDocRef = _salesRef.doc();

    final paymentItem = SaleItem(
      productId: '',
      name: itemLabel,
      unit: 'payment',
      originalPrice: cleanAmount,
      unitPrice: cleanAmount,
      quantity: 1,
      lineTotal: cleanAmount,
    );
    final paymentEntry = PaymentEntry(
      amount: cleanAmount,
      method: paymentMethod,
      paidAt: now,
    );

    late String billNumber;

    await _firestore.runTransaction((transaction) async {
      final counterSnap = await transaction.get(_counterDocRef);
      final lastDueNumber = counterSnap.exists
          ? ((counterSnap.data()?['lastDueBillNumber'] as num?)?.toInt() ?? 0)
          : 0;
      final nextDueNumber = lastDueNumber + 1;
      billNumber = 'PAY-${nextDueNumber.toString().padLeft(3, '0')}';

      transaction.set(
        _counterDocRef,
        {'lastDueBillNumber': nextDueNumber},
        SetOptions(merge: true),
      );

      transaction.set(saleDocRef, {
        'billNumber': billNumber,
        'customerName': cleanCustomer,
        'customerPhone': cleanPhone,
        'items': [paymentItem.toMap()],
        'subtotal': cleanAmount,
        'discountAmount': 0.0,
        'taxAmount': 0.0,
        'taxSummary': <String, double>{},
        'totalAmount': cleanAmount,
        'paidAmount': cleanAmount,
        'isPaid': true,
        'paymentMethod': paymentMethod,
        'isDuePayment': true,
        'payments': [paymentEntry.toMap()],
        'createdAt': Timestamp.fromDate(now),
      });
    });

    return SaleTransaction(
      id: saleDocRef.id,
      billNumber: billNumber,
      customerName: cleanCustomer,
      customerPhone: cleanPhone,
      items: [paymentItem],
      subtotal: cleanAmount,
      totalAmount: cleanAmount,
      paidAmount: cleanAmount,
      isPaid: true,
      paymentMethod: paymentMethod,
      isDuePayment: true,
      payments: [paymentEntry],
      createdAt: now,
    );
  }

  /// Marks a single bill as fully Paid with the chosen payment method.
  Future<void> markAsPaid(
    String saleId, {
    String paymentMethod = 'Cash',
  }) async {
    final now = DateTime.now();
    await _firestore.runTransaction((transaction) async {
      final docRef = _salesRef.doc(saleId);
      final snap = await transaction.get(docRef);
      if (!snap.exists) return;

      final sale = SaleTransaction.fromMap(snap.id, snap.data()!);
      final remaining = sale.pendingAmount;
      final updatedPayments = [...sale.payments];
      if (remaining > 0.005) {
        updatedPayments.add(
          PaymentEntry(
            amount: remaining,
            method: paymentMethod,
            paidAt: now,
          ),
        );
      }

      transaction.update(docRef, {
        'isPaid': true,
        'paidAmount': sale.totalAmount,
        'paymentMethod': paymentMethod,
        'payments': updatedPayments.map((e) => e.toMap()).toList(),
      });
    });
  }

  /// Applies a full or partial payment (e.g. 5000 out of 10000 due) across
  /// the customer's unpaid bills (oldest first) in one atomic Firestore transaction.
  Future<void> recordCustomerPayment({
    required List<SaleTransaction> pendingBills,
    required double amount,
    required String paymentMethod,
  }) async {
    if (amount <= 0) {
      throw Exception('Payment amount must be greater than 0.');
    }

    final sorted = [...pendingBills]
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

    final now = DateTime.now();

    await _firestore.runTransaction((transaction) async {
      final snapshots = <DocumentSnapshot<Map<String, dynamic>>>[];
      for (final bill in sorted) {
        final snap = await transaction.get(_salesRef.doc(bill.id));
        if (snap.exists) {
          snapshots.add(snap);
        }
      }

      double remainingToApply = amount;

      for (final snap in snapshots) {
        if (remainingToApply <= 0.005) break;

        final liveBill = SaleTransaction.fromMap(snap.id, snap.data()!);
        final billPending = liveBill.pendingAmount;
        if (billPending <= 0.005) continue;

        final applied = remainingToApply >= billPending
            ? billPending
            : remainingToApply;
        final cleanApplied = double.parse(applied.toStringAsFixed(2));
        final newPaidAmount = double.parse(
          (liveBill.paidAmount + cleanApplied)
              .clamp(0.0, liveBill.totalAmount)
              .toStringAsFixed(2),
        );
        final isNowPaid = newPaidAmount + 0.005 >= liveBill.totalAmount;

        final updatedPayments = [
          ...liveBill.payments,
          PaymentEntry(
            amount: cleanApplied,
            method: paymentMethod,
            paidAt: now,
          ),
        ];

        transaction.update(_salesRef.doc(snap.id), {
          'paidAmount': isNowPaid ? liveBill.totalAmount : newPaidAmount,
          'isPaid': isNowPaid,
          'paymentMethod': paymentMethod,
          'payments': updatedPayments.map((e) => e.toMap()).toList(),
        });

        remainingToApply -= cleanApplied;
      }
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
