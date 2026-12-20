import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:contacts_manager/features/contacts/data/contacts_data_providers.dart';
import 'package:contacts_manager/features/contacts/domain/entities/sync_operation.dart';
import 'package:contacts_manager/features/contacts/domain/repositories/contacts_repository.dart';
import 'package:contacts_manager/features/contacts/presentation/pages/sync_activity_page.dart';

class _MockContactsRepository extends Mock implements ContactsRepository {}

void main() {
  testWidgets('lists outbox details and retries failed operations', (
    tester,
  ) async {
    final repository = _MockContactsRepository();
    when(() => repository.watchSyncOperations()).thenAnswer(
      (_) => Stream.value([
        SyncOperation(
          id: 'failed-op',
          type: SyncOperationType.update,
          contactName: 'Grace Hopper',
          attempts: 5,
          nextRetryAt: DateTime(2026, 1, 1, 12, 0),
          lastError: 'Server unavailable',
        ),
      ]),
    );
    when(() => repository.retryFailedSync()).thenAnswer((_) async {});

    await tester.pumpWidget(
      ProviderScope(
        overrides: [contactsRepositoryProvider.overrideWithValue(repository)],
        child: const MaterialApp(home: SyncActivityPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Update: Grace Hopper'), findsOneWidget);
    expect(find.text('Failed'), findsOneWidget);
    expect(find.text('Attempts: 5'), findsOneWidget);
    expect(find.text('Next retry: 2026-01-01 12:00'), findsOneWidget);
    expect(find.text('Last error: Server unavailable'), findsOneWidget);

    await tester.tap(find.text('Retry all failed'));
    await tester.pump();
    verify(() => repository.retryFailedSync()).called(1);
  });

  testWidgets('shows the synced empty state', (tester) async {
    final repository = _MockContactsRepository();
    when(() => repository.watchSyncOperations())
        .thenAnswer((_) => Stream.value(const []));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [contactsRepositoryProvider.overrideWithValue(repository)],
        child: const MaterialApp(home: SyncActivityPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Everything is synced'), findsOneWidget);
  });
}
