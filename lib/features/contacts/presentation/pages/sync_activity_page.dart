import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:contacts_manager/features/contacts/domain/entities/sync_operation.dart';
import 'package:contacts_manager/features/contacts/presentation/providers/contacts_providers.dart';

class SyncActivityPage extends ConsumerWidget {
  const SyncActivityPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final operations = ref.watch(syncOperationsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Sync activity')),
      body: operations.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Could not load sync activity.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
        data: (items) {
          if (items.isEmpty) {
            return const Center(child: Text('Everything is synced'));
          }

          final hasFailed = items.any(
            (operation) => operation.status == SyncOperationStatus.failed,
          );
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: hasFailed
                        ? () => unawaited(
                            ref.read(contactsActionsProvider).retryFailedSync(),
                          )
                        : null,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry all failed'),
                  ),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: items.length,
                  itemBuilder: (context, index) =>
                      _SyncOperationCard(operation: items[index]),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SyncOperationCard extends StatelessWidget {
  const _SyncOperationCard({required this.operation});

  final SyncOperation operation;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final statusColor = switch (operation.status) {
      SyncOperationStatus.queued => colorScheme.secondaryContainer,
      SyncOperationStatus.retrying => colorScheme.tertiaryContainer,
      SyncOperationStatus.failed => colorScheme.errorContainer,
    };
    final statusTextColor = switch (operation.status) {
      SyncOperationStatus.queued => colorScheme.onSecondaryContainer,
      SyncOperationStatus.retrying => colorScheme.onTertiaryContainer,
      SyncOperationStatus.failed => colorScheme.onErrorContainer,
    };
    final contactName =
        operation.contactName ??
        (operation.type == SyncOperationType.delete
            ? 'Deleted contact'
            : 'Contact unavailable');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_typeLabel(operation.type)}: $contactName',
                      style: Theme.of(context).textTheme.titleMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Chip(
                    backgroundColor: statusColor,
                    label: Text(
                      _statusLabel(operation.status),
                      style: TextStyle(color: statusTextColor),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text('Attempts: ${operation.attempts}'),
              Text('Next retry: ${_formatDate(operation.nextRetryAt)}'),
              Text('Last error: ${operation.lastError ?? 'None'}'),
            ],
          ),
        ),
      ),
    );
  }

  String _typeLabel(SyncOperationType type) => switch (type) {
    SyncOperationType.create => 'Create',
    SyncOperationType.update => 'Update',
    SyncOperationType.delete => 'Delete',
  };

  String _statusLabel(SyncOperationStatus status) => switch (status) {
    SyncOperationStatus.queued => 'Queued',
    SyncOperationStatus.retrying => 'Retrying',
    SyncOperationStatus.failed => 'Failed',
  };

  String _formatDate(DateTime? date) {
    if (date == null) return 'Not scheduled';
    final local = date.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '${local.year}-$month-$day $hour:$minute';
  }
}
