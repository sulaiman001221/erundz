import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/request_repository.dart';
import '../models/errand_request.dart';
import '../models/payment_method.dart';
import '../models/request_model.dart';
import 'auth_provider.dart';
import 'live_refresh_provider.dart';

final requestRepositoryProvider = Provider<RequestRepository>(
  (ref) => SupabaseRequestRepository(Supabase.instance.client),
);

/// The customer's requests, newest first, kept live by Supabase Realtime.
final requestsProvider = StreamProvider<List<ErrandRequest>>((ref) {
  final userId = ref.watch(sessionProvider).value;
  ref.watch(liveRefreshProvider); // resubscribe + refetch after a reconnect
  if (userId == null) return const Stream.empty();
  return ref.watch(requestRepositoryProvider).watchRequests(userId);
});

/// Writes: create and cancel. Reads stay on [requestsProvider].
final requestActionsProvider = Provider<RequestActions>(
  (ref) => RequestActions(ref.watch(requestRepositoryProvider)),
);

class RequestActions {
  RequestActions(this._repo);

  final RequestRepository _repo;

  Future<PlacedRequest> submit(RequestModel request) => _repo.create(request);

  Future<void> cancel(String requestId) => _repo.cancel(requestId);

  Future<PlacedRequest> rebook(String requestId, {PaymentMethod? method}) =>
      _repo.rebook(requestId, method: method);
}
