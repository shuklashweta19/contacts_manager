import 'package:flutter/material.dart';

class ContactsLoadingView extends StatelessWidget {
  const ContactsLoadingView({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Loading contacts...', textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

class ContactsEmptyView extends StatelessWidget {
  const ContactsEmptyView({
    super.key,
    required this.isSearching,
    required this.onAction,
  });

  final bool isSearching;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _CenteredStateContainer(
      icon: isSearching ? Icons.search_off : Icons.contacts_outlined,
      title: isSearching ? 'No matching contacts' : 'No contacts yet',
      message: isSearching
          ? 'Try a different name or email address.'
          : 'Add your first contact or pull down to refresh.',
      actionLabel: isSearching ? 'Clear search' : 'Add contact',
      onAction: onAction,
      iconColor: theme.colorScheme.onSurfaceVariant,
    );
  }
}

class ContactsOfflineEmptyView extends StatelessWidget {
  const ContactsOfflineEmptyView({
    super.key,
    required this.onRetry,
  });

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _CenteredStateContainer(
      icon: Icons.wifi_off,
      title: 'You are offline',
      message: 'Connect to the internet to load contacts for the first time.',
      actionLabel: 'Retry',
      onAction: onRetry,
      iconColor: theme.colorScheme.onSurfaceVariant,
    );
  }
}

class ContactsErrorEmptyView extends StatelessWidget {
  const ContactsErrorEmptyView({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _CenteredStateContainer(
      icon: Icons.error_outline,
      title: 'Could not load contacts',
      message: message,
      actionLabel: 'Retry',
      onAction: onRetry,
      iconColor: theme.colorScheme.error,
    );
  }
}

class _CenteredStateContainer extends StatelessWidget {
  const _CenteredStateContainer({
    required this.icon,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
    required this.iconColor,
  });

  final IconData icon;
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: iconColor),
            const SizedBox(height: 12),
            Text(
              title,
              style: textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton.tonal(
              onPressed: onAction,
              child: Text(actionLabel),
            ),
          ],
        ),
      ),
    );
  }
}
