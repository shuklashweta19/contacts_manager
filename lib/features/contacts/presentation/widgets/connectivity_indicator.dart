import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:contacts_manager/features/contacts/presentation/providers/connectivity_status_provider.dart';

class ConnectivityIndicator extends ConsumerStatefulWidget {
  const ConnectivityIndicator({super.key});

  @override
  ConsumerState<ConnectivityIndicator> createState() =>
      _ConnectivityIndicatorState();
}

class _ConnectivityIndicatorState extends ConsumerState<ConnectivityIndicator> {
  Timer? _backOnlineTimer;
  bool _showBackOnline = false;

  @override
  void dispose() {
    _backOnlineTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(connectivityStatusProvider, (previous, next) {
      final wasOffline = previous?.value == false;
      final isOnline = next.value == true;
      if (wasOffline && isOnline) {
        _backOnlineTimer?.cancel();
        setState(() => _showBackOnline = true);
        _backOnlineTimer = Timer(const Duration(seconds: 2), () {
          if (mounted) setState(() => _showBackOnline = false);
        });
      } else if (next.value == false) {
        _backOnlineTimer?.cancel();
        setState(() => _showBackOnline = false);
      }
    });

    final isOnline = ref.watch(connectivityStatusProvider).value;
    if (isOnline == false) {
      return const _ConnectivityBanner(
        message: 'Offline - changes will sync when you\'re back online',
        isBackOnline: false,
      );
    }
    if (isOnline == true && _showBackOnline) {
      return const _ConnectivityBanner(
        message: 'Back online - syncing...',
        isBackOnline: true,
      );
    }
    return const SizedBox.shrink();
  }
}

class _ConnectivityBanner extends StatelessWidget {
  const _ConnectivityBanner({
    required this.message,
    required this.isBackOnline,
  });

  final String message;
  final bool isBackOnline;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final background = isBackOnline
        ? colorScheme.tertiaryContainer
        : colorScheme.errorContainer;
    final foreground = isBackOnline
        ? colorScheme.onTertiaryContainer
        : colorScheme.onErrorContainer;

    return Material(
      color: background,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(
          children: [
            Icon(
              isBackOnline ? Icons.cloud_done_outlined : Icons.cloud_off,
              size: 18,
              color: foreground,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: foreground),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
