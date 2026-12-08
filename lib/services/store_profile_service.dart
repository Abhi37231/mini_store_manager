import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/store_profile.dart';

/// Manages the shop owner's store profile (owner name, shop name, phone, email) in Firestore.
class StoreProfileService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  DocumentReference<Map<String, dynamic>> get _profileDoc {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      throw Exception('User must be signed in.');
    }
    return _firestore.collection('users').doc(uid);
  }

  StoreProfile _fallbackProfile() {
    final user = _auth.currentUser;
    final display = (user?.displayName ?? '').trim();
    return StoreProfile(
      ownerName: '',
      shopName: display.isNotEmpty ? display : 'Mini Store Manager',
      phone: '',
      email: user?.email ?? '',
    );
  }

  /// Streams live store profile changes so UI & bills update immediately after edits.
  Stream<StoreProfile> watchProfile() {
    final user = _auth.currentUser;
    if (user == null) {
      return Stream.value(_fallbackProfile());
    }
    return _profileDoc.snapshots().map((snap) {
      if (!snap.exists || snap.data() == null) {
        return _fallbackProfile();
      }
      return StoreProfile.fromMap(
        snap.data()!,
        fallbackShopName: _fallbackProfile().shopName,
        fallbackEmail: user.email ?? '',
      );
    });
  }

  /// Fetches the store profile once (used when generating PDFs).
  Future<StoreProfile> getProfile() async {
    final user = _auth.currentUser;
    if (user == null) return _fallbackProfile();

    final snap = await _profileDoc.get();
    if (!snap.exists || snap.data() == null) {
      return _fallbackProfile();
    }
    return StoreProfile.fromMap(
      snap.data()!,
      fallbackShopName: _fallbackProfile().shopName,
      fallbackEmail: user.email ?? '',
    );
  }

  /// Updates owner name, shop name, and shop mobile number in Firestore & Firebase Auth.
  Future<void> updateProfile({
    required String ownerName,
    required String shopName,
    required String phone,
  }) async {
    final cleanOwner = ownerName.trim();
    final cleanShop = shopName.trim();
    final cleanPhone = phone.trim();

    if (cleanShop.isEmpty) {
      throw Exception('Shop name cannot be empty.');
    }

    await _profileDoc.set({
      'ownerName': cleanOwner,
      'shopName': cleanShop,
      'phone': cleanPhone,
      'email': _auth.currentUser?.email ?? '',
    }, SetOptions(merge: true));

    await _auth.currentUser?.updateDisplayName(cleanShop);
    await _auth.currentUser?.reload();
  }
}
