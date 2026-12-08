import 'place_selection.dart';

/// An address the customer saved under a name, ready to fill into a form.
class SavedPlace {
  const SavedPlace({
    required this.id,
    required this.label,
    required this.place,
  });

  factory SavedPlace.fromJson(Map<String, dynamic> json) => SavedPlace(
    id: json['id'] as String,
    label: json['label'] as String,
    place: PlaceSelection(
      placeId: json['place_id'] as String,
      address: json['address'] as String,
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
    ),
  );

  /// The two names that always have their own row.
  static const home = 'Home';
  static const work = 'Work';

  final String id;
  final String label;
  final PlaceSelection place;
}
