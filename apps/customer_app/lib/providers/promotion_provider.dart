import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/promotion_model.dart';
import '../utils/mock_data.dart';

/// Active promotions, best first. An empty list means "show no promo card":
/// the home screen collapses it and its spacing. Stage 2 loads this from
/// Supabase, filtered to promotions that are active right now.
final promotionsProvider = Provider<List<Promotion>>(
  (ref) => MockData.promotions,
);
