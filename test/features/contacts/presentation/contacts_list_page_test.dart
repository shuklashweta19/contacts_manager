import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:contacts_manager/core/errors/failures.dart';
import 'package:contacts_manager/core/theme/theme_mode_provider.dart';
import 'package:contacts_manager/core/theme/theme_storage.dart';
import 'package:contacts_manager/features/contacts/data/contacts_data_providers.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';
import 'package:contacts_manager/features/contacts/domain/repositories/contacts_repository.dart';
import 'package:contacts_manager/features/contacts/presentation/pages/contacts_list_page.dart';

class _FakeListRepository implements ContactsRepository {
  _FakeListRepository({
    required this.contacts,
    required this.refreshResult,
  });

  final List<Contact> contacts;
  final Result<bool> refreshResult;
  int refreshCalls = 0;

  @override
  Future<Result<bool>> refreshFirstPage() async {
    refreshCalls++;
    return refreshResult;
  }

  @override
  Future<Result<bool>> loadNextPage() async => const Success(false);

  @override
  Stream<List<Contact>> watchContacts({
    String query = '',
    ContactSort sort = ContactSort.nameAsc,
  }) =>
      Stream.value(contacts);

  @override
  Stream<int> watchPendingCount() => Stream.value(0);

  @override
  Stream<int> watchFailedCount() => Stream.value(0);

  @override
  Future<void> createContact({
    required String firstName,
    required String lastName,
    required String email,
    required String phone,
    String? avatarUrl,
  }) async {}

  @override
  Future<void> updateContact(Contact contact) async {}

  @override
  Future<void> deleteContact(String id) async {}

  @override
  Future<Contact?> getById(String id) async => null;

  @override
  Future<void> retryFailedSync() async {}
}

class _FakeThemeStorage implements ThemeStorage {
  @override
  Future<ThemeMode?> loadThemeMode() async => ThemeMode.system;

  @override
  Future<void> saveThemeMode(ThemeMode mode) async {}
}

Widget _buildListApp(
  ContactsRepository repository, {
  double textScale = 1.0,
}) {
  return ProviderScope(
    overrides: [
      contactsRepositoryProvider.overrideWithValue(repository),
      themeStorageProvider.overrideWithValue(_FakeThemeStorage()),
    ],
    child: MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(320, 640),
          textScaler: TextScaler.linear(textScale),
        ),
        child: const ContactsListPage(),
      ),
    ),
  );
}

void main() {
  testWidgets('shows empty state when cache is empty and refresh succeeds',
      (tester) async {
    final repo = _FakeListRepository(
      contacts: const [],
      refreshResult: const Success(false),
    );

    await tester.pumpWidget(_buildListApp(repo));
    await tester.pumpAndSettle();

    expect(find.text('No contacts yet'), findsOneWidget);
    expect(find.text('Add contact'), findsOneWidget);
  });

  testWidgets('shows error state with Retry when initial refresh fails',
      (tester) async {
    final repo = _FakeListRepository(
      contacts: const [],
      refreshResult: const Error(ServerFailure('Server unavailable')),
    );

    await tester.pumpWidget(_buildListApp(repo));
    await tester.pumpAndSettle();

    expect(find.text('Could not load contacts'), findsOneWidget);
    expect(find.text('Server unavailable'), findsOneWidget);
    expect(repo.refreshCalls, 1);

    await tester.tap(find.widgetWithText(FilledButton, 'Retry'));
    await tester.pumpAndSettle();
    expect(repo.refreshCalls, 2);
  });

  testWidgets('renders long name at 320dp width and textScaler 2.0 with no overflow',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final longContact = Contact(
      id: 'long-1',
      remoteId: 1,
      firstName: 'BartholomewAlexanderMaximilian',
      lastName: 'Supercalifragilisticexpialidocious',
      email: 'very.long.email.address.for.testing@example-domain.com',
      phone: '+1 (555) 123-4567',
      syncStatus: SyncStatus.pending,
      updatedAt: DateTime(2026, 1, 1),
    );
    final repo = _FakeListRepository(
      contacts: [longContact],
      refreshResult: const Success(false),
    );

    await tester.pumpWidget(_buildListApp(repo, textScale: 2.0));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.textContaining('Bartholomew'), findsOneWidget);
    expect(find.byIcon(Icons.schedule), findsOneWidget);
  });
}
