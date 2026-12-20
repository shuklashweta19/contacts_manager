import 'package:drift/drift.dart';

import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';

enum SyncOpType { create, update, delete }

@DataClassName('ContactRow')
class Contacts extends Table {
  TextColumn get id => text()();

  // Intentionally not UNIQUE: DummyJSON returns simulated IDs on POST /users/add
  // that can repeat across multiple local creates.
  IntColumn get remoteId => integer().nullable()();

  TextColumn get firstName => text()();
  TextColumn get lastName => text()();
  TextColumn get email => text()();
  TextColumn get phone => text()();
  TextColumn get avatarUrl => text().nullable()();
  BoolColumn get isFavorite => boolean().withDefault(const Constant(false))();
  TextColumn get syncStatus => textEnum<SyncStatus>()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('SyncOutboxRow')
class SyncOutbox extends Table {
  TextColumn get id => text()();
  TextColumn get contactLocalId => text()();
  TextColumn get opType => textEnum<SyncOpType>()();
  TextColumn get payload => text()();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  DateTimeColumn get nextRetryAt => dateTime().nullable()();
  TextColumn get lastError => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}
