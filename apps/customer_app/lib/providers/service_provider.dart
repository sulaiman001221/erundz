import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/request_model.dart';
import '../models/user_model.dart';
import '../utils/mock_data.dart';

final userProvider = Provider<UserModel>((ref) => MockData.user);

final servicesProvider = Provider<List<ServiceType>>(
  (ref) => ServiceType.values,
);

/// Bottom-nav tab: 0 Home, 1 Activity, 2 Profile.
final navIndexProvider = NotifierProvider<NavIndexNotifier, int>(
  NavIndexNotifier.new,
);

class NavIndexNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void select(int index) => state = index;
}
