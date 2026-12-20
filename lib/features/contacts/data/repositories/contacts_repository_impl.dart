import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import 'package:contacts_manager/core/errors/failures.dart';
import 'package:contacts_manager/core/network/connectivity_service.dart';
import 'package:contacts_manager/features/contacts/data/datasources/local/app_database.dart';
import 'package:contacts_manager/features/contacts/data/datasources/local/contacts_dao.dart';
import 'package:contacts_manager/features/contacts/data/datasources/local/sync_outbox_dao.dart';
import 'package:contacts_manager/features/contacts/data/datasources/local/tables.dart';
import 'package:contacts_manager/features/contacts/data/datasources/remote/contacts_remote_datasource.dart';
import 'package:contacts_manager/features/contacts/data/models/contact_dto.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';
import 'package:contacts_manager/features/contacts/domain/entities/sync_operation.dart';
import 'package:contacts_manager/features/contacts/domain/repositories/contacts_repository.dart';

class ContactsRepositoryImpl implements ContactsRepository {
  ContactsRepositoryImpl({
    required AppDatabase database,
    required ContactsRemoteDataSource remoteDataSource,
    required ConnectivityService connectivityService,
    this._onMutation,
    this._onRetryFailed,
    Uuid? uuid,
    DateTime Function()? clock,
    this.pageSize = 20,
  }) : _db = database,
       _contactsDao = database.contactsDao,
       _outboxDao = database.syncOutboxDao,
       _remote = remoteDataSource,
       _connectivity = connectivityService,
       _uuid = uuid ?? const Uuid(),
       _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final ContactsDao _contactsDao;
  final SyncOutboxDao _outboxDao;
  final ContactsRemoteDataSource _remote;
  final ConnectivityService _connectivity;
  final void Function()? _onMutation;
  final Future<void> Function()? _onRetryFailed;
  final Uuid _uuid;
  final DateTime Function() _clock;
  final int pageSize;

  @override
  Stream<List<Contact>> watchContacts({
    String query = '',
    ContactSort sort = ContactSort.nameAsc,
    bool favoritesOnly = false,
  }) {
    return _contactsDao
        .watchContacts(query: query, sort: sort, favoritesOnly: favoritesOnly)
        .map((rows) => rows.map(_mapRowToContact).toList(growable: false));
  }

  @override
  Future<void> setFavorite(String id, bool isFavorite) {
    return _contactsDao.setFavorite(id, isFavorite);
  }

  @override
  Future<Result<bool>> refreshFirstPage() {
    return _fetchAndCachePage(skip: 0);
  }

  @override
  Future<Result<bool>> loadNextPage() async {
    final skip = await _contactsDao.countWithRemoteId();
    return _fetchAndCachePage(skip: skip);
  }

  Future<Result<bool>> _fetchAndCachePage({required int skip}) async {
    if (!await _connectivity.isOnline) {
      return const Error(NetworkFailure());
    }

    final result = await _remote.fetchPage(limit: pageSize, skip: skip);
    if (result case Error<ContactsPageDto>(:final failure)) {
      return Error(failure);
    }

    final page = (result as Success<ContactsPageDto>).value;
    final now = _clock();
    final companions = page.users
        .where((dto) => dto.remoteId != null)
        .map(
          (dto) => ContactsCompanion.insert(
            id: _uuid.v4(),
            remoteId: Value(dto.remoteId),
            firstName: dto.firstName,
            lastName: dto.lastName,
            email: dto.email,
            phone: dto.phone,
            avatarUrl: Value(dto.avatarUrl),
            syncStatus: SyncStatus.synced,
            updatedAt: now,
          ),
        )
        .toList(growable: false);

    await _contactsDao.upsertRemoteBatch(companions);
    return Success(page.hasMore);
  }

  @override
  Future<void> createContact({
    required String firstName,
    required String lastName,
    required String email,
    required String phone,
    String? avatarUrl,
  }) async {
    final now = _clock();
    final localId = _uuid.v4();
    final trimmedAvatar = (avatarUrl != null && avatarUrl.trim().isNotEmpty)
        ? avatarUrl.trim()
        : null;

    final payload = ContactDto(
      firstName: firstName.trim(),
      lastName: lastName.trim(),
      email: email.trim(),
      phone: phone.trim(),
      avatarUrl: trimmedAvatar,
    ).toJson();

    await _db.transaction(() async {
      await _contactsDao.insertContact(
        ContactsCompanion.insert(
          id: localId,
          firstName: firstName.trim(),
          lastName: lastName.trim(),
          email: email.trim(),
          phone: phone.trim(),
          avatarUrl: Value(trimmedAvatar),
          syncStatus: SyncStatus.pending,
          updatedAt: now,
        ),
      );
      await _outboxDao.enqueue(
        SyncOutboxCompanion.insert(
          id: _uuid.v4(),
          contactLocalId: localId,
          opType: SyncOpType.create,
          payload: jsonEncode(payload),
          createdAt: now,
        ),
      );
    });

    _onMutation?.call();
  }

  @override
  Future<void> updateContact(Contact contact) async {
    final now = _clock();
    final trimmedAvatar =
        (contact.avatarUrl != null && contact.avatarUrl!.trim().isNotEmpty)
        ? contact.avatarUrl!.trim()
        : null;

    var shouldSync = false;

    await _db.transaction(() async {
      final existing = await _contactsDao.getById(contact.id);
      if (existing == null) return;

      final payload = ContactDto(
        remoteId: existing.remoteId ?? contact.remoteId,
        firstName: contact.firstName.trim(),
        lastName: contact.lastName.trim(),
        email: contact.email.trim(),
        phone: contact.phone.trim(),
        avatarUrl: trimmedAvatar,
      ).toJson();
      final encodedPayload = jsonEncode(payload);

      await _contactsDao.updateContact(
        contact.id,
        ContactsCompanion(
          firstName: Value(contact.firstName.trim()),
          lastName: Value(contact.lastName.trim()),
          email: Value(contact.email.trim()),
          phone: Value(contact.phone.trim()),
          avatarUrl: Value(trimmedAvatar),
          syncStatus: const Value(SyncStatus.pending),
          updatedAt: Value(now),
        ),
      );

      final existingOps = await _outboxDao.getForContact(contact.id);
      final pendingCreate = existingOps
          .where((op) => op.opType == SyncOpType.create)
          .firstOrNull;
      final pendingUpdate = existingOps
          .where((op) => op.opType == SyncOpType.update)
          .firstOrNull;

      if (pendingCreate != null) {
        // Coalesce create + edit into a single create op (keep original createdAt).
        await _outboxDao.updateOp(
          pendingCreate.id,
          SyncOutboxCompanion(
            payload: Value(encodedPayload),
            attempts: const Value(0),
            nextRetryAt: const Value(null),
            lastError: const Value(null),
          ),
        );
      } else if (pendingUpdate != null) {
        // Coalesce edit + edit into a single update op (latest payload wins).
        await _outboxDao.updateOp(
          pendingUpdate.id,
          SyncOutboxCompanion(
            payload: Value(encodedPayload),
            attempts: const Value(0),
            nextRetryAt: const Value(null),
            lastError: const Value(null),
          ),
        );
      } else {
        await _outboxDao.enqueue(
          SyncOutboxCompanion.insert(
            id: _uuid.v4(),
            contactLocalId: contact.id,
            opType: SyncOpType.update,
            payload: encodedPayload,
            createdAt: now,
          ),
        );
      }
      shouldSync = true;
    });

    if (shouldSync) {
      _onMutation?.call();
    }
  }

  @override
  Future<void> deleteContact(String id) async {
    final now = _clock();
    var shouldSync = false;

    await _db.transaction(() async {
      final existingOps = await _outboxDao.getForContact(id);
      final hasPendingDelete = existingOps.any(
        (op) => op.opType == SyncOpType.delete,
      );
      if (hasPendingDelete) {
        // Duplicate delete is a no-op.
        return;
      }

      final existing = await _contactsDao.getById(id);
      if (existing == null) return;

      await _contactsDao.deleteById(id);

      final hasPendingCreate = existingOps.any(
        (op) => op.opType == SyncOpType.create,
      );
      if (hasPendingCreate) {
        // Create + delete before sync cancels out: remove local row and op,
        // and send nothing to the server.
        await _outboxDao.deleteForContact(id);
        return;
      }

      // Edit + delete (or delete of a synced record) collapses to a single delete op.
      if (existingOps.isNotEmpty) {
        await _outboxDao.deleteForContact(id);
      }

      if (existing.remoteId != null) {
        await _outboxDao.enqueue(
          SyncOutboxCompanion.insert(
            id: _uuid.v4(),
            contactLocalId: id,
            opType: SyncOpType.delete,
            payload: jsonEncode(<String, dynamic>{
              'remoteId': existing.remoteId,
            }),
            createdAt: now,
          ),
        );
        shouldSync = true;
      }
    });

    if (shouldSync) {
      _onMutation?.call();
    }
  }

  @override
  Future<Contact?> getById(String id) async {
    final row = await _contactsDao.getById(id);
    if (row == null) return null;
    return _mapRowToContact(row);
  }

  @override
  Stream<int> watchPendingCount() {
    return _outboxDao.watchCount();
  }

  @override
  Stream<int> watchFailedCount() {
    return _outboxDao.watchFailedCount();
  }

  @override
  Stream<List<SyncOperation>> watchSyncOperations() {
    return _outboxDao.watchAllWithContacts().map(
      (entries) => entries
          .map((entry) {
            final (row, contact) = entry;
            return SyncOperation(
              id: row.id,
              type: switch (row.opType) {
                SyncOpType.create => SyncOperationType.create,
                SyncOpType.update => SyncOperationType.update,
                SyncOpType.delete => SyncOperationType.delete,
              },
              contactName: contact == null
                  ? null
                  : contact.firstName.trim().isEmpty &&
                        contact.lastName.trim().isEmpty
                  ? '(No name)'
                  : [
                      contact.firstName.trim(),
                      contact.lastName.trim(),
                    ].where((part) => part.isNotEmpty).join(' '),
              attempts: row.attempts,
              nextRetryAt: row.nextRetryAt,
              lastError: row.lastError,
            );
          })
          .toList(growable: false),
    );
  }

  @override
  Future<void> retryFailedSync() async {
    await _onRetryFailed?.call();
  }

  Contact _mapRowToContact(ContactRow row) {
    return Contact(
      id: row.id,
      remoteId: row.remoteId,
      firstName: row.firstName,
      lastName: row.lastName,
      email: row.email,
      phone: row.phone,
      avatarUrl: row.avatarUrl,
      isFavorite: row.isFavorite,
      syncStatus: row.syncStatus,
      updatedAt: row.updatedAt,
    );
  }
}
