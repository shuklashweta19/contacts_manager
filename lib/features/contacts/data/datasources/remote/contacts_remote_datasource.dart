import 'package:dio/dio.dart';

import 'package:contacts_manager/core/errors/failures.dart';
import 'package:contacts_manager/features/contacts/data/models/contact_dto.dart';

const String dummyJsonBaseUrl = 'https://dummyjson.com';

Dio createContactsDio({String baseUrl = dummyJsonBaseUrl}) {
  return Dio(
    BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 10),
      headers: const <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
    ),
  );
}

abstract interface class ContactsRemoteDataSource {
  Future<Result<ContactsPageDto>> fetchPage({
    required int limit,
    required int skip,
  });

  Future<Result<ContactDto>> createContact(ContactDto dto);

  Future<Result<ContactDto>> updateContact(int remoteId, ContactDto dto);

  Future<Result<void>> deleteContact(int remoteId);
}

class ContactsRemoteDataSourceImpl implements ContactsRemoteDataSource {
  ContactsRemoteDataSourceImpl(this._dio);

  final Dio _dio;

  @override
  Future<Result<ContactsPageDto>> fetchPage({
    required int limit,
    required int skip,
  }) async {
    try {
      final response = await _dio.get<Object?>(
        '/users',
        queryParameters: <String, int>{
          'limit': limit,
          'skip': skip,
        },
      );
      final map = _asMap(response.data);
      if (map == null) {
        return const Error(
          ParseFailure('Expected a JSON object for users page.'),
        );
      }
      return Success(ContactsPageDto.fromJson(map));
    } on DioException catch (e) {
      return Error(_mapDioException(e));
    } on FormatException catch (e) {
      return Error(ParseFailure(e.message));
    } on TypeError catch (e) {
      return Error(ParseFailure('Unexpected response shape: $e'));
    }
  }

  @override
  Future<Result<ContactDto>> createContact(ContactDto dto) async {
    try {
      final response = await _dio.post<Object?>(
        '/users/add',
        data: dto.toJson(),
      );
      final map = _asMap(response.data);
      if (map == null) {
        return const Error(
          ParseFailure('Expected a JSON object for created contact.'),
        );
      }
      return Success(ContactDto.fromJson(map));
    } on DioException catch (e) {
      return Error(_mapDioException(e));
    } on FormatException catch (e) {
      return Error(ParseFailure(e.message));
    } on TypeError catch (e) {
      return Error(ParseFailure('Unexpected response shape: $e'));
    }
  }

  @override
  Future<Result<ContactDto>> updateContact(int remoteId, ContactDto dto) async {
    try {
      final response = await _dio.put<Object?>(
        '/users/$remoteId',
        data: dto.toJson(),
      );
      final map = _asMap(response.data);
      if (map == null) {
        return const Error(
          ParseFailure('Expected a JSON object for updated contact.'),
        );
      }
      return Success(ContactDto.fromJson(map));
    } on DioException catch (e) {
      return Error(_mapDioException(e));
    } on FormatException catch (e) {
      return Error(ParseFailure(e.message));
    } on TypeError catch (e) {
      return Error(ParseFailure('Unexpected response shape: $e'));
    }
  }

  @override
  Future<Result<void>> deleteContact(int remoteId) async {
    try {
      await _dio.delete<Object?>('/users/$remoteId');
      return const Success(null);
    } on DioException catch (e) {
      return Error(_mapDioException(e));
    }
  }

  Map<String, dynamic>? _asMap(Object? data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    return null;
  }

  Failure _mapDioException(DioException exception) {
    switch (exception.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return const TimeoutFailure();
      case DioExceptionType.connectionError:
      case DioExceptionType.badCertificate:
        return NetworkFailure(
          exception.message ?? 'Could not reach the server.',
        );
      case DioExceptionType.cancel:
        return const NetworkFailure('Request was cancelled.');
      case DioExceptionType.badResponse:
        final statusCode = exception.response?.statusCode;
        final data = exception.response?.data;
        final serverMessage = (data is Map && data['message'] is String)
            ? data['message'] as String
            : 'Server returned an error'
                '${statusCode != null ? ' ($statusCode)' : ''}.';
        return ServerFailure(serverMessage, statusCode: statusCode);
      case DioExceptionType.unknown:
        return NetworkFailure(
          exception.message ?? 'A network error occurred.',
        );
    }
  }
}
