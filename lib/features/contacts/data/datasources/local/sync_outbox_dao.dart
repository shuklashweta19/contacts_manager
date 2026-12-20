import 'package:drift/drift.dart';

import 'package:contacts_manager/features/contacts/data/datasources/local/app_database.dart';
import 'package:contacts_manager/features/contacts/data/datasources/local/tables.dart';

part 'sync_outbox_dao.g.dart';

@DriftAccessor(tables: [SyncOutbox, Contacts])
class SyncOutboxDao extends DatabaseAccessor<AppDatabase>
    with _$SyncOutboxDaoMixin {
  SyncOutboxDao(super.db);

  Future<void> enqueue(SyncOutboxCompanion entry) {
    return into(syncOutbox).insert(entry);
  }

  Future<SyncOutboxRow?> getById(String id) {
    return (select(
      syncOutbox,
    )..where((tbl) => tbl.id.equals(id))).getSingleOrNull();
  }

  Future<List<SyncOutboxRow>> getAllOrdered() {
    return (select(
      syncOutbox,
    )..orderBy([(tbl) => OrderingTerm.asc(tbl.createdAt)])).get();
  }

  Stream<List<(SyncOutboxRow, ContactRow?)>> watchAllWithContacts() {
    final query = select(syncOutbox).join([
      leftOuterJoin(contacts, contacts.id.equalsExp(syncOutbox.contactLocalId)),
    ])..orderBy([OrderingTerm.asc(syncOutbox.createdAt)]);

    return query.watch().map(
      (rows) => rows
          .map(
            (row) => (row.readTable(syncOutbox), row.readTableOrNull(contacts)),
          )
          .toList(growable: false),
    );
  }

  Future<List<SyncOutboxRow>> getDueOps(DateTime now) {
    return (select(syncOutbox)
          ..where(
            (tbl) =>
                tbl.nextRetryAt.isNull() |
                tbl.nextRetryAt.isSmallerOrEqualValue(now),
          )
          ..orderBy([(tbl) => OrderingTerm.asc(tbl.createdAt)]))
        .get();
  }

  Future<List<SyncOutboxRow>> getFailedOps({int maxAttempts = 5}) {
    return (select(syncOutbox)
          ..where((tbl) => tbl.attempts.isBiggerOrEqualValue(maxAttempts))
          ..orderBy([(tbl) => OrderingTerm.asc(tbl.createdAt)]))
        .get();
  }

  Future<List<SyncOutboxRow>> getForContact(String contactLocalId) {
    return (select(syncOutbox)
          ..where((tbl) => tbl.contactLocalId.equals(contactLocalId))
          ..orderBy([(tbl) => OrderingTerm.asc(tbl.createdAt)]))
        .get();
  }

  Future<void> updateOp(String id, SyncOutboxCompanion entry) {
    return (update(syncOutbox)..where((tbl) => tbl.id.equals(id))).write(entry);
  }

  Future<int> deleteById(String id) {
    return (delete(syncOutbox)..where((tbl) => tbl.id.equals(id))).go();
  }

  Future<int> deleteForContact(String contactLocalId) {
    return (delete(
      syncOutbox,
    )..where((tbl) => tbl.contactLocalId.equals(contactLocalId))).go();
  }

  Stream<int> watchCount() {
    final countExp = syncOutbox.id.count();
    final query = selectOnly(syncOutbox)..addColumns([countExp]);
    return query.watchSingle().map((row) => row.read(countExp) ?? 0);
  }

  Stream<int> watchFailedCount({int maxAttempts = 5}) {
    final countExp = syncOutbox.id.count();
    final query = selectOnly(syncOutbox)
      ..addColumns([countExp])
      ..where(syncOutbox.attempts.isBiggerOrEqualValue(maxAttempts));
    return query.watchSingle().map((row) => row.read(countExp) ?? 0);
  }
}
