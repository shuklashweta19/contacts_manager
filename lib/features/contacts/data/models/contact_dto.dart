import 'package:equatable/equatable.dart';

import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';

class ContactDto extends Equatable {
  const ContactDto({
    this.remoteId,
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.phone,
    this.avatarUrl,
  });

  final int? remoteId;
  final String firstName;
  final String lastName;
  final String email;
  final String phone;
  final String? avatarUrl;

  factory ContactDto.fromJson(Map<String, dynamic> json) {
    final rawImage = json['image'];
    final imageStr = rawImage is String ? rawImage.trim() : null;

    return ContactDto(
      remoteId: _parseInt(json['id']),
      firstName: _parseString(json['firstName']),
      lastName: _parseString(json['lastName']),
      email: _parseString(json['email']),
      phone: _parseString(json['phone']),
      avatarUrl: (imageStr != null && imageStr.isNotEmpty) ? imageStr : null,
    );
  }

  factory ContactDto.fromDomain(Contact contact) {
    return ContactDto(
      remoteId: contact.remoteId,
      firstName: contact.firstName,
      lastName: contact.lastName,
      email: contact.email,
      phone: contact.phone,
      avatarUrl: contact.avatarUrl,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (remoteId != null) 'remoteId': remoteId,
      'firstName': firstName,
      'lastName': lastName,
      'email': email,
      'phone': phone,
      if (avatarUrl != null && avatarUrl!.isNotEmpty) 'image': avatarUrl,
    };
  }

  Contact toDomain({
    required String localId,
    required SyncStatus syncStatus,
    required DateTime updatedAt,
  }) {
    return Contact(
      id: localId,
      remoteId: remoteId,
      firstName: firstName,
      lastName: lastName,
      email: email,
      phone: phone,
      avatarUrl: avatarUrl,
      syncStatus: syncStatus,
      updatedAt: updatedAt,
    );
  }

  static int? _parseInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }

  static String _parseString(Object? value) {
    if (value is String) return value;
    return value?.toString() ?? '';
  }

  @override
  List<Object?> get props => [
        remoteId,
        firstName,
        lastName,
        email,
        phone,
        avatarUrl,
      ];
}

class ContactsPageDto extends Equatable {
  const ContactsPageDto({
    required this.users,
    required this.total,
    required this.skip,
    required this.limit,
  });

  final List<ContactDto> users;
  final int total;
  final int skip;
  final int limit;

  bool get hasMore => skip + users.length < total;

  factory ContactsPageDto.fromJson(Map<String, dynamic> json) {
    final rawUsers = json['users'];
    final users = <ContactDto>[];
    if (rawUsers is List) {
      for (final item in rawUsers) {
        if (item is Map<String, dynamic>) {
          users.add(ContactDto.fromJson(item));
        } else if (item is Map) {
          users.add(ContactDto.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }

    return ContactsPageDto(
      users: users,
      total: _parseInt(json['total']) ?? users.length,
      skip: _parseInt(json['skip']) ?? 0,
      limit: _parseInt(json['limit']) ?? users.length,
    );
  }

  static int? _parseInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }

  @override
  List<Object?> get props => [users, total, skip, limit];
}
