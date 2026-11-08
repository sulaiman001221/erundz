import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/promotion_repository.dart';
import '../models/promotion_model.dart';
import 'auth_provider.dart';

final promotionRepositoryProvider = Provider<PromotionRepository>(
  (ref) => SupabasePromotionRepository(Supabase.instance.client),
);

/// Live promotions, best first. An empty list (or an error) means "no promo
/// card": the home screen collapses it and its spacing.
final promotionsProvider = FutureProvider<List<Promotion>>((ref) async {
  if (ref.watch(sessionProvider).value == null) return const [];
  return ref.watch(promotionRepositoryProvider).active();
});
