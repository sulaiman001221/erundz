import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/saved_places_repository.dart';
import '../models/place_selection.dart';
import '../models/saved_place.dart';
import 'auth_provider.dart';

final savedPlacesRepositoryProvider = Provider<SavedPlacesRepository>(
  (ref) => SupabaseSavedPlacesRepository(Supabase.instance.client),
);

final savedPlacesProvider =
    AsyncNotifierProvider<SavedPlacesNotifier, List<SavedPlace>>(
      SavedPlacesNotifier.new,
    );

class SavedPlacesNotifier extends AsyncNotifier<List<SavedPlace>> {
  @override
  Future<List<SavedPlace>> build() async {
    if (ref.watch(sessionProvider).value == null) return const [];
    return ref.watch(savedPlacesRepositoryProvider).list();
  }

  Future<void> save(String label, PlaceSelection place) async {
    final repo = ref.read(savedPlacesRepositoryProvider);
    await repo.save(label, place);
    state = AsyncData(await repo.list());
  }

  Future<void> remove(String id) async {
    final repo = ref.read(savedPlacesRepositoryProvider);
    await repo.remove(id);
    state = AsyncData(await repo.list());
  }
}
