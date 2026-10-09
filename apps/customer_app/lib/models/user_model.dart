class UserModel {
  const UserModel({
    required this.id,
    required this.name,
    required this.phone,
    required this.location,
  });

  final String id;
  final String name;
  final String phone;

  /// Customer's current location, used to pre-fill the Receive delivery address.
  final String location;
}
