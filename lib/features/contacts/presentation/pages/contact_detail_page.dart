import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';
import 'package:contacts_manager/features/contacts/presentation/providers/contacts_providers.dart';
import 'package:contacts_manager/features/contacts/presentation/widgets/contact_avatar.dart';

class ContactDetailPage extends ConsumerWidget {
  const ContactDetailPage({super.key, required this.contactId});

  final String contactId;

  Future<void> _confirmAndDelete(
    BuildContext context,
    WidgetRef ref,
    Contact contact,
  ) async {
    final displayName = contact.fullName.isNotEmpty
        ? contact.fullName
        : 'this contact';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Delete contact?'),
          content: Text('Delete $displayName?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !context.mounted) return;

    await ref.read(contactsActionsProvider).deleteContact(contact.id);
    if (context.mounted) {
      context.pop();
    }
  }

  Future<void> _copyValue(
    BuildContext context,
    String label,
    String value,
  ) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('$label copied')));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final contactAsync = ref.watch(contactByIdProvider(contactId));

    return contactAsync.when(
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('Contact')),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (error, _) => Scaffold(
        appBar: AppBar(title: const Text('Contact')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Could not load contact details.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
      data: (contact) {
        if (contact == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Contact')),
            body: SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.person_off_outlined, size: 48),
                      const SizedBox(height: 12),
                      Text(
                        'Contact not found',
                        style: Theme.of(context).textTheme.titleMedium,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'This contact may have been deleted.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton.tonal(
                        onPressed: () {
                          if (context.canPop()) {
                            context.pop();
                          } else {
                            context.go('/');
                          }
                        },
                        child: const Text('Back to contacts'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        final displayName = contact.fullName.isNotEmpty
            ? contact.fullName
            : '(No name)';
        final theme = Theme.of(context);
        final updatedText = _formatTimestamp(contact.updatedAt.toLocal());

        return Scaffold(
          appBar: AppBar(
            title: const Text('Contact'),
            actions: [
              IconButton(
                onPressed: () => unawaited(
                  ref
                      .read(contactsActionsProvider)
                      .setFavorite(contact.id, !contact.isFavorite),
                ),
                tooltip: contact.isFavorite
                    ? 'Remove from favorites'
                    : 'Add to favorites',
                style: contact.isFavorite
                    ? IconButton.styleFrom(
                        backgroundColor: theme.colorScheme.tertiary,
                        foregroundColor: theme.colorScheme.onTertiary,
                      )
                    : null,
                icon: Icon(contact.isFavorite ? Icons.star : Icons.star_border),
              ),
              IconButton(
                onPressed: () => context.push('/contact/${contact.id}/edit'),
                tooltip: 'Edit contact',
                icon: const Icon(Icons.edit_outlined),
              ),
              IconButton(
                onPressed: () => _confirmAndDelete(context, ref, contact),
                tooltip: 'Delete contact',
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Hero(
                      tag: ContactAvatar.heroTag(contact.id),
                      child: ContactAvatar(
                        firstName: contact.firstName,
                        lastName: contact.lastName,
                        avatarUrl: contact.avatarUrl,
                        radius: 44,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    displayName,
                    style: theme.textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  if (contact.syncStatus != SyncStatus.synced) ...[
                    const SizedBox(height: 10),
                    Center(
                      child: Chip(
                        avatar: Icon(
                          contact.syncStatus == SyncStatus.failed
                              ? Icons.error_outline
                              : Icons.schedule,
                          size: 18,
                          color: contact.syncStatus == SyncStatus.failed
                              ? theme.colorScheme.error
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                        label: Text(
                          contact.syncStatus == SyncStatus.failed
                              ? 'Sync failed'
                              : 'Pending sync',
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  Card(
                    child: Column(
                      children: [
                        _DetailTile(
                          icon: Icons.email_outlined,
                          label: 'Email',
                          value: contact.email.trim().isNotEmpty
                              ? contact.email.trim()
                              : 'Not provided',
                          onTap: contact.email.trim().isEmpty
                              ? null
                              : () => _copyValue(
                                  context,
                                  'Email',
                                  contact.email.trim(),
                                ),
                        ),
                        const Divider(height: 1),
                        _DetailTile(
                          icon: Icons.phone_outlined,
                          label: 'Phone',
                          value: contact.phone.trim().isNotEmpty
                              ? contact.phone.trim()
                              : 'Not provided',
                          onTap: contact.phone.trim().isEmpty
                              ? null
                              : () => _copyValue(
                                  context,
                                  'Phone',
                                  contact.phone.trim(),
                                ),
                        ),
                        const Divider(height: 1),
                        _DetailTile(
                          icon: Icons.update,
                          label: 'Last updated',
                          value: updatedText,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  String _formatTimestamp(DateTime dt) {
    final month = dt.month.toString().padLeft(2, '0');
    final day = dt.day.toString().padLeft(2, '0');
    final hour = dt.hour.toString().padLeft(2, '0');
    final minute = dt.minute.toString().padLeft(2, '0');
    return '${dt.year}-$month-$day $hour:$minute';
  }
}

class _DetailTile extends StatelessWidget {
  const _DetailTile({
    required this.icon,
    required this.label,
    required this.value,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return ListTile(
      onTap: onTap,
      leading: Icon(icon),
      title: Text(label, style: textTheme.labelMedium),
      subtitle: Text(value, style: textTheme.bodyLarge),
      trailing: onTap == null ? null : const Icon(Icons.copy_outlined),
    );
  }
}
