import 'product.dart';

/// Represents a product, quantity, custom unit price, and GST % in the active cart.
class CartItem {
  final Product product;
  final double quantity;
  final double unitPrice;
  final double taxPercent;

  CartItem({
    required this.product,
    required this.quantity,
    double? unitPrice,
    this.taxPercent = 0.0,
  }) : unitPrice = unitPrice ?? product.price;

  double get baseAmount => unitPrice * quantity;
  double get taxAmount => baseAmount * (taxPercent / 100.0);
  double get lineTotal => baseAmount + taxAmount;

  bool get hasCustomPrice => (unitPrice - product.price).abs() > 0.001;

  CartItem copyWith({
    Product? product,
    double? quantity,
    double? unitPrice,
    double? taxPercent,
  }) {
    return CartItem(
      product: product ?? this.product,
      quantity: quantity ?? this.quantity,
      unitPrice: unitPrice ?? this.unitPrice,
      taxPercent: taxPercent ?? this.taxPercent,
    );
  }
}
