import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'package:contacts_manager/features/contacts/data/datasources/local/contacts_dao.dart';
import 'package:contacts_manager/features/contacts/data/datasources/local/sync_outbox_dao.dart';
import 'package:contacts_manager/features/contacts/data/datasources/local/tables.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [Contacts, SyncOutbox],
  daos: [ContactsDao, SyncOutboxDao],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : super(
        executor ??
            driftDatabase(
              name: 'contacts_manager_db',
              web: DriftWebOptions(
                sqlite3Wasm: Uri.parse('sqlite3.wasm'),
                driftWorker: Uri.parse('drift_worker.js'),
              ),
            ),
      );

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (migrator, from, to) async {
      if (from < 2) {
        await migrator.addColumn(contacts, contacts.isFavorite);
      }
    },
  );
}
