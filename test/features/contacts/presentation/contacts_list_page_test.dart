import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:contacts_manager/core/errors/failures.dart';
import 'package:contacts_manager/core/theme/app_theme.dart';
import 'package:contacts_manager/core/theme/theme_mode_provider.dart';
import 'package:contacts_manager/core/theme/theme_storage.dart';
import 'package:contacts_manager/features/contacts/data/contacts_data_providers.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';
import 'package:contacts_manager/features/contacts/domain/entities/sync_operation.dart';
import 'package:contacts_manager/features/contacts/domain/repositories/contacts_repository.dart';
import 'package:contacts_manager/features/contacts/presentation/pages/contacts_list_page.dart';
import 'package:contacts_manager/features/contacts/presentation/widgets/contact_avatar.dart';
import 'package:contacts_manager/features/contacts/presentation/widgets/contacts_state_views.dart';

class _FakeListRepository implements ContactsRepository {
  _FakeListRepository({
    required this.contacts,
    required this.refreshResult,
    this.contactsStream,
  });

  final List<Contact> contacts;
  final Result<bool> refreshResult;
  final Stream<List<Contact>>? contactsStream;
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
    bool favoritesOnly = false,
  }) {
    final trimmedQuery = query.trim().toLowerCase();
    return contactsStream ??
        Stream.value(
          contacts.where((contact) {
            if (favoritesOnly && !contact.isFavorite) return false;
            if (trimmedQuery.isEmpty) return true;
            return contact.fullName.toLowerCase().contains(trimmedQuery) ||
                contact.email.toLowerCase().contains(trimmedQuery);
          }).toList(),
        );
  }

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

  @override
  Future<void> setFavorite(String id, bool isFavorite) async {}

  @override
  Stream<List<SyncOperation>> watchSyncOperations() => Stream.value(const []);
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
  ThemeMode themeMode = ThemeMode.light,
  Size size = const Size(320, 640),
}) {
  return ProviderScope(
    overrides: [
      contactsRepositoryProvider.overrideWithValue(repository),
      themeStorageProvider.overrideWithValue(_FakeThemeStorage()),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: const ContactsListPage(),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'groups name-sorted contacts and hides headers outside name sort',
    (tester) async {
      final repo = _FakeListRepository(
        contacts: [
          _contact('alice', 'Alice'),
          _contact('bob', 'Bob'),
          _contact('charlie', 'Charlie'),
          _contact('accented', 'Émile'),
          _contact('number', '2Fast'),
        ],
        refreshResult: const Success(false),
      );

      await tester.pumpWidget(_buildListApp(repo));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('contact-section-A')), findsOneWidget);
      expect(find.byKey(const ValueKey('contact-section-B')), findsOneWidget);
      expect(find.byKey(const ValueKey('contact-section-C')), findsOneWidget);
      expect(find.byKey(const ValueKey('contact-section-É')), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Hero && widget.tag == ContactAvatar.heroTag('alice'),
        ),
        findsOneWidget,
      );
      await tester.drag(find.byType(ListView), const Offset(0, -1200));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('contact-section-#')), findsOneWidget);

      await tester.tap(find.byTooltip('Sort contacts'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Name Z–A'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('contact-section-C')), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -1200));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('contact-section-A')), findsOneWidget);
      expect(find.byKey(const ValueKey('contact-section-#')), findsOneWidget);

      await tester.tap(find.byTooltip('Sort contacts'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Recently added'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('contact-section-A')), findsNothing);
      expect(find.byKey(const ValueKey('contact-section-#')), findsNothing);

      await tester.enterText(find.byType(TextField), 'Ali');
      await tester.pump();
      expect(find.byKey(const ValueKey('contact-section-A')), findsNothing);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const ValueKey('contact-section-#')), findsNothing);
    },
  );

  testWidgets('favorites-only filter combines with search', (tester) async {
    final repository = _FakeListRepository(
      contacts: [
        _contact('favorite-ada', 'Ada Favorite', isFavorite: true),
        _contact('regular-ada', 'Ada Regular'),
        _contact('favorite-bob', 'Bob Favorite', isFavorite: true),
      ],
      refreshResult: const Success(false),
    );

    await tester.pumpWidget(_buildListApp(repository));
    await tester.pumpAndSettle();
    expect(find.text('Ada Favorite'), findsOneWidget);
    expect(find.text('Ada Regular'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilterChip, 'Favorites only'));
    await tester.pumpAndSettle();
    expect(find.text('Ada Favorite'), findsOneWidget);
    expect(find.text('Bob Favorite'), findsOneWidget);
    expect(find.text('Ada Regular'), findsNothing);

    await tester.enterText(find.byType(TextField), 'Ada');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Ada Favorite'), findsOneWidget);
    expect(find.text('Bob Favorite'), findsNothing);
    expect(find.text('Ada Regular'), findsNothing);
  });

  testWidgets('shows empty state when cache is empty and refresh succeeds', (
    tester,
  ) async {
    final repo = _FakeListRepository(
      contacts: const [],
      refreshResult: const Success(false),
    );

    await tester.pumpWidget(_buildListApp(repo));
    await tester.pumpAndSettle();

    expect(find.text('No contacts yet'), findsOneWidget);
    expect(find.text('Add contact'), findsOneWidget);
  });

  testWidgets('shows skeleton rows while the initial contact stream loads', (
    tester,
  ) async {
    final stream = StreamController<List<Contact>>();
    addTearDown(stream.close);
    final repo = _FakeListRepository(
      contacts: const [],
      refreshResult: const Success(false),
      contactsStream: stream.stream,
    );

    await tester.pumpWidget(_buildListApp(repo));
    await tester.pump();

    expect(find.byType(ContactsLoadingView), findsOneWidget);
    expect(find.bySemanticsLabel('Loading contacts'), findsOneWidget);
  });

  testWidgets('shows error state with Retry when initial refresh fails', (
    tester,
  ) async {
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

  testWidgets('renders long contact without overflow across screen layouts', (
    tester,
  ) async {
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

    final scenarios = <({ThemeMode themeMode, Size size})>[
      (themeMode: ThemeMode.light, size: const Size(320, 640)),
      (themeMode: ThemeMode.dark, size: const Size(320, 640)),
      (themeMode: ThemeMode.light, size: const Size(640, 320)),
      (themeMode: ThemeMode.dark, size: const Size(640, 320)),
    ];

    for (final scenario in scenarios) {
      await tester.pumpWidget(
        _buildListApp(
          repo,
          textScale: 2.0,
          themeMode: scenario.themeMode,
          size: scenario.size,
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.textContaining('Bartholomew'), findsOneWidget);
      expect(find.byIcon(Icons.schedule), findsOneWidget);
      expect(find.byType(Card), findsOneWidget);
    }
  });
}

Contact _contact(String id, String firstName, {bool isFavorite = false}) =>
    Contact(
      id: id,
      firstName: firstName,
      lastName: '',
      email: '$id@example.com',
      phone: '',
      isFavorite: isFavorite,
      syncStatus: SyncStatus.synced,
      updatedAt: DateTime(2026, 1, 1),
    );
