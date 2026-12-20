import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:contacts_manager/core/network/connectivity_service.dart';
import 'package:contacts_manager/features/contacts/data/datasources/local/app_database.dart';
import 'package:contacts_manager/features/contacts/data/datasources/remote/contacts_remote_datasource.dart';
import 'package:contacts_manager/features/contacts/data/repositories/contacts_repository_impl.dart';
import 'package:contacts_manager/features/contacts/data/sync/sync_engine.dart';
import 'package:contacts_manager/features/contacts/domain/repositories/contacts_repository.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final dioProvider = Provider<Dio>((ref) {
  final dio = createContactsDio();
  ref.onDispose(dio.close);
  return dio;
});

final contactsRemoteDataSourceProvider =
    Provider<ContactsRemoteDataSource>((ref) {
  return ContactsRemoteDataSourceImpl(ref.watch(dioProvider));
});

final connectivityServiceProvider = Provider<ConnectivityService>((ref) {
  return ConnectivityPlusService();
});

final syncEngineProvider = Provider<SyncEngine>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final engine = SyncEngine(
    outboxDao: db.syncOutboxDao,
    contactsDao: db.contactsDao,
    remoteDataSource: ref.watch(contactsRemoteDataSourceProvider),
    connectivityService: ref.watch(connectivityServiceProvider),
  );
  engine.start();
  ref.onDispose(engine.dispose);
  return engine;
});

final contactsRepositoryProvider = Provider<ContactsRepository>((ref) {
  return ContactsRepositoryImpl(
    database: ref.watch(appDatabaseProvider),
    remoteDataSource: ref.watch(contactsRemoteDataSourceProvider),
    connectivityService: ref.watch(connectivityServiceProvider),
    // Read lazily inside callbacks to avoid a circular provider dependency.
    onMutation: () => unawaited(ref.read(syncEngineProvider).flush()),
    onRetryFailed: () => ref.read(syncEngineProvider).retryFailed(),
  );
});
