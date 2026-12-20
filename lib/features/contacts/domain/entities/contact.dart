import 'package:equatable/equatable.dart';

enum SyncStatus { synced, pending, failed }

enum ContactSort { nameAsc, nameDesc, recentlyAdded }

class Contact extends Equatable {
  const Contact({
    required this.id,
    this.remoteId,
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.phone,
    this.avatarUrl,
    this.isFavorite = false,
    required this.syncStatus,
    required this.updatedAt,
  });

  final String id;
  final int? remoteId;
  final String firstName;
  final String lastName;
  final String email;
  final String phone;
  final String? avatarUrl;
  final bool isFavorite;
  final SyncStatus syncStatus;
  final DateTime updatedAt;

  String get fullName {
    final first = firstName.trim();
    final last = lastName.trim();
    if (first.isEmpty) return last;
    if (last.isEmpty) return first;
    return '$first $last';
  }

  Contact copyWith({
    String? id,
    int? remoteId,
    bool clearRemoteId = false,
    String? firstName,
    String? lastName,
    String? email,
    String? phone,
    String? avatarUrl,
    bool? isFavorite,
    bool clearAvatarUrl = false,
    SyncStatus? syncStatus,
    DateTime? updatedAt,
  }) {
    return Contact(
      id: id ?? this.id,
      remoteId: clearRemoteId ? null : (remoteId ?? this.remoteId),
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      avatarUrl: clearAvatarUrl ? null : (avatarUrl ?? this.avatarUrl),
      isFavorite: isFavorite ?? this.isFavorite,
      syncStatus: syncStatus ?? this.syncStatus,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  List<Object?> get props => [
    id,
    remoteId,
    firstName,
    lastName,
    email,
    phone,
    avatarUrl,
    isFavorite,
    syncStatus,
    updatedAt,
  ];
}
