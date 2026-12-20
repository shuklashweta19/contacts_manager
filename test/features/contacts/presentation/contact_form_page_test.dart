import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:contacts_manager/core/errors/failures.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';
import 'package:contacts_manager/features/contacts/domain/entities/sync_operation.dart';
import 'package:contacts_manager/features/contacts/domain/repositories/contacts_repository.dart';
import 'package:contacts_manager/features/contacts/presentation/pages/contact_form_page.dart';
import 'package:contacts_manager/features/contacts/presentation/providers/contacts_providers.dart';

class _FakeContactsRepository implements ContactsRepository {
  _FakeContactsRepository({this.onCreate});

  final Future<void> Function()? onCreate;
  int createCalls = 0;

  @override
  Future<void> createContact({
    required String firstName,
    required String lastName,
    required String email,
    required String phone,
    String? avatarUrl,
  }) async {
    createCalls++;
    await onCreate?.call();
  }

  @override
  Future<void> deleteContact(String id) async {}

  @override
  Future<Contact?> getById(String id) async => null;

  @override
  Future<Result<bool>> loadNextPage() async => const Success(false);

  @override
  Future<Result<bool>> refreshFirstPage() async => const Success(false);

  @override
  Future<void> retryFailedSync() async {}

  @override
  Future<void> setFavorite(String id, bool isFavorite) async {}

  @override
  Future<void> updateContact(Contact contact) async {}

  @override
  Stream<List<Contact>> watchContacts({
    String query = '',
    ContactSort sort = ContactSort.nameAsc,
    bool favoritesOnly = false,
  }) => Stream.value(const []);

  @override
  Stream<int> watchFailedCount() => Stream.value(0);

  @override
  Stream<int> watchPendingCount() => Stream.value(0);

  @override
  Stream<List<SyncOperation>> watchSyncOperations() => Stream.value(const []);
}

Widget _buildTestApp(ContactsRepository repository) {
  final router = GoRouter(
    initialLocation: '/contact/new',
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const Scaffold(body: Text('List')),
      ),
      GoRoute(
        path: '/contact/new',
        builder: (context, state) => const ContactFormPage(),
      ),
    ],
  );

  return ProviderScope(
    overrides: [contactsActionsProvider.overrideWithValue(repository)],
    child: MaterialApp.router(routerConfig: router),
  );
}

void main() {
  testWidgets('submitting empty form shows required validation errors', (
    tester,
  ) async {
    final repo = _FakeContactsRepository();
    await tester.pumpWidget(_buildTestApp(repo));

    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pump();

    expect(find.text('First name is required.'), findsOneWidget);
    expect(find.text('Email is required.'), findsOneWidget);
    expect(find.text('Phone number is required.'), findsOneWidget);
    expect(repo.createCalls, 0);
  });

  testWidgets('invalid email and phone show inline validation errors', (
    tester,
  ) async {
    final repo = _FakeContactsRepository();
    await tester.pumpWidget(_buildTestApp(repo));

    await tester.enterText(
      find.widgetWithText(TextFormField, 'First name *'),
      'Ada',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email *'),
      'not-an-email',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Phone *'),
      '123',
    );

    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pump();

    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(find.text('Phone number must have 7 to 15 digits.'), findsOneWidget);
    expect(repo.createCalls, 0);
  });

  testWidgets(
    'valid submit calls createContact once even on rapid double-tap',
    (tester) async {
      final completer = Completer<void>();
      final repo = _FakeContactsRepository(onCreate: () => completer.future);
      await tester.pumpWidget(_buildTestApp(repo));

      await tester.enterText(
        find.widgetWithText(TextFormField, 'First name *'),
        'Ada',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email *'),
        'ada@example.com',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Phone *'),
        '+1 (555) 123-4567',
      );

      final saveButton = find.byType(FilledButton);
      await tester.tap(saveButton);
      // Tap again before pumping the async completion.
      await tester.tap(saveButton, warnIfMissed: false);
      await tester.pump();

      expect(repo.createCalls, 1);

      completer.complete();
      await tester.pumpAndSettle();
    },
  );
}
