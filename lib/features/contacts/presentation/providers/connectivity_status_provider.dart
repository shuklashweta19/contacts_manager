import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:contacts_manager/core/network/connectivity_providers.dart';
import 'package:contacts_manager/core/network/connectivity_service.dart';

final connectivityStatusProvider = StreamProvider<bool>((ref) {
  final service = ref.watch(connectivityServiceProvider);
  return _watchConnectivity(service);
});

Stream<bool> _watchConnectivity(ConnectivityService service) async* {
  final changes = StreamIterator(service.onConnectivityChanged);
  try {
    yield await service.isOnline;
    while (await changes.moveNext()) {
      yield changes.current;
    }
  } finally {
    await changes.cancel();
  }
}
