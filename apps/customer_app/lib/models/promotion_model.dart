class Promotion {
  const Promotion({
    required this.id,
    required this.title,
    required this.description,
    required this.cta,
  });

  factory Promotion.fromJson(Map<String, dynamic> json) => Promotion(
    id: json['id'] as String,
    title: json['title'] as String,
    description: json['description'] as String,
    cta: json['cta_label'] as String? ?? 'Claim Now',
  );

  final String id;
  final String title;
  final String description;

  /// Button label, e.g. "Claim Now".
  final String cta;
}
