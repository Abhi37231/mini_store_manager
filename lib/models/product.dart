import 'package:cloud_firestore/cloud_firestore.dart';

/// Represents a single product in the store's catalog and inventory.
class Product {
  final String id;
  final String name;
  final String category;
  final double price;
  final double quantity;
  final String unit;
  final DateTime? createdAt;

  /// Default threshold to flag low-stock items across the app.
  static const int lowStockThreshold = 5;

  const Product({
    required this.id,
    required this.name,
    required this.category,
    required this.price,
    required this.quantity,
    this.unit = 'pcs',
    this.createdAt,
  });

  bool get isOutOfStock => quantity <= 0;
  bool get isLowStock => quantity > 0 && quantity <= lowStockThreshold;

  /// Creates a [Product] from a Firestore document map.
  factory Product.fromMap(String id, Map<String, dynamic> map) {
    final timestamp = map['createdAt'];
    return Product(
      id: id,
      name: (map['name'] ?? '').toString(),
      category: (map['category'] ?? 'Other').toString(),
      price: (map['price'] as num?)?.toDouble() ?? 0.0,
      quantity: (map['quantity'] as num?)?.toDouble() ?? 0.0,
      unit: (map['unit'] ?? 'pcs').toString(),
      createdAt: timestamp is Timestamp ? timestamp.toDate() : null,
    );
  }

  /// Converts this [Product] into a map for saving to Firestore.
  Map<String, dynamic> toMap() {
    return {
      'name': name.trim(),
      'category': category.trim(),
      'price': price,
      'quantity': quantity,
      'unit': unit.trim(),
      'createdAt': createdAt != null
          ? Timestamp.fromDate(createdAt!)
          : FieldValue.serverTimestamp(),
    };
  }

  Product copyWith({
    String? id,
    String? name,
    String? category,
    double? price,
    double? quantity,
    String? unit,
    DateTime? createdAt,
  }) {
    return Product(
      id: id ?? this.id,
      name: name ?? this.name,
      category: category ?? this.category,
      price: price ?? this.price,
      quantity: quantity ?? this.quantity,
      unit: unit ?? this.unit,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
