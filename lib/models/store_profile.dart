/// Represents the shop owner's profile and store details used across the app and bills.
class StoreProfile {
  final String ownerName;
  final String shopName;
  final String phone;
  final String email;

  const StoreProfile({
    required this.ownerName,
    required this.shopName,
    required this.phone,
    required this.email,
  });

  factory StoreProfile.fromMap(
    Map<String, dynamic> map, {
    String fallbackShopName = 'Mini Store Manager',
    String fallbackEmail = '',
  }) {
    final shop = (map['shopName'] ?? '').toString().trim();
    return StoreProfile(
      ownerName: (map['ownerName'] ?? '').toString().trim(),
      shopName: shop.isNotEmpty ? shop : fallbackShopName,
      phone: (map['phone'] ?? '').toString().trim(),
      email: (map['email'] ?? fallbackEmail).toString().trim(),
    );
  }
}
