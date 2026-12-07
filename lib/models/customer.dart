import 'package:cloud_firestore/cloud_firestore.dart';

/// Represents a store customer tracked by name and mobile number.
class Customer {
  final String id;
  final String name;
  final String phone;
  final DateTime? createdAt;

  const Customer({
    required this.id,
    required this.name,
    required this.phone,
    this.createdAt,
  });

  factory Customer.fromMap(String id, Map<String, dynamic> map) {
    final timestamp = map['createdAt'];
    return Customer(
      id: id,
      name: (map['name'] ?? '').toString(),
      phone: (map['phone'] ?? '').toString(),
      createdAt: timestamp is Timestamp ? timestamp.toDate() : null,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name.trim(),
      'phone': phone.trim(),
      'createdAt': createdAt != null
          ? Timestamp.fromDate(createdAt!)
          : FieldValue.serverTimestamp(),
    };
  }
}
