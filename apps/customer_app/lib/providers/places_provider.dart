import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/env.dart';
import '../data/places_repository.dart';

final placesRepositoryProvider = Provider<PlacesRepository>((ref) {
  final key = Env.googleMapsApiKey;
  if (key.isEmpty) return const UnavailablePlacesRepository();
  return GooglePlacesRepository(
    apiKey: key,
    androidCertSha1: Env.androidCertSha1,
  );
});
