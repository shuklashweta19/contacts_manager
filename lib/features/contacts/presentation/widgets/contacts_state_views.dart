import 'package:flutter/material.dart';

/// Hand-built shimmer skeleton list for initial loading (no external package).
class ContactsLoadingView extends StatefulWidget {
  const ContactsLoadingView({super.key, this.itemCount = 6});

  final int itemCount;

  @override
  State<ContactsLoadingView> createState() => _ContactsLoadingViewState();
}

class _ContactsLoadingViewState extends State<ContactsLoadingView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1300),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final baseColor = colorScheme.surfaceContainerHighest;
    final highlightColor = colorScheme.surfaceContainerLow;

    return Semantics(
      label: 'Loading contacts',
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value;
          final gradient = LinearGradient(
            begin: Alignment(-1.5 + 3.0 * t, 0),
            end: Alignment(-0.5 + 3.0 * t, 0),
            colors: [baseColor, highlightColor, baseColor],
          );

          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < widget.itemCount; i++) ...[
                  _SkeletonRow(gradient: gradient),
                  if (i < widget.itemCount - 1) const SizedBox(height: 10),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SkeletonRow extends StatelessWidget {
  const _SkeletonRow({required this.gradient});

  final Gradient gradient;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            _ShimmerBox(width: 44, height: 44, radius: 22, gradient: gradient),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  FractionallySizedBox(
                    widthFactor: 0.62,
                    child: _ShimmerBox(
                      height: 14,
                      radius: 6,
                      gradient: gradient,
                    ),
                  ),
                  const SizedBox(height: 8),
                  FractionallySizedBox(
                    widthFactor: 0.85,
                    child: _ShimmerBox(
                      height: 11,
                      radius: 6,
                      gradient: gradient,
                    ),
                  ),
                  const SizedBox(height: 6),
                  FractionallySizedBox(
                    widthFactor: 0.45,
                    child: _ShimmerBox(
                      height: 11,
                      radius: 6,
                      gradient: gradient,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ShimmerBox extends StatelessWidget {
  const _ShimmerBox({
    this.width,
    required this.height,
    required this.radius,
    required this.gradient,
  });

  final double? width;
  final double height;
  final double radius;
  final Gradient gradient;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        gradient: gradient,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

class ContactsEmptyView extends StatelessWidget {
  const ContactsEmptyView({
    super.key,
    required this.isSearching,
    this.isFavoritesOnly = false,
    required this.onAction,
  });

  final bool isSearching;
  final bool isFavoritesOnly;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return _CenteredStateContainer(
      illustration: _LayeredIllustration(
        icon: isSearching
            ? Icons.search_off_rounded
            : isFavoritesOnly
            ? Icons.star_outline
            : Icons.contacts_rounded,
        badgeIcon: isSearching || isFavoritesOnly
            ? Icons.filter_list_off
            : Icons.add,
        outerColor: colorScheme.primaryContainer.withValues(alpha: 0.45),
        innerColor: colorScheme.primaryContainer,
        iconColor: colorScheme.onPrimaryContainer,
        badgeColor: colorScheme.primary,
        badgeIconColor: colorScheme.onPrimary,
      ),
      title: isSearching
          ? 'No matching contacts'
          : isFavoritesOnly
          ? 'No favorite contacts yet'
          : 'No contacts yet',
      message: isSearching
          ? 'Try a different name or email address.'
          : isFavoritesOnly
          ? 'Mark a contact as a favorite to see it here.'
          : 'Add your first contact or pull down to refresh.',
      actionLabel: isSearching
          ? 'Clear search'
          : isFavoritesOnly
          ? 'Show all contacts'
          : 'Add contact',
      onAction: onAction,
    );
  }
}

class ContactsOfflineEmptyView extends StatelessWidget {
  const ContactsOfflineEmptyView({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return _CenteredStateContainer(
      illustration: _LayeredIllustration(
        icon: Icons.wifi_off_rounded,
        badgeIcon: Icons.cloud_off_rounded,
        outerColor: colorScheme.tertiaryContainer.withValues(alpha: 0.45),
        innerColor: colorScheme.tertiaryContainer,
        iconColor: colorScheme.onTertiaryContainer,
        badgeColor: colorScheme.tertiary,
        badgeIconColor: colorScheme.onTertiary,
      ),
      title: 'You are offline',
      message: 'Connect to the internet to load contacts for the first time.',
      actionLabel: 'Retry',
      onAction: onRetry,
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
    final colorScheme = Theme.of(context).colorScheme;
    return _CenteredStateContainer(
      illustration: _LayeredIllustration(
        icon: Icons.error_outline_rounded,
        badgeIcon: Icons.refresh_rounded,
        outerColor: colorScheme.errorContainer.withValues(alpha: 0.5),
        innerColor: colorScheme.errorContainer,
        iconColor: colorScheme.onErrorContainer,
        badgeColor: colorScheme.error,
        badgeIconColor: colorScheme.onError,
      ),
      title: 'Could not load contacts',
      message: message,
      actionLabel: 'Retry',
      onAction: onRetry,
    );
  }
}

class _LayeredIllustration extends StatelessWidget {
  const _LayeredIllustration({
    required this.icon,
    required this.badgeIcon,
    required this.outerColor,
    required this.innerColor,
    required this.iconColor,
    required this.badgeColor,
    required this.badgeIconColor,
  });

  final IconData icon;
  final IconData badgeIcon;
  final Color outerColor;
  final Color innerColor;
  final Color iconColor;
  final Color badgeColor;
  final Color badgeIconColor;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    return SizedBox(
      width: 112,
      height: 112,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 108,
            height: 108,
            decoration: BoxDecoration(
              color: outerColor,
              shape: BoxShape.circle,
            ),
          ),
          Container(
            width: 74,
            height: 74,
            decoration: BoxDecoration(
              color: innerColor,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Icon(icon, size: 36, color: iconColor),
          ),
          Positioned(
            right: 8,
            bottom: 10,
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: badgeColor,
                shape: BoxShape.circle,
                border: Border.all(color: surface, width: 3),
              ),
              child: Icon(badgeIcon, size: 16, color: badgeIconColor),
            ),
          ),
        ],
      ),
    );
  }
}

class _CenteredStateContainer extends StatelessWidget {
  const _CenteredStateContainer({
    required this.illustration,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final Widget illustration;
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              illustration,
              const SizedBox(height: 20),
              Text(
                title,
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                message,
                style: textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              FilledButton.tonal(onPressed: onAction, child: Text(actionLabel)),
            ],
          ),
        ),
      ),
    );
  }
}
