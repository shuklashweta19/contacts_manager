import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:contacts_manager/core/errors/failures.dart';
import 'package:contacts_manager/features/contacts/data/datasources/local/app_database.dart';
import 'package:contacts_manager/features/contacts/data/datasources/local/tables.dart';
import 'package:contacts_manager/features/contacts/data/models/contact_dto.dart';
import 'package:contacts_manager/features/contacts/data/sync/sync_engine.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';

import 'test_helpers.dart';

void main() {
  setUpAll(registerDataFallbacks);

  late AppDatabase db;
  late MockContactsRemoteDataSource remote;
  late FakeConnectivityService connectivity;
  late DateTime now;
  late SyncEngine engine;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    remote = MockContactsRemoteDataSource();
    connectivity = FakeConnectivityService(initialOnline: true);
    now = DateTime(2026, 1, 1, 12, 0);

    engine = SyncEngine(
      outboxDao: db.syncOutboxDao,
      contactsDao: db.contactsDao,
      remoteDataSource: remote,
      connectivityService: connectivity,
      now: () => now,
    );
  });

  tearDown(() async {
    engine.dispose();
    await connectivity.dispose();
    await db.close();
  });

  Future<void> seedContact({
    required String id,
    int? remoteId,
    String firstName = 'Ada',
    String lastName = 'Lovelace',
    String email = 'ada@example.com',
    String phone = '1234567890',
    SyncStatus status = SyncStatus.pending,
  }) {
    return db.contactsDao.insertContact(
      ContactsCompanion.insert(
        id: id,
        remoteId: Value(remoteId),
        firstName: firstName,
        lastName: lastName,
        email: email,
        phone: phone,
        syncStatus: status,
        updatedAt: now,
      ),
    );
  }

  Future<void> seedOp({
    required String id,
    required String contactLocalId,
    required SyncOpType opType,
    required Map<String, dynamic> payload,
    int attempts = 0,
    DateTime? nextRetryAt,
    DateTime? createdAt,
  }) {
    return db.syncOutboxDao.enqueue(
      SyncOutboxCompanion.insert(
        id: id,
        contactLocalId: contactLocalId,
        opType: opType,
        payload: jsonEncode(payload),
        attempts: Value(attempts),
        nextRetryAt: Value(nextRetryAt),
        createdAt: createdAt ?? now,
      ),
    );
  }

  test('flush while offline does nothing and does not touch remote', () async {
    connectivity.setOnline(false);
    await seedContact(id: 'c1');
    await seedOp(
      id: 'op1',
      contactLocalId: 'c1',
      opType: SyncOpType.create,
      payload: const {
        'firstName': 'Ada',
        'lastName': 'Lovelace',
        'email': 'ada@example.com',
        'phone': '1234567890',
      },
    );

    await engine.flush();

    verifyZeroInteractions(remote);
    expect(await db.syncOutboxDao.getAllOrdered(), hasLength(1));
  });

  test('successful create removes op, marks contact synced, stores remoteId',
      () async {
    await seedContact(id: 'c1');
    await seedOp(
      id: 'op1',
      contactLocalId: 'c1',
      opType: SyncOpType.create,
      payload: const {
        'firstName': 'Ada',
        'lastName': 'Lovelace',
        'email': 'ada@example.com',
        'phone': '1234567890',
      },
    );
    when(() => remote.createContact(any())).thenAnswer(
      (_) async => const Success(
        ContactDto(
          remoteId: 209,
          firstName: 'Ada',
          lastName: 'Lovelace',
          email: 'ada@example.com',
          phone: '1234567890',
        ),
      ),
    );

    await engine.flush();

    expect(await db.syncOutboxDao.getAllOrdered(), isEmpty);
    final contact = await db.contactsDao.getById('c1');
    expect(contact?.syncStatus, SyncStatus.synced);
    expect(contact?.remoteId, 209);
  });

  test('404 on update and on delete is treated as success', () async {
    await seedContact(id: 'c-upd', remoteId: 500, status: SyncStatus.pending);
    await seedOp(
      id: 'op-upd',
      contactLocalId: 'c-upd',
      opType: SyncOpType.update,
      payload: const {
        'remoteId': 500,
        'firstName': 'Ghost',
        'lastName': 'User',
        'email': 'ghost@example.com',
        'phone': '1234567890',
      },
      createdAt: now,
    );
    await seedOp(
      id: 'op-del',
      contactLocalId: 'c-del',
      opType: SyncOpType.delete,
      payload: const {'remoteId': 501},
      createdAt: now.add(const Duration(seconds: 1)),
    );

    when(() => remote.updateContact(500, any())).thenAnswer(
      (_) async => const Error(ServerFailure('Not found', statusCode: 404)),
    );
    when(() => remote.deleteContact(501)).thenAnswer(
      (_) async => const Error(ServerFailure('Not found', statusCode: 404)),
    );

    await engine.flush();

    expect(await db.syncOutboxDao.getAllOrdered(), isEmpty);
    expect((await db.contactsDao.getById('c-upd'))?.syncStatus, SyncStatus.synced);
  });

  test('NetworkFailure stops flush immediately without incrementing attempts',
      () async {
    await seedContact(id: 'c1');
    await seedContact(id: 'c2');
    await seedOp(
      id: 'op1',
      contactLocalId: 'c1',
      opType: SyncOpType.create,
      payload: const {
        'firstName': 'First',
        'lastName': '',
        'email': 'first@example.com',
        'phone': '1234567',
      },
      createdAt: now,
    );
    await seedOp(
      id: 'op2',
      contactLocalId: 'c2',
      opType: SyncOpType.create,
      payload: const {
        'firstName': 'Second',
        'lastName': '',
        'email': 'second@example.com',
        'phone': '1234568',
      },
      createdAt: now.add(const Duration(seconds: 1)),
    );

    when(() => remote.createContact(any())).thenAnswer(
      (_) async => const Error(NetworkFailure('dropped')),
    );

    await engine.flush();

    verify(() => remote.createContact(any())).called(1);
    final ops = await db.syncOutboxDao.getAllOrdered();
    expect(ops, hasLength(2));
    expect(ops.first.attempts, 0);
    expect(ops.first.nextRetryAt, isNull);
  });

  test('ServerFailure and Timeout use exponential backoff 2s, 4s, 8s',
      () async {
    await seedContact(id: 'c1');
    await seedOp(
      id: 'op1',
      contactLocalId: 'c1',
      opType: SyncOpType.create,
      payload: const {
        'firstName': 'Ada',
        'lastName': 'Lovelace',
        'email': 'ada@example.com',
        'phone': '1234567890',
      },
    );

    when(() => remote.createContact(any())).thenAnswer(
      (_) async => const Error(ServerFailure('boom', statusCode: 500)),
    );

    // Attempt 1 -> nextRetryAt = +2s
    await engine.flush();
    var op = (await db.syncOutboxDao.getById('op1'))!;
    expect(op.attempts, 1);
    expect(op.nextRetryAt, now.add(const Duration(seconds: 2)));

    // Before due time -> skipped
    now = now.add(const Duration(seconds: 1));
    await engine.flush();
    verify(() => remote.createContact(any())).called(1);

    // Attempt 2 -> timeout, nextRetryAt = +4s
    when(() => remote.createContact(any())).thenAnswer(
      (_) async => const Error(TimeoutFailure()),
    );
    now = now.add(const Duration(seconds: 1));
    await engine.flush();
    op = (await db.syncOutboxDao.getById('op1'))!;
    expect(op.attempts, 2);
    expect(op.nextRetryAt, now.add(const Duration(seconds: 4)));

    // Attempt 3 -> nextRetryAt = +8s
    now = now.add(const Duration(seconds: 4));
    await engine.flush();
    op = (await db.syncOutboxDao.getById('op1'))!;
    expect(op.attempts, 3);
    expect(op.nextRetryAt, now.add(const Duration(seconds: 8)));
  });

  test('after 5 failures contact is failed, op stays, and flush skips it',
      () async {
    await seedContact(id: 'c1');
    await seedOp(
      id: 'op1',
      contactLocalId: 'c1',
      opType: SyncOpType.create,
      payload: const {
        'firstName': 'Ada',
        'lastName': 'Lovelace',
        'email': 'ada@example.com',
        'phone': '1234567890',
      },
    );

    when(() => remote.createContact(any())).thenAnswer(
      (_) async => const Error(ServerFailure('down', statusCode: 503)),
    );

    for (var i = 0; i < 5; i++) {
      await engine.flush();
      now = now.add(const Duration(seconds: 60));
    }

    expect((await db.contactsDao.getById('c1'))?.syncStatus, SyncStatus.failed);
    final op = await db.syncOutboxDao.getById('op1');
    expect(op, isNotNull);
    expect(op?.attempts, 5);

    // Subsequent flush skips failed op.
    await engine.flush();
    verify(() => remote.createContact(any())).called(5);
  });

  test('retryFailed resets attempts, marks contact pending, and flushes it',
      () async {
    await seedContact(id: 'c1', status: SyncStatus.failed);
    await seedOp(
      id: 'op1',
      contactLocalId: 'c1',
      opType: SyncOpType.create,
      payload: const {
        'firstName': 'Ada',
        'lastName': 'Lovelace',
        'email': 'ada@example.com',
        'phone': '1234567890',
      },
      attempts: 5,
      nextRetryAt: now.add(const Duration(seconds: 60)),
    );

    // First make retryFailed fail with NetworkFailure to confirm reset to pending.
    when(() => remote.createContact(any())).thenAnswer(
      (_) async => const Error(NetworkFailure()),
    );
    await engine.retryFailed();
    expect((await db.contactsDao.getById('c1'))?.syncStatus, SyncStatus.pending);
    expect((await db.syncOutboxDao.getById('op1'))?.attempts, 0);

    // Now succeed on retry.
    when(() => remote.createContact(any())).thenAnswer(
      (_) async => const Success(
        ContactDto(
          remoteId: 300,
          firstName: 'Ada',
          lastName: 'Lovelace',
          email: 'ada@example.com',
          phone: '1234567890',
        ),
      ),
    );
    await engine.retryFailed();
    // retryFailed only resets ops with attempts >= 5, so flush handles the pending op.
    await engine.flush();

    expect(await db.syncOutboxDao.getAllOrdered(), isEmpty);
    final contact = await db.contactsDao.getById('c1');
    expect(contact?.syncStatus, SyncStatus.synced);
    expect(contact?.remoteId, 300);
  });

  test('mid-flight edit keeps op pending and does not mark contact synced',
      () async {
    final completer = Completer<Result<ContactDto>>();
    await seedContact(id: 'c1');
    await seedOp(
      id: 'op1',
      contactLocalId: 'c1',
      opType: SyncOpType.create,
      payload: const {
        'firstName': 'Initial',
        'lastName': 'Name',
        'email': 'ada@example.com',
        'phone': '1234567890',
      },
    );

    when(() => remote.createContact(any()))
        .thenAnswer((_) => completer.future);

    final flushFuture = engine.flush();
    // Wait until the remote call has started.
    await Future<void>.delayed(Duration.zero);

    // Simulate a user edit updating the outbox payload mid-flight.
    await db.syncOutboxDao.updateOp(
      'op1',
      SyncOutboxCompanion(
        payload: Value(
          jsonEncode(const {
            'firstName': 'EditedMidFlight',
            'lastName': 'Name',
            'email': 'ada@example.com',
            'phone': '1234567890',
          }),
        ),
      ),
    );

    completer.complete(
      const Success(
        ContactDto(
          remoteId: 210,
          firstName: 'Initial',
          lastName: 'Name',
          email: 'ada@example.com',
          phone: '1234567890',
        ),
      ),
    );
    await flushFuture;

    final op = await db.syncOutboxDao.getById('op1');
    expect(op, isNotNull);
    final payload = jsonDecode(op!.payload) as Map<String, dynamic>;
    expect(payload['firstName'], 'EditedMidFlight');
    expect(
      (await db.contactsDao.getById('c1'))?.syncStatus,
      SyncStatus.pending,
    );
  });

  test('two concurrent flush calls never send the same op twice', () async {
    final completer = Completer<Result<ContactDto>>();
    await seedContact(id: 'c1');
    await seedOp(
      id: 'op1',
      contactLocalId: 'c1',
      opType: SyncOpType.create,
      payload: const {
        'firstName': 'Ada',
        'lastName': 'Lovelace',
        'email': 'ada@example.com',
        'phone': '1234567890',
      },
    );

    when(() => remote.createContact(any()))
        .thenAnswer((_) => completer.future);

    final f1 = engine.flush();
    final f2 = engine.flush();
    await Future<void>.delayed(Duration.zero);

    completer.complete(
      const Success(
        ContactDto(
          remoteId: 211,
          firstName: 'Ada',
          lastName: 'Lovelace',
          email: 'ada@example.com',
          phone: '1234567890',
        ),
      ),
    );
    await Future.wait([f1, f2]);

    verify(() => remote.createContact(any())).called(1);
    expect(await db.syncOutboxDao.getAllOrdered(), isEmpty);
  });

  test('ops are processed in createdAt order', () async {
    final order = <String>[];
    await seedContact(id: 'c-first');
    await seedContact(id: 'c-second');
    // Insert newer op first to verify sorting by createdAt.
    await seedOp(
      id: 'op-second',
      contactLocalId: 'c-second',
      opType: SyncOpType.create,
      payload: const {
        'firstName': 'Second',
        'lastName': '',
        'email': 'second@example.com',
        'phone': '2222222',
      },
      createdAt: now.add(const Duration(seconds: 5)),
    );
    await seedOp(
      id: 'op-first',
      contactLocalId: 'c-first',
      opType: SyncOpType.create,
      payload: const {
        'firstName': 'First',
        'lastName': '',
        'email': 'first@example.com',
        'phone': '1111111',
      },
      createdAt: now,
    );

    when(() => remote.createContact(any())).thenAnswer((invocation) async {
      final dto = invocation.positionalArguments.first as ContactDto;
      order.add(dto.firstName);
      return Success(dto);
    });

    await engine.flush();

    expect(order, ['First', 'Second']);
  });
}
