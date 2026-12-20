import 'package:drift/drift.dart';

import 'package:contacts_manager/features/contacts/data/datasources/local/app_database.dart';
import 'package:contacts_manager/features/contacts/data/datasources/local/tables.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';

part 'contacts_dao.g.dart';

@DriftAccessor(tables: [Contacts])
class ContactsDao extends DatabaseAccessor<AppDatabase>
    with _$ContactsDaoMixin {
  ContactsDao(super.db);

  Stream<List<ContactRow>> watchContacts({
    String query = '',
    ContactSort sort = ContactSort.nameAsc,
    bool favoritesOnly = false,
  }) {
    final trimmed = query.trim();
    final selectQuery = select(contacts)
      ..orderBy(switch (sort) {
        ContactSort.nameAsc => [
          (tbl) => OrderingTerm.asc(tbl.firstName.lower()),
          (tbl) => OrderingTerm.asc(tbl.lastName.lower()),
          (tbl) => OrderingTerm.asc(tbl.id),
        ],
        ContactSort.nameDesc => [
          (tbl) => OrderingTerm.desc(tbl.firstName.lower()),
          (tbl) => OrderingTerm.desc(tbl.lastName.lower()),
          (tbl) => OrderingTerm.asc(tbl.id),
        ],
        ContactSort.recentlyAdded => [
          (tbl) => OrderingTerm.desc(tbl.updatedAt),
          (tbl) => OrderingTerm.asc(tbl.id),
        ],
      });

    if (trimmed.isNotEmpty || favoritesOnly) {
      selectQuery.where((tbl) {
        Expression<bool>? filter;
        if (favoritesOnly) {
          filter = tbl.isFavorite.equals(true);
        }
        if (trimmed.isNotEmpty) {
          final pattern = '%$trimmed%';
          final fullName = tbl.firstName + const Constant(' ') + tbl.lastName;
          final search =
              tbl.firstName.like(pattern) |
              tbl.lastName.like(pattern) |
              fullName.like(pattern) |
              tbl.email.like(pattern);
          filter = filter == null ? search : filter & search;
        }
        return filter!;
      });
    }

    return selectQuery.watch();
  }

  Future<ContactRow?> getById(String id) {
    return (select(
      contacts,
    )..where((tbl) => tbl.id.equals(id))).getSingleOrNull();
  }

  Future<ContactRow?> getByRemoteId(int remoteId) {
    return (select(contacts)
          ..where((tbl) => tbl.remoteId.equals(remoteId))
          ..limit(1))
        .getSingleOrNull();
  }

  Future<int> countWithRemoteId() async {
    final countExp = contacts.id.count();
    final query = selectOnly(contacts)
      ..addColumns([countExp])
      ..where(contacts.remoteId.isNotNull());
    final row = await query.getSingle();
    return row.read(countExp) ?? 0;
  }

  /// Upserts server rows without overwriting local rows that have pending or
  /// failed changes, and preserves the existing local UUID when matched by
  /// `remoteId`.
  Future<void> upsertRemoteBatch(List<ContactsCompanion> rows) async {
    if (rows.isEmpty) return;

    await transaction(() async {
      for (final row in rows) {
        final remoteId = row.remoteId.present ? row.remoteId.value : null;
        if (remoteId == null) continue;

        final existing = await getByRemoteId(remoteId);
        if (existing != null) {
          if (existing.syncStatus == SyncStatus.pending ||
              existing.syncStatus == SyncStatus.failed) {
            continue;
          }

          await (update(
            contacts,
          )..where((tbl) => tbl.id.equals(existing.id))).write(
            row.copyWith(
              id: Value(existing.id),
              isFavorite: Value(existing.isFavorite),
            ),
          );
        } else {
          await into(contacts).insert(row);
        }
      }
    });
  }

  Future<void> insertContact(ContactsCompanion entry) {
    return into(contacts).insert(entry);
  }

  Future<void> updateContact(String id, ContactsCompanion entry) {
    return (update(contacts)..where((tbl) => tbl.id.equals(id))).write(entry);
  }

  Future<void> setFavorite(String id, bool isFavorite) {
    return (update(contacts)..where((tbl) => tbl.id.equals(id))).write(
      ContactsCompanion(isFavorite: Value(isFavorite)),
    );
  }

  Future<int> deleteById(String id) {
    return (delete(contacts)..where((tbl) => tbl.id.equals(id))).go();
  }
}
