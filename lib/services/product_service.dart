import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/product.dart';

/// Handles all Cloud Firestore CRUD operations for products.
/// Each shop owner's products are stored under users/{uid}/products.
class ProductService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  CollectionReference<Map<String, dynamic>> get _productsRef {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      throw Exception('User must be signed in to access products.');
    }
    return _firestore.collection('users').doc(uid).collection('products');
  }

  /// Streams all products sorted alphabetically by name.
  Stream<List<Product>> watchProducts() {
    return _productsRef.orderBy('name').snapshots().map((snapshot) {
      return snapshot.docs
          .map((doc) => Product.fromMap(doc.id, doc.data()))
          .toList();
    });
  }

  /// Adds a new product to Firestore.
  Future<void> addProduct({
    required String name,
    required String category,
    required double price,
    required double quantity,
    String unit = 'pcs',
  }) async {
    final product = Product(
      id: '',
      name: name,
      category: category,
      price: price,
      quantity: quantity,
      unit: unit,
    );
    await _productsRef.add(product.toMap());
  }

  /// Updates an existing product's details.
  Future<void> updateProduct(Product product) async {
    await _productsRef.doc(product.id).update({
      'name': product.name.trim(),
      'category': product.category.trim(),
      'price': product.price,
      'quantity': product.quantity,
      'unit': product.unit.trim(),
    });
  }

  /// Updates only the stock quantity for a product.
  Future<void> updateStock(String productId, double newQuantity) async {
    await _productsRef.doc(productId).update({'quantity': newQuantity});
  }

  /// Deletes a product by its Firestore document ID.
  Future<void> deleteProduct(String productId) async {
    await _productsRef.doc(productId).delete();
  }
}
