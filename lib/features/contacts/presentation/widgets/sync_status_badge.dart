import 'package:flutter/material.dart';

import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';

class SyncStatusBadge extends StatelessWidget {
  const SyncStatusBadge({
    super.key,
    required this.status,
  });

  final SyncStatus status;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return switch (status) {
      SyncStatus.synced => const SizedBox.shrink(),
      SyncStatus.pending => Tooltip(
          message: 'Pending sync',
          child: Icon(
            Icons.schedule,
            size: 20,
            color: colorScheme.onSurfaceVariant,
            semanticLabel: 'Pending sync',
          ),
        ),
      SyncStatus.failed => Tooltip(
          message: 'Sync failed',
          child: Icon(
            Icons.error_outline,
            size: 20,
            color: colorScheme.error,
            semanticLabel: 'Sync failed',
          ),
        ),
    };
  }
}
