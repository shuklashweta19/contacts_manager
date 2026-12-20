import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:contacts_manager/core/errors/failures.dart';
import 'package:contacts_manager/features/contacts/data/datasources/remote/contacts_remote_datasource.dart';
import 'package:contacts_manager/features/contacts/data/models/contact_dto.dart';

class MockDio extends Mock implements Dio {}

void main() {
  late MockDio mockDio;
  late ContactsRemoteDataSourceImpl dataSource;

  const sampleDto = ContactDto(
    remoteId: 7,
    firstName: 'Ada',
    lastName: 'Lovelace',
    email: 'ada@example.com',
    phone: '+1 555 0100',
    avatarUrl: 'https://example.com/ada.png',
  );

  RequestOptions req(String path) => RequestOptions(path: path);

  Response<Object?> okResponse(String path, Object? data, {int code = 200}) {
    return Response<Object?>(
      requestOptions: req(path),
      statusCode: code,
      data: data,
    );
  }

  DioException badResponse(
    String path,
    int statusCode, {
    Object? data,
  }) {
    final options = req(path);
    return DioException(
      requestOptions: options,
      type: DioExceptionType.badResponse,
      response: Response<Object?>(
        requestOptions: options,
        statusCode: statusCode,
        data: data,
      ),
    );
  }

  setUp(() {
    mockDio = MockDio();
    dataSource = ContactsRemoteDataSourceImpl(mockDio);
  });

  group('fetchPage error mapping', () {
    test('maps connectionTimeout to TimeoutFailure', () async {
      when(
        () => mockDio.get<Object?>(
          '/users',
          queryParameters: any(named: 'queryParameters'),
        ),
      ).thenThrow(
        DioException(
          requestOptions: req('/users'),
          type: DioExceptionType.connectionTimeout,
        ),
      );

      final result = await dataSource.fetchPage(limit: 20, skip: 0);

      expect(result, isA<Error<ContactsPageDto>>());
      expect((result as Error<ContactsPageDto>).failure, isA<TimeoutFailure>());
    });

    test('maps receiveTimeout to TimeoutFailure', () async {
      when(
        () => mockDio.get<Object?>(
          '/users',
          queryParameters: any(named: 'queryParameters'),
        ),
      ).thenThrow(
        DioException(
          requestOptions: req('/users'),
          type: DioExceptionType.receiveTimeout,
        ),
      );

      final result = await dataSource.fetchPage(limit: 20, skip: 0);

      expect(result, isA<Error<ContactsPageDto>>());
      expect((result as Error<ContactsPageDto>).failure, isA<TimeoutFailure>());
    });

    test('maps connectionError to NetworkFailure', () async {
      when(
        () => mockDio.get<Object?>(
          '/users',
          queryParameters: any(named: 'queryParameters'),
        ),
      ).thenThrow(
        DioException(
          requestOptions: req('/users'),
          type: DioExceptionType.connectionError,
          message: 'Host unreachable',
        ),
      );

      final result = await dataSource.fetchPage(limit: 20, skip: 0);

      expect(result, isA<Error<ContactsPageDto>>());
      final failure = (result as Error<ContactsPageDto>).failure;
      expect(failure, isA<NetworkFailure>());
      expect(failure.message, 'Host unreachable');
    });

    test('maps HTTP 500 to ServerFailure with statusCode 500', () async {
      when(
        () => mockDio.get<Object?>(
          '/users',
          queryParameters: any(named: 'queryParameters'),
        ),
      ).thenThrow(
        badResponse(
          '/users',
          500,
          data: <String, Object?>{'message': 'Internal boom'},
        ),
      );

      final result = await dataSource.fetchPage(limit: 20, skip: 0);

      expect(result, isA<Error<ContactsPageDto>>());
      final failure = (result as Error<ContactsPageDto>).failure;
      expect(failure, isA<ServerFailure>());
      final serverFailure = failure as ServerFailure;
      expect(serverFailure.statusCode, 500);
      expect(serverFailure.message, 'Internal boom');
    });

    test('returns ParseFailure when response body is not a JSON map', () async {
      when(
        () => mockDio.get<Object?>(
          '/users',
          queryParameters: any(named: 'queryParameters'),
        ),
      ).thenAnswer((_) async => okResponse('/users', <Object?>['not', 'a', 'map']));

      final result = await dataSource.fetchPage(limit: 20, skip: 0);

      expect(result, isA<Error<ContactsPageDto>>());
      expect((result as Error<ContactsPageDto>).failure, isA<ParseFailure>());
    });
  });

  group('404 mapping for sync engine', () {
    test('updateContact surfaces 404 as ServerFailure with statusCode 404',
        () async {
      when(
        () => mockDio.put<Object?>(
          '/users/7',
          data: any(named: 'data'),
        ),
      ).thenThrow(badResponse('/users/7', 404));

      final result = await dataSource.updateContact(7, sampleDto);

      expect(result, isA<Error<ContactDto>>());
      final failure = (result as Error<ContactDto>).failure;
      expect(failure, isA<ServerFailure>());
      expect((failure as ServerFailure).statusCode, 404);
    });

    test('deleteContact surfaces 404 as ServerFailure with statusCode 404',
        () async {
      when(() => mockDio.delete<Object?>('/users/7'))
          .thenThrow(badResponse('/users/7', 404));

      final result = await dataSource.deleteContact(7);

      expect(result, isA<Error<void>>());
      final failure = (result as Error<void>).failure;
      expect(failure, isA<ServerFailure>());
      expect((failure as ServerFailure).statusCode, 404);
    });
  });

  group('fetchPage parsing and pagination', () {
    test('returns correct total, skip, limit, and hasMore data', () async {
      when(
        () => mockDio.get<Object?>(
          '/users',
          queryParameters: <String, int>{'limit': 2, 'skip': 0},
        ),
      ).thenAnswer(
        (_) async => okResponse(
          '/users',
          <String, Object?>{
            'users': <Object?>[
              <String, Object?>{
                'id': 1,
                'firstName': 'Ada',
                'lastName': 'Lovelace',
                'email': 'ada@example.com',
                'phone': '+1 555 0100',
                'image': 'https://example.com/1.png',
              },
              <String, Object?>{
                'id': 2,
                'firstName': 'Grace',
                'lastName': 'Hopper',
                'email': 'grace@example.com',
                'phone': '+1 555 0101',
                'image': '  ',
              },
            ],
            'total': 5,
            'skip': 0,
            'limit': 2,
          },
        ),
      );

      final result = await dataSource.fetchPage(limit: 2, skip: 0);

      expect(result, isA<Success<ContactsPageDto>>());
      final page = (result as Success<ContactsPageDto>).value;
      expect(page.total, 5);
      expect(page.skip, 0);
      expect(page.limit, 2);
      expect(page.hasMore, isTrue);
      expect(page.users, hasLength(2));
      expect(page.users[0].remoteId, 1);
      expect(page.users[1].avatarUrl, isNull);
    });

    test('sets hasMore false when skip + users.length reaches total', () async {
      when(
        () => mockDio.get<Object?>(
          '/users',
          queryParameters: <String, int>{'limit': 2, 'skip': 4},
        ),
      ).thenAnswer(
        (_) async => okResponse(
          '/users',
          <String, Object?>{
            'users': <Object?>[
              <String, Object?>{'id': 5, 'firstName': 'Alan'},
            ],
            'total': 5,
            'skip': 4,
            'limit': 2,
          },
        ),
      );

      final result = await dataSource.fetchPage(limit: 2, skip: 4);

      expect(result, isA<Success<ContactsPageDto>>());
      final page = (result as Success<ContactsPageDto>).value;
      expect(page.total, 5);
      expect(page.hasMore, isFalse);
    });

    test('parses null, missing, and wrong-type fields without throwing',
        () async {
      when(
        () => mockDio.get<Object?>(
          '/users',
          queryParameters: <String, int>{'limit': 20, 'skip': 0},
        ),
      ).thenAnswer(
        (_) async => okResponse(
          '/users',
          <String, Object?>{
            'users': <Object?>[
              <String, Object?>{
                'id': '42',
                'firstName': 123,
                'lastName': null,
                'email': true,
                // phone missing
                'image': 999,
              },
              <String, Object?>{
                'id': 'not-a-number',
                // all other fields missing
              },
              'ignored-non-map-entry',
            ],
            'total': 'not-an-int',
            'skip': null,
            'limit': 20.9,
          },
        ),
      );

      final result = await dataSource.fetchPage(limit: 20, skip: 0);

      expect(result, isA<Success<ContactsPageDto>>());
      final page = (result as Success<ContactsPageDto>).value;
      expect(page.users, hasLength(2));
      expect(page.total, 2);
      expect(page.skip, 0);
      expect(page.limit, 20);
      expect(page.hasMore, isFalse);

      expect(page.users[0].remoteId, 42);
      expect(page.users[0].firstName, '123');
      expect(page.users[0].lastName, '');
      expect(page.users[0].email, 'true');
      expect(page.users[0].phone, '');
      expect(page.users[0].avatarUrl, isNull);

      expect(page.users[1].remoteId, isNull);
      expect(page.users[1].firstName, '');
      expect(page.users[1].lastName, '');
      expect(page.users[1].email, '');
      expect(page.users[1].phone, '');
      expect(page.users[1].avatarUrl, isNull);
    });
  });

  group('createContact, updateContact, deleteContact success', () {
    test('createContact posts dto json and returns parsed ContactDto',
        () async {
      when(
        () => mockDio.post<Object?>(
          '/users/add',
          data: sampleDto.toJson(),
        ),
      ).thenAnswer(
        (_) async => okResponse(
          '/users/add',
          <String, Object?>{
            'id': 209,
            'firstName': 'Ada',
            'lastName': 'Lovelace',
            'email': 'ada@example.com',
            'phone': '+1 555 0100',
            'image': 'https://example.com/ada.png',
          },
        ),
      );

      final result = await dataSource.createContact(sampleDto);

      expect(result, isA<Success<ContactDto>>());
      expect((result as Success<ContactDto>).value.remoteId, 209);
    });

    test('deleteContact returns Success(null) on 200', () async {
      when(() => mockDio.delete<Object?>('/users/7'))
          .thenAnswer((_) async => okResponse('/users/7', <String, Object?>{}));

      final result = await dataSource.deleteContact(7);

      expect(result, isA<Success<void>>());
    });
  });
}
