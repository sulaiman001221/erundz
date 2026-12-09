import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/place_selection.dart';
import '../models/saved_place.dart';

abstract class SavedPlacesRepository {
  /// Oldest first.
  Future<List<SavedPlace>> list();

  /// Saving a name that already exists replaces its address.
  Future<void> save(String label, PlaceSelection place);

  Future<void> remove(String id);
}

/// Row-level security keeps every call to the signed-in customer's own rows.
class SupabaseSavedPlacesRepository implements SavedPlacesRepository {
  SupabaseSavedPlacesRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<SavedPlace>> list() async {
    final rows = await _client
        .from('saved_places')
        .select()
        .order('created_at', ascending: true);
    return rows.map(SavedPlace.fromJson).toList();
  }

  @override
  Future<void> save(String label, PlaceSelection place) =>
      _client.from('saved_places').upsert({
        'user_id': _client.auth.currentUser!.id,
        'label': label.trim(),
        'place_id': place.placeId,
        'address': place.address,
        'lat': place.lat,
        'lng': place.lng,
      }, onConflict: 'user_id,label');

  @override
  Future<void> remove(String id) =>
      _client.from('saved_places').delete().eq('id', id);
}
