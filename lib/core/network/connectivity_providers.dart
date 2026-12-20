import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:contacts_manager/core/network/connectivity_service.dart';

final connectivityServiceProvider = Provider<ConnectivityService>((ref) {
  return ConnectivityPlusService();
});
