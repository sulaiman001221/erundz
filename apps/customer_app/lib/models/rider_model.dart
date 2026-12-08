/// What a customer is allowed to know about a rider who carried their errand.
class Rider {
  const Rider({required this.id, required this.firstName, this.pictureUrl});

  factory Rider.fromJson(Map<String, dynamic> json) {
    final name = (json['first_name'] as String?)?.trim();
    return Rider(
      id: json['provider_id'] as String,
      firstName: name == null || name.isEmpty ? 'Your rider' : name,
      pictureUrl: json['picture_url'] as String?,
    );
  }

  final String id;
  final String firstName;
  final String? pictureUrl;
}
