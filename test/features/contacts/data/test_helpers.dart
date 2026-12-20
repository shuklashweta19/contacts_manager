import 'dart:async';

import 'package:mocktail/mocktail.dart';

import 'package:contacts_manager/core/network/connectivity_service.dart';
import 'package:contacts_manager/features/contacts/data/datasources/remote/contacts_remote_datasource.dart';
import 'package:contacts_manager/features/contacts/data/models/contact_dto.dart';

class MockContactsRemoteDataSource extends Mock
    implements ContactsRemoteDataSource {}

class FakeContactDto extends Fake implements ContactDto {}

class FakeConnectivityService implements ConnectivityService {
  FakeConnectivityService({bool initialOnline = true})
      : _isOnline = initialOnline;

  bool _isOnline;
  final StreamController<bool> _controller = StreamController<bool>.broadcast();

  void setOnline(bool online) {
    _isOnline = online;
    _controller.add(online);
  }

  @override
  Future<bool> get isOnline async => _isOnline;

  @override
  Stream<bool> get onConnectivityChanged => _controller.stream;

  Future<void> dispose() => _controller.close();
}

void registerDataFallbacks() {
  registerFallbackValue(FakeContactDto());
}
