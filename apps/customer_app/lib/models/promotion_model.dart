class Promotion {
  const Promotion({
    required this.id,
    required this.title,
    required this.description,
    required this.cta,
  });

  final String id;
  final String title;
  final String description;

  /// Button label, e.g. "Claim Now".
  final String cta;
}
