/// Static form options. Real data (requests, orders, promotions) comes from
/// Supabase; these are just UI presets.
class AppConstants {
  AppConstants._();

  static const itemDescriptions = <String>[
    'Groceries',
    'Prescription',
    'Package',
    'Parcel',
  ];

  static const budgetPresets = <int>[50, 80, 100, 150];
  static const budgetMin = 50;
  static const budgetMax = 150;
  static const budgetDefault = 80;
}
