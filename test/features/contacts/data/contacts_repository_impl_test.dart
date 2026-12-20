import 'dart:convert';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:contacts_manager/core/errors/failures.dart';
import 'package:contacts_manager/features/contacts/data/datasources/local/app_database.dart';
import 'package:contacts_manager/features/contacts/data/datasources/local/tables.dart';
import 'package:contacts_manager/features/contacts/data/models/contact_dto.dart';
import 'package:contacts_manager/features/contacts/data/repositories/contacts_repository_impl.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';
import 'package:contacts_manager/features/contacts/domain/entities/sync_operation.dart';

import 'test_helpers.dart';

void main() {
  setUpAll(registerDataFallbacks);

  late AppDatabase db;
  late MockContactsRemoteDataSource remote;
  late FakeConnectivityService connectivity;
  late DateTime now;
  late int mutationTriggerCount;
  late ContactsRepositoryImpl repository;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    remote = MockContactsRemoteDataSource();
    connectivity = FakeConnectivityService(initialOnline: true);
    now = DateTime(2026, 1, 1, 12, 0);
    mutationTriggerCount = 0;

    repository = ContactsRepositoryImpl(
      database: db,
      remoteDataSource: remote,
      connectivityService: connectivity,
      onMutation: () => mutationTriggerCount++,
      clock: () => now,
      pageSize: 2,
    );
  });

  tearDown(() async {
    await connectivity.dispose();
    await db.close();
  });

  ContactsPageDto makePage({
    required List<ContactDto> users,
    required int total,
    required int skip,
    int limit = 2,
  }) {
    return ContactsPageDto(
      users: users,
      total: total,
      skip: skip,
      limit: limit,
    );
  }

  ContactDto sampleDto(
    int id, {
    String firstName = 'Ada',
    String lastName = 'Lovelace',
    String email = 'ada@example.com',
    String phone = '1234567890',
  }) {
    return ContactDto(
      remoteId: id,
      firstName: firstName,
      lastName: lastName,
      email: email,
      phone: phone,
    );
  }

  test(
    'watchContacts emits cached rows while offline without calling remote',
    () async {
      connectivity.setOnline(false);
      await db.contactsDao.insertContact(
        ContactsCompanion.insert(
          id: 'local-1',
          remoteId: const Value(1),
          firstName: 'Grace',
          lastName: 'Hopper',
          email: 'grace@example.com',
          phone: '5550101',
          syncStatus: SyncStatus.synced,
          updatedAt: now,
        ),
      );

      final contacts = await repository.watchContacts().first;

      expect(contacts, hasLength(1));
      expect(contacts.first.fullName, 'Grace Hopper');
      verifyNever(
        () => remote.fetchPage(
          limit: any(named: 'limit'),
          skip: any(named: 'skip'),
        ),
      );
    },
  );

  test(
    'refreshFirstPage upserts rows on success and returns hasMore',
    () async {
      when(() => remote.fetchPage(limit: 2, skip: 0)).thenAnswer(
        (_) async => Success(
          makePage(
            users: [
              sampleDto(1, firstName: 'Ada', email: 'ada@example.com'),
              sampleDto(2, firstName: 'Bob', email: 'bob@example.com'),
            ],
            total: 5,
            skip: 0,
          ),
        ),
      );

      final result = await repository.refreshFirstPage();

      expect(result, isA<Success<bool>>());
      expect((result as Success<bool>).value, isTrue);

      final cached = await repository.watchContacts().first;
      expect(cached.map((c) => c.firstName), ['Ada', 'Bob']);
    },
  );

  test('refreshFirstPage preserves a contact favorite flag', () async {
    await db.contactsDao.insertContact(
      ContactsCompanion.insert(
        id: 'favorite-local',
        remoteId: const Value(11),
        firstName: 'Local Name',
        lastName: 'Before Refresh',
        email: 'favorite@example.com',
        phone: '5550101',
        isFavorite: const Value(true),
        syncStatus: SyncStatus.synced,
        updatedAt: now,
      ),
    );
    when(() => remote.fetchPage(limit: 2, skip: 0)).thenAnswer(
      (_) async => Success(
        makePage(
          users: [sampleDto(11, firstName: 'Server Name')],
          total: 1,
          skip: 0,
        ),
      ),
    );

    await repository.refreshFirstPage();
    final refreshed = await db.contactsDao.getById('favorite-local');

    expect(refreshed!.firstName, 'Server Name');
    expect(refreshed.isFavorite, isTrue);
  });

  test(
    'setFavorite changes only local state and creates no outbox operation',
    () async {
      await db.contactsDao.insertContact(
        ContactsCompanion.insert(
          id: 'local-favorite',
          firstName: 'Local',
          lastName: 'Contact',
          email: 'local@example.com',
          phone: '5550101',
          syncStatus: SyncStatus.synced,
          updatedAt: now,
        ),
      );

      await repository.setFavorite('local-favorite', true);
      final contact = await db.contactsDao.getById('local-favorite');

      expect(contact!.isFavorite, isTrue);
      expect(contact.syncStatus, SyncStatus.synced);
      expect(await db.syncOutboxDao.getAllOrdered(), isEmpty);
    },
  );

  test('favorites-only filtering combines with search and sort', () async {
    await db.contactsDao.insertContact(
      ContactsCompanion.insert(
        id: 'fav-ada',
        firstName: 'Ada',
        lastName: 'Favorite',
        email: 'ada@example.com',
        phone: '',
        isFavorite: const Value(true),
        syncStatus: SyncStatus.synced,
        updatedAt: now,
      ),
    );
    await db.contactsDao.insertContact(
      ContactsCompanion.insert(
        id: 'not-fav-ada',
        firstName: 'Ada',
        lastName: 'Other',
        email: 'other@example.com',
        phone: '',
        syncStatus: SyncStatus.synced,
        updatedAt: now,
      ),
    );
    await db.contactsDao.insertContact(
      ContactsCompanion.insert(
        id: 'fav-bob',
        firstName: 'Bob',
        lastName: 'Favorite',
        email: 'bob@example.com',
        phone: '',
        isFavorite: const Value(true),
        syncStatus: SyncStatus.synced,
        updatedAt: now,
      ),
    );

    final result = await repository
        .watchContacts(
          query: 'example.com',
          sort: ContactSort.nameDesc,
          favoritesOnly: true,
        )
        .first;

    expect(result.map((contact) => contact.id), ['fav-bob', 'fav-ada']);
  });

  test(
    'refreshFirstPage failure keeps existing cache and returns Error',
    () async {
      await db.contactsDao.insertContact(
        ContactsCompanion.insert(
          id: 'local-1',
          remoteId: const Value(1),
          firstName: 'Cached',
          lastName: 'User',
          email: 'cached@example.com',
          phone: '1112223333',
          syncStatus: SyncStatus.synced,
          updatedAt: now,
        ),
      );

      when(() => remote.fetchPage(limit: 2, skip: 0))
          .thenAnswer((_) async => const Error(NetworkFailure('offline')));

      final result = await repository.refreshFirstPage();

      expect(result, isA<Error<bool>>());
      expect((result as Error<bool>).failure, isA<NetworkFailure>());

      final cached = await repository.watchContacts().first;
      expect(cached, hasLength(1));
      expect(cached.first.firstName, 'Cached');
    },
  );

  test(
    'watchSyncOperations maps failed and deleted-contact operations',
    () async {
      await db.contactsDao.insertContact(
        ContactsCompanion.insert(
          id: 'local-failed',
          firstName: 'Grace',
          lastName: 'Hopper',
          email: 'grace@example.com',
          phone: '5550101',
          syncStatus: SyncStatus.failed,
          updatedAt: now,
        ),
      );
      final retryAt = now.add(const Duration(seconds: 8));
      await db.syncOutboxDao.enqueue(
        SyncOutboxCompanion.insert(
          id: 'failed-update',
          contactLocalId: 'local-failed',
          opType: SyncOpType.update,
          payload: '{}',
          attempts: const Value(5),
          nextRetryAt: Value(retryAt),
          lastError: const Value('Server unavailable'),
          createdAt: now,
        ),
      );
      await db.syncOutboxDao.enqueue(
        SyncOutboxCompanion.insert(
          id: 'deleted-contact-op',
          contactLocalId: 'already-deleted',
          opType: SyncOpType.delete,
          payload: '{"remoteId":42}',
          attempts: const Value(1),
          nextRetryAt: Value(retryAt),
          createdAt: now.add(const Duration(seconds: 1)),
        ),
      );

      final operations = await repository.watchSyncOperations().first;

      expect(operations, hasLength(2));
      expect(operations[0].contactName, 'Grace Hopper');
      expect(operations[0].type, SyncOperationType.update);
      expect(operations[0].status, SyncOperationStatus.failed);
      expect(operations[0].attempts, 5);
      expect(operations[0].nextRetryAt, retryAt);
      expect(operations[0].lastError, 'Server unavailable');
      expect(operations[1].type, SyncOperationType.delete);
      expect(operations[1].contactName, isNull);
      expect(operations[1].status, SyncOperationStatus.retrying);
    },
  );

  test(
    'loadNextPage uses count of rows with remoteId as skip and returns hasMore',
    () async {
      await db.contactsDao.insertContact(
        ContactsCompanion.insert(
          id: 'r-1',
          remoteId: const Value(1),
          firstName: 'One',
          lastName: 'Remote',
          email: 'one@example.com',
          phone: '1000001',
          syncStatus: SyncStatus.synced,
          updatedAt: now,
        ),
      );
      await db.contactsDao.insertContact(
        ContactsCompanion.insert(
          id: 'r-2',
          remoteId: const Value(2),
          firstName: 'Two',
          lastName: 'Remote',
          email: 'two@example.com',
          phone: '1000002',
          syncStatus: SyncStatus.synced,
          updatedAt: now,
        ),
      );
      // Local-only contact without remoteId must NOT affect skip.
      await db.contactsDao.insertContact(
        ContactsCompanion.insert(
          id: 'local-only',
          firstName: 'Local',
          lastName: 'Only',
          email: 'local@example.com',
          phone: '1000003',
          syncStatus: SyncStatus.pending,
          updatedAt: now,
        ),
      );

      when(() => remote.fetchPage(limit: 2, skip: 2)).thenAnswer(
        (_) async => Success(
          makePage(
            users: [
              sampleDto(3, firstName: 'Three', email: 'three@example.com'),
            ],
            total: 3,
            skip: 2,
          ),
        ),
      );

      final result = await repository.loadNextPage();

      expect(result, isA<Success<bool>>());
      expect((result as Success<bool>).value, isFalse);
      verify(() => remote.fetchPage(limit: 2, skip: 2)).called(1);

      final all = await repository.watchContacts().first;
      expect(all, hasLength(4));
    },
  );

  test('server upsert does NOT overwrite pending or failed rows', () async {
    await db.contactsDao.insertContact(
      ContactsCompanion.insert(
        id: 'pending-id',
        remoteId: const Value(1),
        firstName: 'PendingEdit',
        lastName: 'Local',
        email: 'pending@example.com',
        phone: '1111111',
        syncStatus: SyncStatus.pending,
        updatedAt: now,
      ),
    );
    await db.contactsDao.insertContact(
      ContactsCompanion.insert(
        id: 'failed-id',
        remoteId: const Value(2),
        firstName: 'FailedEdit',
        lastName: 'Local',
        email: 'failed@example.com',
        phone: '2222222',
        syncStatus: SyncStatus.failed,
        updatedAt: now,
      ),
    );
    await db.contactsDao.insertContact(
      ContactsCompanion.insert(
        id: 'synced-id',
        remoteId: const Value(3),
        firstName: 'OldSynced',
        lastName: 'Server',
        email: 'old@example.com',
        phone: '3333333',
        syncStatus: SyncStatus.synced,
        updatedAt: now,
      ),
    );

    when(() => remote.fetchPage(limit: 2, skip: 0)).thenAnswer(
      (_) async => Success(
        makePage(
          users: [
            sampleDto(1, firstName: 'Server1'),
            sampleDto(2, firstName: 'Server2'),
            sampleDto(3, firstName: 'NewSynced'),
          ],
          total: 3,
          skip: 0,
        ),
      ),
    );

    await repository.refreshFirstPage();

    final pendingRow = await repository.getById('pending-id');
    final failedRow = await repository.getById('failed-id');
    final syncedRow = await repository.getById('synced-id');

    expect(pendingRow?.firstName, 'PendingEdit');
    expect(pendingRow?.syncStatus, SyncStatus.pending);
    expect(failedRow?.firstName, 'FailedEdit');
    expect(failedRow?.syncStatus, SyncStatus.failed);
    expect(syncedRow?.firstName, 'NewSynced');
    expect(syncedRow?.syncStatus, SyncStatus.synced);
  });

  test(
    'createContact writes row as pending and enqueues one create op',
    () async {
      await repository.createContact(
        firstName: '  Ada ',
        lastName: ' Lovelace  ',
        email: ' ada@example.com ',
        phone: ' 1234567890 ',
      );

      final contacts = await repository.watchContacts().first;
      final ops = await db.syncOutboxDao.getAllOrdered();

      expect(contacts, hasLength(1));
      expect(contacts.first.firstName, 'Ada');
      expect(contacts.first.lastName, 'Lovelace');
      expect(contacts.first.syncStatus, SyncStatus.pending);
      expect(contacts.first.remoteId, isNull);

      expect(ops, hasLength(1));
      expect(ops.first.opType, SyncOpType.create);
      expect(ops.first.contactLocalId, contacts.first.id);
      final payload = jsonDecode(ops.first.payload) as Map<String, dynamic>;
      expect(payload['firstName'], 'Ada');
      expect(mutationTriggerCount, 1);
    },
  );

  group('outbox coalescing', () {
    test(
      'create + edit merges into a single create op with latest payload',
      () async {
        await repository.createContact(
          firstName: 'Ada',
          lastName: 'Initial',
          email: 'ada@example.com',
          phone: '1234567890',
        );
        final created = (await repository.watchContacts().first).single;

        now = now.add(const Duration(seconds: 10));
        await repository.updateContact(
          created.copyWith(lastName: 'Edited', email: 'ada2@example.com'),
        );

        final ops = await db.syncOutboxDao.getAllOrdered();
        expect(ops, hasLength(1));
        expect(ops.single.opType, SyncOpType.create);
        final payload = jsonDecode(ops.single.payload) as Map<String, dynamic>;
        expect(payload['lastName'], 'Edited');
        expect(payload['email'], 'ada2@example.com');
      },
    );

    test('create + delete removes local row and pending create op', () async {
      await repository.createContact(
        firstName: 'Temp',
        lastName: 'User',
        email: 'temp@example.com',
        phone: '1234567890',
      );
      final created = (await repository.watchContacts().first).single;
      final triggersBeforeDelete = mutationTriggerCount;

      await repository.deleteContact(created.id);

      expect(await repository.watchContacts().first, isEmpty);
      expect(await db.syncOutboxDao.getAllOrdered(), isEmpty);
      expect(mutationTriggerCount, triggersBeforeDelete);
    });

    test('edit + edit merges into one update op with latest payload', () async {
      await db.contactsDao.insertContact(
        ContactsCompanion.insert(
          id: 'synced-1',
          remoteId: const Value(42),
          firstName: 'Alan',
          lastName: 'Turing',
          email: 'alan@example.com',
          phone: '1234567',
          syncStatus: SyncStatus.synced,
          updatedAt: now,
        ),
      );
      final original = (await repository.getById('synced-1'))!;

      await repository.updateContact(original.copyWith(firstName: 'Alan1'));
      await repository.updateContact(original.copyWith(firstName: 'Alan2'));

      final ops = await db.syncOutboxDao.getAllOrdered();
      expect(ops, hasLength(1));
      expect(ops.single.opType, SyncOpType.update);
      final payload = jsonDecode(ops.single.payload) as Map<String, dynamic>;
      expect(payload['firstName'], 'Alan2');
      expect(payload['remoteId'], 42);
    });

    test(
      'edit + delete of a synced record collapses to a single delete op',
      () async {
        await db.contactsDao.insertContact(
          ContactsCompanion.insert(
            id: 'synced-2',
            remoteId: const Value(99),
            firstName: 'Katherine',
            lastName: 'Johnson',
            email: 'kj@example.com',
            phone: '9876543210',
            syncStatus: SyncStatus.synced,
            updatedAt: now,
          ),
        );
        final original = (await repository.getById('synced-2'))!;

        await repository.updateContact(original.copyWith(firstName: 'Kate'));
        await repository.deleteContact(original.id);

        expect(await repository.getById('synced-2'), isNull);
        final ops = await db.syncOutboxDao.getAllOrdered();
        expect(ops, hasLength(1));
        expect(ops.single.opType, SyncOpType.delete);
        final payload = jsonDecode(ops.single.payload) as Map<String, dynamic>;
        expect(payload['remoteId'], 99);
      },
    );

    test('duplicate delete is a no-op', () async {
      await db.contactsDao.insertContact(
        ContactsCompanion.insert(
          id: 'synced-3',
          remoteId: const Value(77),
          firstName: 'Margaret',
          lastName: 'Hamilton',
          email: 'margaret@example.com',
          phone: '7778889999',
          syncStatus: SyncStatus.synced,
          updatedAt: now,
        ),
      );

      await repository.deleteContact('synced-3');
      await repository.deleteContact('synced-3');

      final ops = await db.syncOutboxDao.getAllOrdered();
      expect(ops, hasLength(1));
      expect(ops.single.opType, SyncOpType.delete);
      expect(mutationTriggerCount, 1);
    });
  });

  test(
    'local search matches name and email case-insensitively while offline',
    () async {
      connectivity.setOnline(false);
      await db.contactsDao.insertContact(
        ContactsCompanion.insert(
          id: 'c1',
          remoteId: const Value(1),
          firstName: 'Ada',
          lastName: 'Lovelace',
          email: 'Ada.Lovelace@Example.com',
          phone: '1111111',
          syncStatus: SyncStatus.synced,
          updatedAt: now,
        ),
      );
      await db.contactsDao.insertContact(
        ContactsCompanion.insert(
          id: 'c2',
          remoteId: const Value(2),
          firstName: 'Linus',
          lastName: 'Torvalds',
          email: 'linus@kernel.org',
          phone: '2222222',
          syncStatus: SyncStatus.synced,
          updatedAt: now,
        ),
      );

      final byFullName = await repository
          .watchContacts(query: 'ada love')
          .first;
      final byEmail = await repository.watchContacts(query: 'KERNEL.ORG').first;

      expect(byFullName.map((c) => c.id), ['c1']);
      expect(byEmail.map((c) => c.id), ['c2']);
      verifyNever(
        () => remote.fetchPage(
          limit: any(named: 'limit'),
          skip: any(named: 'skip'),
        ),
      );
    },
  );

  group('sorting', () {
    setUp(() async {
      await db.contactsDao.insertContact(
        ContactsCompanion.insert(
          id: 'c-zoe',
          remoteId: const Value(1),
          firstName: 'Zoe',
          lastName: 'Adams',
          email: 'zoe@example.com',
          phone: '1111111',
          syncStatus: SyncStatus.synced,
          updatedAt: DateTime.utc(2026, 1, 3),
        ),
      );
      await db.contactsDao.insertContact(
        ContactsCompanion.insert(
          id: 'c-ada',
          remoteId: const Value(2),
          firstName: 'ada',
          lastName: 'Lovelace',
          email: 'ada@example.com',
          phone: '2222222',
          syncStatus: SyncStatus.synced,
          updatedAt: DateTime.utc(2026, 1, 1),
        ),
      );
      await db.contactsDao.insertContact(
        ContactsCompanion.insert(
          id: 'c-ben',
          remoteId: const Value(3),
          firstName: 'Ben',
          lastName: 'Carter',
          email: 'ben@example.com',
          phone: '3333333',
          syncStatus: SyncStatus.synced,
          updatedAt: DateTime.utc(2026, 1, 2),
        ),
      );
    });

    test('nameAsc orders case-insensitively A to Z', () async {
      final result = await repository
          .watchContacts(sort: ContactSort.nameAsc)
          .first;
      expect(result.map((c) => c.id), ['c-ada', 'c-ben', 'c-zoe']);
    });

    test('nameDesc orders case-insensitively Z to A', () async {
      final result = await repository
          .watchContacts(sort: ContactSort.nameDesc)
          .first;
      expect(result.map((c) => c.id), ['c-zoe', 'c-ben', 'c-ada']);
    });

    test('recentlyAdded orders by newest updatedAt first', () async {
      final result = await repository
          .watchContacts(sort: ContactSort.recentlyAdded)
          .first;
      expect(result.map((c) => c.id), ['c-zoe', 'c-ben', 'c-ada']);
    });

    test('combines search query with sort order', () async {
      final result = await repository
          .watchContacts(query: 'a', sort: ContactSort.nameDesc)
          .first;
      // Matches Zoe Adams, Ben Carter, ada Lovelace -> sorted Z to A.
      expect(result.map((c) => c.id), ['c-zoe', 'c-ben', 'c-ada']);

      final filtered = await repository
          .watchContacts(query: 'ad', sort: ContactSort.nameAsc)
          .first;
      // Matches Zoe Adams and ada Lovelace -> sorted A to Z.
      expect(filtered.map((c) => c.id), ['c-ada', 'c-zoe']);
    });
  });
}
