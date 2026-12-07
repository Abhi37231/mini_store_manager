import 'package:cloud_firestore/cloud_firestore.dart';

/// Represents a single payment received towards a bill (supports partial payments).
class PaymentEntry {
  final double amount;
  final String method; // 'Cash' or 'Online'
  final DateTime paidAt;

  const PaymentEntry({
    required this.amount,
    required this.method,
    required this.paidAt,
  });

  factory PaymentEntry.fromMap(Map<String, dynamic> map) {
    final timestamp = map['paidAt'];
    return PaymentEntry(
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      method: (map['method'] ?? 'Cash').toString(),
      paidAt: timestamp is Timestamp ? timestamp.toDate() : DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'amount': amount,
      'method': method,
      'paidAt': Timestamp.fromDate(paidAt),
    };
  }
}

/// Represents a single line item saved inside a completed bill.
class SaleItem {
  final String productId;
  final String name;
  final String unit;
  final double originalPrice;
  final double unitPrice;
  final double quantity;
  final double taxPercent;
  final double taxAmount;
  final double lineTotal;

  SaleItem({
    required this.productId,
    required this.name,
    required this.unit,
    double? originalPrice,
    required this.unitPrice,
    required this.quantity,
    this.taxPercent = 0.0,
    this.taxAmount = 0.0,
    required this.lineTotal,
  }) : originalPrice = originalPrice ?? unitPrice;

  factory SaleItem.fromMap(Map<String, dynamic> map) {
    final unitPrice = (map['unitPrice'] as num?)?.toDouble() ?? 0.0;
    return SaleItem(
      productId: (map['productId'] ?? '').toString(),
      name: (map['name'] ?? '').toString(),
      unit: (map['unit'] ?? 'pcs').toString(),
      originalPrice: (map['originalPrice'] as num?)?.toDouble() ?? unitPrice,
      unitPrice: unitPrice,
      quantity: (map['quantity'] as num?)?.toDouble() ?? 0.0,
      taxPercent: (map['taxPercent'] as num?)?.toDouble() ?? 0.0,
      taxAmount: (map['taxAmount'] as num?)?.toDouble() ?? 0.0,
      lineTotal: (map['lineTotal'] as num?)?.toDouble() ?? 0.0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'productId': productId,
      'name': name,
      'unit': unit,
      'originalPrice': originalPrice,
      'unitPrice': unitPrice,
      'quantity': quantity,
      'taxPercent': taxPercent,
      'taxAmount': taxAmount,
      'lineTotal': lineTotal,
    };
  }
}

/// Represents a completed billing transaction stored in Firestore.
class SaleTransaction {
  final String id;
  final String billNumber;
  final String customerName;
  final String customerPhone;
  final List<SaleItem> items;
  final double subtotal;
  final double discountAmount;
  final double taxAmount;
  final Map<String, double> taxSummary;
  final double totalAmount;
  final double paidAmount;
  final bool isPaid;
  final String paymentMethod;
  final bool isDuePayment;
  final List<PaymentEntry> payments;
  final DateTime createdAt;

  SaleTransaction({
    required this.id,
    required this.billNumber,
    required this.customerName,
    this.customerPhone = '',
    required this.items,
    required this.subtotal,
    this.discountAmount = 0.0,
    this.taxAmount = 0.0,
    this.taxSummary = const {},
    required this.totalAmount,
    double? paidAmount,
    this.isPaid = true,
    this.paymentMethod = 'Cash',
    this.isDuePayment = false,
    this.payments = const [],
    required this.createdAt,
  }) : paidAmount = paidAmount ?? (isPaid ? totalAmount : 0.0);

  double get pendingAmount =>
      isDuePayment ? 0.0 : (totalAmount - paidAmount).clamp(0.0, double.infinity);

  bool get isPartiallyPaid => !isDuePayment && !isPaid && paidAmount > 0.005;

  String get statusLabel => isDuePayment
      ? 'DUES PAID'
      : (isPaid ? 'PAID' : (isPartiallyPaid ? 'PARTIAL' : 'UNPAID'));

  factory SaleTransaction.fromMap(String id, Map<String, dynamic> map) {
    final rawItems = (map['items'] as List<dynamic>?) ?? [];
    final rawTaxSummary = (map['taxSummary'] as Map<String, dynamic>?) ?? {};
    final rawPayments = map['payments'] as List<dynamic>?;
    final timestamp = map['createdAt'];
    final createdAt = timestamp is Timestamp ? timestamp.toDate() : DateTime.now();

    final totalAmount = (map['totalAmount'] as num?)?.toDouble() ?? 0.0;
    final isPaid = (map['isPaid'] as bool?) ?? true;
    final paymentMethod = (map['paymentMethod'] ?? 'Cash').toString();
    final isDuePayment = (map['isDuePayment'] as bool?) ?? false;
    final paidAmount =
        (map['paidAmount'] as num?)?.toDouble() ?? (isPaid ? totalAmount : 0.0);

    final parsedPayments = rawPayments != null
        ? rawPayments
              .map((p) => PaymentEntry.fromMap(Map<String, dynamic>.from(p)))
              .toList()
        : (paidAmount > 0.005
              ? [
                  PaymentEntry(
                    amount: paidAmount,
                    method: paymentMethod,
                    paidAt: createdAt,
                  ),
                ]
              : <PaymentEntry>[]);

    return SaleTransaction(
      id: id,
      billNumber: (map['billNumber'] ?? id).toString(),
      customerName: (map['customerName'] ?? 'Walk-in Customer').toString(),
      customerPhone: (map['customerPhone'] ?? '').toString(),
      items: rawItems
          .map((item) => SaleItem.fromMap(Map<String, dynamic>.from(item)))
          .toList(),
      subtotal: (map['subtotal'] as num?)?.toDouble() ?? 0.0,
      discountAmount: (map['discountAmount'] as num?)?.toDouble() ?? 0.0,
      taxAmount: (map['taxAmount'] as num?)?.toDouble() ?? 0.0,
      taxSummary: rawTaxSummary.map(
        (key, value) => MapEntry(key, (value as num?)?.toDouble() ?? 0.0),
      ),
      totalAmount: totalAmount,
      paidAmount: paidAmount,
      isPaid: isPaid,
      paymentMethod: paymentMethod,
      isDuePayment: isDuePayment,
      payments: parsedPayments,
      createdAt: createdAt,
    );
  }
}
