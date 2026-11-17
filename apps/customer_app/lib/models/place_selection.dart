/// One autocomplete row.
class PlaceSuggestion {
  const PlaceSuggestion({
    required this.placeId,
    required this.primary,
    required this.secondary,
    required this.fullText,
  });

  final String placeId;
  final String primary;
  final String secondary;

  /// "Clicks, Oxford Road, Rosebank, Johannesburg, South Africa".
  final String fullText;
}

/// A suggestion the customer picked, with its coordinates. This is what ends
/// up in `requests` (address + lat + lng).
class PlaceSelection {
  const PlaceSelection({
    required this.placeId,
    required this.address,
    required this.lat,
    required this.lng,
  });

  final String placeId;
  final String address;
  final double lat;
  final double lng;
}
