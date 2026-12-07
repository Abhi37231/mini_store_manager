import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/customer.dart';

/// Handles Cloud Firestore operations for saved store customers.
class CustomerService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  String get _uid {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      throw Exception('User must be signed in to access customers.');
    }
    return uid;
  }

  CollectionReference<Map<String, dynamic>> get _customersRef =>
      _firestore.collection('users').doc(_uid).collection('customers');

  CollectionReference<Map<String, dynamic>> get _salesRef =>
      _firestore.collection('users').doc(_uid).collection('sales');

  /// Streams all saved customers ordered alphabetically by name.
  Stream<List<Customer>> watchCustomers() {
    return _customersRef.orderBy('name').snapshots().map((snapshot) {
      return snapshot.docs
          .map((doc) => Customer.fromMap(doc.id, doc.data()))
          .toList();
    });
  }

  /// Adds a new customer after checking for duplicate name (case-insensitive) or mobile number.
  Future<Customer> addCustomer({
    required String name,
    required String phone,
  }) async {
    final cleanName = name.trim();
    final cleanPhone = phone.trim().replaceAll(RegExp(r'\s+'), '');

    if (cleanName.isEmpty) {
      throw Exception('Customer name is required.');
    }

    final existingSnap = await _customersRef.get();
    for (final doc in existingSnap.docs) {
      final data = doc.data();
      final existingName = (data['name'] ?? '').toString().trim();
      final existingPhone = (data['phone'] ?? '').toString().trim();

      if (existingName.toLowerCase() == cleanName.toLowerCase()) {
        throw Exception('Customer "$cleanName" already exists.');
      }
      if (cleanPhone.isNotEmpty && existingPhone == cleanPhone) {
        throw Exception(
          'Mobile number $cleanPhone already exists ($existingName).',
        );
      }
    }

    final docId = cleanPhone.isNotEmpty ? cleanPhone : _customersRef.doc().id;
    await _customersRef.doc(docId).set({
      'name': cleanName,
      'phone': cleanPhone,
      'createdAt': FieldValue.serverTimestamp(),
    });

    return Customer(
      id: docId,
      name: cleanName,
      phone: cleanPhone,
      createdAt: DateTime.now(),
    );
  }

  /// Updates an existing customer's name/phone (with duplicate check) and syncs linked bills.
  Future<void> updateCustomer({
    String? existingId,
    required String newName,
    required String newPhone,
    List<String> linkedSaleIds = const [],
  }) async {
    final cleanName = newName.trim();
    final cleanPhone = newPhone.trim().replaceAll(RegExp(r'\s+'), '');

    if (cleanName.isEmpty) {
      throw Exception('Customer name is required.');
    }

    final existingSnap = await _customersRef.get();
    for (final doc in existingSnap.docs) {
      if (doc.id == existingId) continue;
      final data = doc.data();
      final otherName = (data['name'] ?? '').toString().trim();
      final otherPhone = (data['phone'] ?? '').toString().trim();

      if (otherName.toLowerCase() == cleanName.toLowerCase()) {
        throw Exception('Customer "$cleanName" already exists.');
      }
      if (cleanPhone.isNotEmpty && otherPhone == cleanPhone) {
        throw Exception(
          'Mobile number $cleanPhone already exists ($otherName).',
        );
      }
    }

    final targetId = cleanPhone.isNotEmpty
        ? cleanPhone
        : (existingId ?? _customersRef.doc().id);

    final batch = _firestore.batch();
    batch.set(_customersRef.doc(targetId), {
      'name': cleanName,
      'phone': cleanPhone,
      'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    if (existingId != null && existingId != targetId) {
      batch.delete(_customersRef.doc(existingId));
    }

    for (final saleId in linkedSaleIds) {
      batch.update(_salesRef.doc(saleId), {
        'customerName': cleanName,
        'customerPhone': cleanPhone,
      });
    }

    await batch.commit();
  }

  /// Deletes a customer from the directory and optionally unlinks them from past bills
  /// (keeping all bill amounts and sales history intact).
  Future<void> deleteCustomer({
    String? customerId,
    List<String> linkedSaleIds = const [],
    bool unlinkSales = true,
  }) async {
    final batch = _firestore.batch();

    if (customerId != null && customerId.isNotEmpty) {
      batch.delete(_customersRef.doc(customerId));
    }

    if (unlinkSales) {
      for (final saleId in linkedSaleIds) {
        batch.update(_salesRef.doc(saleId), {
          'customerName': 'Walk-in Customer',
          'customerPhone': '',
        });
      }
    }

    await batch.commit();
  }

  /// Saves or updates a customer during billing checkout without failing if they already exist.
  Future<void> upsertCustomer({
    required String name,
    required String phone,
  }) async {
    final cleanName = name.trim();
    final cleanPhone = phone.trim().replaceAll(RegExp(r'\s+'), '');
    if (cleanName.isEmpty) {
      throw Exception('Customer name is required.');
    }

    final docId = cleanPhone.isNotEmpty ? cleanPhone : _customersRef.doc().id;

    await _customersRef.doc(docId).set({
      'name': cleanName,
      'phone': cleanPhone,
      'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }
}
