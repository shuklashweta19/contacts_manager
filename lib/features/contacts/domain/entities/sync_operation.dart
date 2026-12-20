import 'package:equatable/equatable.dart';

enum SyncOperationType { create, update, delete }

enum SyncOperationStatus { queued, retrying, failed }

class SyncOperation extends Equatable {
  const SyncOperation({
    required this.id,
    required this.type,
    required this.contactName,
    required this.attempts,
    required this.nextRetryAt,
    required this.lastError,
  });

  static const int maxAttempts = 5;

  final String id;
  final SyncOperationType type;
  final String? contactName;
  final int attempts;
  final DateTime? nextRetryAt;
  final String? lastError;

  SyncOperationStatus get status {
    if (attempts >= maxAttempts) return SyncOperationStatus.failed;
    if (attempts > 0) return SyncOperationStatus.retrying;
    return SyncOperationStatus.queued;
  }

  @override
  List<Object?> get props => [
    id,
    type,
    contactName,
    attempts,
    nextRetryAt,
    lastError,
  ];
}
