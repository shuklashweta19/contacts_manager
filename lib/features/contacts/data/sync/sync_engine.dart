import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';

import 'package:contacts_manager/core/errors/failures.dart';
import 'package:contacts_manager/core/network/connectivity_service.dart';
import 'package:contacts_manager/features/contacts/data/datasources/local/app_database.dart';
import 'package:contacts_manager/features/contacts/data/datasources/local/contacts_dao.dart';
import 'package:contacts_manager/features/contacts/data/datasources/local/sync_outbox_dao.dart';
import 'package:contacts_manager/features/contacts/data/datasources/local/tables.dart';
import 'package:contacts_manager/features/contacts/data/datasources/remote/contacts_remote_datasource.dart';
import 'package:contacts_manager/features/contacts/data/models/contact_dto.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';

class SyncEngine {
  SyncEngine({
    required this._outboxDao,
    required this._contactsDao,
    required ContactsRemoteDataSource remoteDataSource,
    required ConnectivityService connectivityService,
    DateTime Function()? now,
    this.maxAttempts = 5,
    this.maxBackoff = const Duration(seconds: 60),
    this.pollInterval = const Duration(seconds: 15),
  })  : _remote = remoteDataSource,
        _connectivity = connectivityService,
        _now = now ?? DateTime.now;

  final SyncOutboxDao _outboxDao;
  final ContactsDao _contactsDao;
  final ContactsRemoteDataSource _remote;
  final ConnectivityService _connectivity;
  final DateTime Function() _now;
  final int maxAttempts;
  final Duration maxBackoff;
  final Duration pollInterval;

  bool _isFlushing = false;
  bool _disposed = false;
  StreamSubscription<bool>? _connectivitySub;
  Timer? _pollTimer;

  void start() {
    if (_disposed) return;
    _connectivitySub?.cancel();
    _pollTimer?.cancel();

    _connectivitySub = _connectivity.onConnectivityChanged.listen((isOnline) {
      if (isOnline) {
        unawaited(flush());
      }
    });

    _pollTimer = Timer.periodic(pollInterval, (_) {
      unawaited(flush());
    });

    unawaited(flush());
  }

  void dispose() {
    _disposed = true;
    unawaited(_connectivitySub?.cancel());
    _connectivitySub = null;
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  Future<void> flush() async {
    if (_isFlushing || _disposed) return;
    _isFlushing = true;

    try {
      if (!await _connectivity.isOnline) return;

      final currentTime = _now();
      final dueOps = await _outboxDao.getDueOps(currentTime);

      for (final op in dueOps) {
        if (_disposed) break;
        // Failed ops stay in the outbox until the user explicitly retries them.
        if (op.attempts >= maxAttempts) continue;

        final outcome = await _processOp(op);
        if (outcome == _OpOutcome.stopForOffline) {
          break;
        }
      }
    } catch (_) {
      // Swallow unexpected errors so fire-and-forget triggers never crash callers.
    } finally {
      _isFlushing = false;
    }
  }

  Future<void> retryFailed() async {
    final failedOps = await _outboxDao.getFailedOps(maxAttempts: maxAttempts);
    for (final op in failedOps) {
      await _outboxDao.updateOp(
        op.id,
        const SyncOutboxCompanion(
          attempts: Value(0),
          nextRetryAt: Value(null),
          lastError: Value(null),
        ),
      );
      if (op.opType != SyncOpType.delete) {
        await _contactsDao.updateContact(
          op.contactLocalId,
          const ContactsCompanion(
            syncStatus: Value(SyncStatus.pending),
          ),
        );
      }
    }

    await flush();
  }

  Future<_OpOutcome> _processOp(SyncOutboxRow op) async {
    final Map<String, dynamic> payload;
    try {
      final decoded = jsonDecode(op.payload);
      if (decoded is! Map) {
        await _handleRetryableFailure(
          op,
          const ParseFailure('Invalid outbox payload.'),
        );
        return _OpOutcome.continueNext;
      }
      payload = Map<String, dynamic>.from(decoded);
    } on FormatException catch (e) {
      await _handleRetryableFailure(op, ParseFailure(e.message));
      return _OpOutcome.continueNext;
    }

    return switch (op.opType) {
      SyncOpType.create => _processCreate(op, payload),
      SyncOpType.update => _processUpdate(op, payload),
      SyncOpType.delete => _processDelete(op, payload),
    };
  }

  Future<_OpOutcome> _processCreate(
    SyncOutboxRow op,
    Map<String, dynamic> payload,
  ) async {
    final dto = ContactDto.fromJson(payload);
    final result = await _remote.createContact(dto);

    if (result case Error<ContactDto>(:final failure)) {
      return _handleFailure(op, failure);
    }

    final created = (result as Success<ContactDto>).value;
    await _completeCreateOrUpdate(op, remoteId: created.remoteId);
    return _OpOutcome.continueNext;
  }

  Future<_OpOutcome> _processUpdate(
    SyncOutboxRow op,
    Map<String, dynamic> payload,
  ) async {
    final remoteId = _extractRemoteId(payload) ??
        (await _contactsDao.getById(op.contactLocalId))?.remoteId;
    if (remoteId == null) {
      return _handleFailure(
        op,
        const ServerFailure('Missing remoteId for update operation.'),
      );
    }

    final dto = ContactDto.fromJson(payload);
    final result = await _remote.updateContact(remoteId, dto);

    if (result case Error<ContactDto>(:final failure)) {
      // Assumption: DummyJSON does not persist locally created users, so HTTP 404
      // on update is treated as a successful sync to avoid retrying forever.
      if (failure is ServerFailure && failure.statusCode == 404) {
        await _completeCreateOrUpdate(op);
        return _OpOutcome.continueNext;
      }
      return _handleFailure(op, failure);
    }

    await _completeCreateOrUpdate(op);
    return _OpOutcome.continueNext;
  }

  Future<_OpOutcome> _processDelete(
    SyncOutboxRow op,
    Map<String, dynamic> payload,
  ) async {
    final remoteId = _extractRemoteId(payload);
    if (remoteId == null) {
      await _completeDelete(op);
      return _OpOutcome.continueNext;
    }

    final result = await _remote.deleteContact(remoteId);

    if (result case Error<void>(:final failure)) {
      // Assumption: DummyJSON does not persist locally created users, so HTTP 404
      // on delete is treated as a successful sync.
      if (failure is ServerFailure && failure.statusCode == 404) {
        await _completeDelete(op);
        return _OpOutcome.continueNext;
      }
      return _handleFailure(op, failure);
    }

    await _completeDelete(op);
    return _OpOutcome.continueNext;
  }

  Future<void> _completeCreateOrUpdate(
    SyncOutboxRow sentOp, {
    int? remoteId,
  }) async {
    // Re-read the op after the remote call returns. If the user edited the
    // contact while the request was in flight, coalescing updated the payload
    // in place—do not delete the op or mark the contact synced, so the next
    // flush sends the newer data.
    final current = await _outboxDao.getById(sentOp.id);
    if (current == null || current.payload != sentOp.payload) {
      return;
    }

    await _contactsDao.updateContact(
      sentOp.contactLocalId,
      ContactsCompanion(
        remoteId: remoteId != null ? Value(remoteId) : const Value.absent(),
        syncStatus: const Value(SyncStatus.synced),
      ),
    );
    await _outboxDao.deleteById(sentOp.id);
  }

  Future<void> _completeDelete(SyncOutboxRow sentOp) async {
    final current = await _outboxDao.getById(sentOp.id);
    if (current == null || current.payload != sentOp.payload) {
      return;
    }
    await _outboxDao.deleteById(sentOp.id);
  }

  Future<_OpOutcome> _handleFailure(SyncOutboxRow op, Failure failure) async {
    // Stop immediately on NetworkFailure without incrementing attempts so the
    // queue stays untouched until connectivity returns.
    if (failure is NetworkFailure) {
      return _OpOutcome.stopForOffline;
    }

    await _handleRetryableFailure(op, failure);
    return _OpOutcome.continueNext;
  }

  Future<void> _handleRetryableFailure(SyncOutboxRow op, Failure failure) async {
    final nextAttempts = op.attempts + 1;
    final backoff = _computeBackoff(nextAttempts);
    final nextRetryAt = _now().add(backoff);

    await _outboxDao.updateOp(
      op.id,
      SyncOutboxCompanion(
        attempts: Value(nextAttempts),
        lastError: Value(failure.message),
        nextRetryAt: Value(nextRetryAt),
      ),
    );

    if (nextAttempts >= maxAttempts && op.opType != SyncOpType.delete) {
      await _contactsDao.updateContact(
        op.contactLocalId,
        const ContactsCompanion(syncStatus: Value(SyncStatus.failed)),
      );
    }
  }

  Duration _computeBackoff(int attempts) {
    final maxSeconds = maxBackoff.inSeconds;
    if (attempts >= 30) return maxBackoff;
    final expSeconds = 1 << attempts; // 2s, 4s, 8s, 16s, 32s, ...
    final clamped = expSeconds < maxSeconds ? expSeconds : maxSeconds;
    return Duration(seconds: clamped);
  }

  int? _extractRemoteId(Map<String, dynamic> payload) {
    final value = payload['remoteId'];
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }
}

enum _OpOutcome { continueNext, stopForOffline }
