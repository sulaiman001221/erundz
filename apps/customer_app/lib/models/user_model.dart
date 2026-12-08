class UserModel {
  const UserModel({
    required this.id,
    required this.phoneNumber,
    this.firstName,
    this.lastName,
    this.email,
    this.profilePictureUrl,
    this.isVerified = false,
    this.kycStatus = 'pending',
    this.createdAt,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) => UserModel(
    id: json['id'] as String,
    phoneNumber: json['phone_number'] as String,
    firstName: json['first_name'] as String?,
    lastName: json['last_name'] as String?,
    email: json['email'] as String?,
    profilePictureUrl: json['profile_picture_url'] as String?,
    isVerified: json['is_verified'] as bool? ?? false,
    kycStatus: json['kyc_status'] as String? ?? 'pending',
    createdAt: DateTime.tryParse(
      json['created_at'] as String? ?? '',
    )?.toLocal(),
  );

  final String id;
  final String phoneNumber;
  final String? firstName;
  final String? lastName;
  final String? email;
  final String? profilePictureUrl;
  final bool isVerified;
  final String kycStatus;
  final DateTime? createdAt;

  String get fullName => [
    firstName,
    lastName,
  ].where((p) => p != null && p.trim().isNotEmpty).join(' ');

  bool get hasName => fullName.isNotEmpty;
}
