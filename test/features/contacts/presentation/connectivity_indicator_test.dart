import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:contacts_manager/core/network/connectivity_providers.dart';
import 'package:contacts_manager/core/network/connectivity_service.dart';
import 'package:contacts_manager/features/contacts/presentation/widgets/connectivity_indicator.dart';

class _FakeConnectivityService implements ConnectivityService {
  final StreamController<bool> _changes = StreamController<bool>.broadcast();
  bool online = true;

  @override
  Stream<bool> get onConnectivityChanged => _changes.stream;

  @override
  Future<bool> get isOnline async => online;

  void setOnline(bool value) {
    online = value;
    _changes.add(value);
  }

  Future<void> dispose() => _changes.close();
}

void main() {
  testWidgets('shows offline and brief reconnect status, hidden while online', (
    tester,
  ) async {
    final service = _FakeConnectivityService();
    addTearDown(service.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [connectivityServiceProvider.overrideWithValue(service)],
        child: const MaterialApp(home: Scaffold(body: ConnectivityIndicator())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Offline'), findsNothing);
    expect(find.textContaining('Back online'), findsNothing);

    service.setOnline(false);
    await tester.pumpAndSettle();
    expect(
      find.text('Offline - changes will sync when you\'re back online'),
      findsOneWidget,
    );

    service.setOnline(true);
    await tester.pumpAndSettle();
    expect(find.text('Back online - syncing...'), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Back online - syncing...'), findsNothing);
  });
}
