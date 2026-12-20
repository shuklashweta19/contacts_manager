import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:contacts_manager/features/contacts/data/datasources/local/app_database.dart';

void main() {
  test(
    'upgrades schema v1 contacts and preserves existing contact data',
    () async {
      final database = AppDatabase(
        NativeDatabase.memory(
          setup: (rawDatabase) {
            rawDatabase.execute('''
            CREATE TABLE contacts (
              id TEXT NOT NULL PRIMARY KEY,
              remote_id INTEGER NULL,
              first_name TEXT NOT NULL,
              last_name TEXT NOT NULL,
              email TEXT NOT NULL,
              phone TEXT NOT NULL,
              avatar_url TEXT NULL,
              sync_status TEXT NOT NULL,
              updated_at INTEGER NOT NULL
            )
          ''');
            rawDatabase.execute('''
            CREATE TABLE sync_outbox (
              id TEXT NOT NULL PRIMARY KEY,
              contact_local_id TEXT NOT NULL,
              op_type TEXT NOT NULL,
              payload TEXT NOT NULL,
              attempts INTEGER NOT NULL DEFAULT 0,
              next_retry_at INTEGER NULL,
              last_error TEXT NULL,
              created_at INTEGER NOT NULL
            )
          ''');
            rawDatabase.execute(
              '''
              INSERT INTO contacts (
                id, remote_id, first_name, last_name, email, phone,
                avatar_url, sync_status, updated_at
              ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            ''',
              [
                'legacy-contact',
                17,
                'Ada',
                'Lovelace',
                'ada@example.com',
                '5550101',
                null,
                'synced',
                1767225600000,
              ],
            );
            rawDatabase.userVersion = 1;
          },
        ),
      );
      addTearDown(database.close);

      final migrated = await database.contactsDao.getById('legacy-contact');

      expect(migrated, isNotNull);
      expect(migrated!.firstName, 'Ada');
      expect(migrated.lastName, 'Lovelace');
      expect(migrated.email, 'ada@example.com');
      expect(migrated.remoteId, 17);
      expect(migrated.isFavorite, isFalse);
      final version = await database
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.data['user_version'], 2);
    },
  );
}
