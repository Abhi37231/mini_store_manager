import 'package:cloud_firestore/cloud_firestore.dart';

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
  final List<SaleItem> items;
  final double subtotal;
  final double discountAmount;
  final double taxAmount;
  final Map<String, double> taxSummary;
  final double totalAmount;
  final bool isPaid;
  final DateTime createdAt;

  const SaleTransaction({
    required this.id,
    required this.billNumber,
    required this.customerName,
    required this.items,
    required this.subtotal,
    this.discountAmount = 0.0,
    this.taxAmount = 0.0,
    this.taxSummary = const {},
    required this.totalAmount,
    this.isPaid = true,
    required this.createdAt,
  });

  factory SaleTransaction.fromMap(String id, Map<String, dynamic> map) {
    final rawItems = (map['items'] as List<dynamic>?) ?? [];
    final rawTaxSummary = (map['taxSummary'] as Map<String, dynamic>?) ?? {};
    final timestamp = map['createdAt'];

    return SaleTransaction(
      id: id,
      billNumber: (map['billNumber'] ?? id).toString(),
      customerName: (map['customerName'] ?? 'Walk-in Customer').toString(),
      items: rawItems
          .map((item) => SaleItem.fromMap(Map<String, dynamic>.from(item)))
          .toList(),
      subtotal: (map['subtotal'] as num?)?.toDouble() ?? 0.0,
      discountAmount: (map['discountAmount'] as num?)?.toDouble() ?? 0.0,
      taxAmount: (map['taxAmount'] as num?)?.toDouble() ?? 0.0,
      taxSummary: rawTaxSummary.map(
        (key, value) => MapEntry(key, (value as num?)?.toDouble() ?? 0.0),
      ),
      totalAmount: (map['totalAmount'] as num?)?.toDouble() ?? 0.0,
      isPaid: (map['isPaid'] as bool?) ?? true,
      createdAt: timestamp is Timestamp ? timestamp.toDate() : DateTime.now(),
    );
  }
}
