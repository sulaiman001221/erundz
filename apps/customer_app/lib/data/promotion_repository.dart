import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/promotion_model.dart';

abstract class PromotionRepository {
  /// Promotions that are active right now (the database filters by window).
  Future<List<Promotion>> active();
}

class SupabasePromotionRepository implements PromotionRepository {
  SupabasePromotionRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<Promotion>> active() async {
    final rows = await _client
        .from('promotions')
        .select()
        .order('created_at', ascending: false);
    return rows.map(Promotion.fromJson).toList();
  }
}
