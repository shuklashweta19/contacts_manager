import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:contacts_manager/features/contacts/data/contacts_data_providers.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';
import 'package:contacts_manager/features/contacts/domain/repositories/contacts_repository.dart';
import 'package:contacts_manager/features/contacts/presentation/pages/contact_detail_page.dart';

class _MockContactsRepository extends Mock implements ContactsRepository {}

Contact _contact({
  String email = 'grace@example.com',
  String phone = '5550101',
}) {
  return Contact(
    id: 'contact-1',
    firstName: 'Grace',
    lastName: 'Hopper',
    email: email,
    phone: phone,
    syncStatus: SyncStatus.synced,
    updatedAt: DateTime(2026, 1, 1),
  );
}

Widget _buildPage(Contact contact, ContactsRepository repository) {
  when(() => repository.watchContacts())
      .thenAnswer((_) => Stream.value([contact]));

  return ProviderScope(
    overrides: [contactsRepositoryProvider.overrideWithValue(repository)],
    child: MaterialApp(home: ContactDetailPage(contactId: contact.id)),
  );
}

void main() {
  testWidgets('copies email and phone and confirms each action', (
    tester,
  ) async {
    final repository = _MockContactsRepository();
    final clipboardWrites = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboardWrites.add((call.arguments as Map)['text'] as String);
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
    });

    await tester.pumpWidget(_buildPage(_contact(), repository));
    await tester.pumpAndSettle();

    await tester.tap(
      find.ancestor(
        of: find.text('grace@example.com'),
        matching: find.byType(ListTile),
      ),
    );
    await tester.pump();
    expect(clipboardWrites, ['grace@example.com']);
    expect(find.text('Email copied'), findsOneWidget);

    ScaffoldMessenger.of(tester.element(find.text('Email copied')))
        .clearSnackBars();
    await tester.pumpAndSettle();
    await tester.tap(
      find.ancestor(of: find.text('5550101'), matching: find.byType(ListTile)),
    );
    await tester.pump();
    expect(clipboardWrites, ['grace@example.com', '5550101']);
    expect(find.text('Phone copied'), findsOneWidget);
  });

  testWidgets('empty email and phone rows are not tappable', (tester) async {
    final repository = _MockContactsRepository();
    await tester.pumpWidget(
      _buildPage(_contact(email: ' ', phone: ''), repository),
    );
    await tester.pumpAndSettle();

    final emptyValueTiles = tester.widgetList<ListTile>(
      find.ancestor(
        of: find.text('Not provided'),
        matching: find.byType(ListTile),
      ),
    );
    expect(emptyValueTiles, hasLength(2));
    expect(emptyValueTiles.every((tile) => tile.onTap == null), isTrue);
  });

  testWidgets('favorite action calls the local favorite repository method', (
    tester,
  ) async {
    final repository = _MockContactsRepository();
    when(() => repository.setFavorite('contact-1', true))
        .thenAnswer((_) async {});

    await tester.pumpWidget(_buildPage(_contact(), repository));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Add to favorites'));
    await tester.pump();

    verify(() => repository.setFavorite('contact-1', true)).called(1);
  });
}
