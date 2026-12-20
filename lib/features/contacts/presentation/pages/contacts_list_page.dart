import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:contacts_manager/core/errors/failures.dart';
import 'package:contacts_manager/core/theme/theme_mode_provider.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';
import 'package:contacts_manager/features/contacts/presentation/providers/contacts_providers.dart';
import 'package:contacts_manager/features/contacts/presentation/widgets/contact_avatar.dart';
import 'package:contacts_manager/features/contacts/presentation/widgets/connectivity_indicator.dart';
import 'package:contacts_manager/features/contacts/presentation/widgets/contacts_state_views.dart';
import 'package:contacts_manager/features/contacts/presentation/widgets/sync_status_badge.dart';

class ContactsListPage extends ConsumerStatefulWidget {
  const ContactsListPage({super.key});

  @override
  ConsumerState<ContactsListPage> createState() => _ContactsListPageState();
}

class _ContactsListPageState extends ConsumerState<ContactsListPage> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _clearSearch() {
    _searchController.clear();
    ref.read(contactsListControllerProvider.notifier).clearSearch();
  }

  @override
  Widget build(BuildContext context) {
    final listState = ref.watch(contactsListControllerProvider);
    final controller = ref.read(contactsListControllerProvider.notifier);
    final contactsKey = (
      query: listState.debouncedQuery,
      sort: listState.sort,
      favoritesOnly: listState.favoritesOnly,
    );
    final contactsAsync = ref.watch(contactsStreamProvider(contactsKey));
    final pendingCount = ref.watch(pendingCountProvider).value ?? 0;
    final failedCount = ref.watch(failedCountProvider).value ?? 0;
    final themeMode = ref.watch(themeModeProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Contacts'),
        actions: [
          IconButton(
            onPressed: () => context.push('/sync'),
            tooltip: 'Sync activity',
            icon: const Icon(Icons.sync),
          ),
          PopupMenuButton<ContactSort>(
            tooltip: 'Sort contacts',
            icon: const Icon(Icons.sort, size: 22),
            initialValue: listState.sort,
            onSelected: controller.setSort,
            itemBuilder: (context) => [
              _sortMenuItem(ContactSort.nameAsc, 'Name A–Z', listState.sort),
              _sortMenuItem(ContactSort.nameDesc, 'Name Z–A', listState.sort),
              _sortMenuItem(
                ContactSort.recentlyAdded,
                'Recently added',
                listState.sort,
              ),
            ],
          ),
          PopupMenuButton<ThemeMode>(
            tooltip: 'Theme',
            icon: Icon(switch (themeMode) {
              ThemeMode.light => Icons.light_mode_outlined,
              ThemeMode.dark => Icons.dark_mode_outlined,
              ThemeMode.system => Icons.brightness_auto_outlined,
            }),
            initialValue: themeMode,
            onSelected: (mode) => unawaited(
              ref.read(themeModeProvider.notifier).setThemeMode(mode),
            ),
            itemBuilder: (context) => [
              _themeMenuItem(ThemeMode.system, 'System', themeMode),
              _themeMenuItem(ThemeMode.light, 'Light', themeMode),
              _themeMenuItem(ThemeMode.dark, 'Dark', themeMode),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.push('/contact/new'),
        tooltip: 'Add contact',
        child: const Icon(Icons.person_add),
      ),
      body: SafeArea(
        child: Column(
          children: [
            const ConnectivityIndicator(),
            if (failedCount > 0)
              _FailedSyncBanner(
                count: failedCount,
                onTap: () => context.push('/sync'),
                onRetry: () => unawaited(controller.retryFailedSync()),
              ),
            if (pendingCount > 0 && failedCount == 0)
              _PendingSyncStrip(
                count: pendingCount,
                onTap: () => context.push('/sync'),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: TextField(
                controller: _searchController,
                onChanged: controller.onSearchChanged,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Search name or email',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: listState.rawQuery.isNotEmpty
                      ? IconButton(
                          onPressed: _clearSearch,
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.clear),
                        )
                      : null,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: FilterChip(
                  avatar: const Icon(Icons.star_outline, size: 18),
                  label: const Text('Favorites only'),
                  selected: listState.favoritesOnly,
                  onSelected: controller.setFavoritesOnly,
                ),
              ),
            ),
            if (listState.refreshError != null &&
                (contactsAsync.value?.isNotEmpty ?? false))
              _RefreshErrorBanner(
                failure: listState.refreshError!,
                onRetry: () => unawaited(controller.refreshFirstPage()),
                onDismiss: controller.dismissRefreshError,
              ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: controller.refreshFirstPage,
                child: _buildBody(
                  context: context,
                  listState: listState,
                  controller: controller,
                  contactsAsync: contactsAsync,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  PopupMenuItem<ContactSort> _sortMenuItem(
    ContactSort value,
    String label,
    ContactSort current,
  ) {
    final isSelected = value == current;
    return PopupMenuItem<ContactSort>(
      value: value,
      child: Row(
        children: [
          Icon(
            Icons.check,
            size: 18,
            color: isSelected
                ? Theme.of(context).colorScheme.primary
                : Colors.transparent,
          ),
          const SizedBox(width: 8),
          Text(label),
        ],
      ),
    );
  }

  PopupMenuItem<ThemeMode> _themeMenuItem(
    ThemeMode value,
    String label,
    ThemeMode current,
  ) {
    final isSelected = value == current;
    return PopupMenuItem<ThemeMode>(
      value: value,
      child: Row(
        children: [
          Icon(
            Icons.check,
            size: 18,
            color: isSelected
                ? Theme.of(context).colorScheme.primary
                : Colors.transparent,
          ),
          const SizedBox(width: 8),
          Text(label),
        ],
      ),
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required ContactsListState listState,
    required ContactsListController controller,
    required AsyncValue<List<Contact>> contactsAsync,
  }) {
    final isSearching = listState.debouncedQuery.isNotEmpty;

    Widget scrollableCenter(Widget child) {
      return LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: child,
            ),
          );
        },
      );
    }

    return contactsAsync.when(
      loading: () => scrollableCenter(const ContactsLoadingView()),
      error: (error, _) => scrollableCenter(
        ContactsErrorEmptyView(
          message: 'Could not read local contacts database.',
          onRetry: () => ref.invalidate(
            contactsStreamProvider((
              query: listState.debouncedQuery,
              sort: listState.sort,
              favoritesOnly: listState.favoritesOnly,
            )),
          ),
        ),
      ),
      data: (contacts) {
        if (contacts.isEmpty) {
          if (listState.isInitialLoading && !isSearching) {
            return scrollableCenter(const ContactsLoadingView());
          }
          if (!isSearching && listState.refreshError != null) {
            final error = listState.refreshError!;
            if (error is NetworkFailure) {
              return scrollableCenter(
                ContactsOfflineEmptyView(
                  onRetry: () =>
                      unawaited(controller.refreshFirstPage(isInitial: true)),
                ),
              );
            }
            return scrollableCenter(
              ContactsErrorEmptyView(
                message: error.message,
                onRetry: () =>
                    unawaited(controller.refreshFirstPage(isInitial: true)),
              ),
            );
          }
          return scrollableCenter(
            ContactsEmptyView(
              isSearching: isSearching,
              isFavoritesOnly: listState.favoritesOnly,
              onAction: isSearching
                  ? _clearSearch
                  : listState.favoritesOnly
                  ? () => controller.setFavoritesOnly(false)
                  : () => context.push('/contact/new'),
            ),
          );
        }

        final showFooter =
            !isSearching &&
            !listState.favoritesOnly &&
            (listState.isLoadingMore || listState.loadMoreError != null);
        final showHeaders =
            !isSearching &&
            listState.rawQuery.trim().isEmpty &&
            (listState.sort == ContactSort.nameAsc ||
                listState.sort == ContactSort.nameDesc);
        final entries = _buildContactListEntries(
          contacts,
          sort: listState.sort,
          showHeaders: showHeaders,
        );
        final itemCount = entries.length + (showFooter ? 1 : 0);

        return NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            if (!isSearching &&
                !listState.favoritesOnly &&
                notification.metrics.maxScrollExtent > 0 &&
                notification.metrics.pixels >=
                    notification.metrics.maxScrollExtent - 200) {
              unawaited(controller.loadNextPage());
            }
            return false;
          },
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            itemCount: itemCount,
            itemBuilder: (context, index) {
              if (index >= entries.length) {
                if (listState.loadMoreError != null) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      children: [
                        Text(
                          listState.loadMoreError!.message,
                          textAlign: TextAlign.center,
                        ),
                        TextButton(
                          onPressed: () => unawaited(controller.loadNextPage()),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  );
                }
                return const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    ),
                  ),
                );
              }

              return switch (entries[index]) {
                _ContactSectionEntry(:final label) => Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 16, 6),
                  child: Text(
                    label,
                    key: ValueKey('contact-section-$label'),
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                _ContactRowEntry(:final contact) => _ContactListTile(
                  contact: contact,
                  onTap: () => context.push('/contact/${contact.id}'),
                ),
              };
            },
          ),
        );
      },
    );
  }
}

class _ContactListTile extends StatelessWidget {
  const _ContactListTile({required this.contact, required this.onTap});

  final Contact contact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final displayName = _contactDisplayName(contact);
    final email = contact.email.trim();
    final phone = contact.phone.trim();
    final subtitleLines = <Widget>[
      if (email.isNotEmpty && displayName != email)
        Text(email, maxLines: 1, overflow: TextOverflow.ellipsis),
      if (phone.isNotEmpty)
        Text(phone, maxLines: 1, overflow: TextOverflow.ellipsis),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Card(
        child: ListTile(
          onTap: onTap,
          leading: Hero(
            tag: ContactAvatar.heroTag(contact.id),
            child: ContactAvatar(
              firstName: contact.firstName,
              lastName: contact.lastName,
              avatarUrl: contact.avatarUrl,
            ),
          ),
          title: Text(
            displayName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: subtitleLines.isEmpty
              ? null
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: subtitleLines,
                ),
          trailing:
              contact.isFavorite || contact.syncStatus != SyncStatus.synced
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (contact.isFavorite)
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.tertiary,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.star,
                          size: 16,
                          color: Theme.of(context).colorScheme.onTertiary,
                        ),
                      ),
                    SyncStatusBadge(status: contact.syncStatus),
                  ],
                )
              : null,
        ),
      ),
    );
  }
}

List<_ContactListEntry> _buildContactListEntries(
  List<Contact> contacts, {
  required ContactSort sort,
  required bool showHeaders,
}) {
  if (!showHeaders) {
    return contacts.map(_ContactRowEntry.new).toList(growable: false);
  }

  final groups = <String, List<Contact>>{};
  for (final contact in contacts) {
    final displayName = _contactDisplayName(contact).trim();
    final initial = displayName.isEmpty
        ? ''
        : String.fromCharCode(displayName.runes.first).toUpperCase();
    final section = RegExp(r'^\p{L}$', unicode: true).hasMatch(initial)
        ? initial
        : '#';
    groups.putIfAbsent(section, () => []).add(contact);
  }

  final sections = groups.keys.toList()
    ..sort((left, right) {
      if (left == '#') return right == '#' ? 0 : 1;
      if (right == '#') return -1;
      return sort == ContactSort.nameAsc
          ? left.compareTo(right)
          : right.compareTo(left);
    });

  return [
    for (final section in sections) ...[
      _ContactSectionEntry(section),
      for (final contact in groups[section]!) _ContactRowEntry(contact),
    ],
  ];
}

String _contactDisplayName(Contact contact) => contact.fullName.isNotEmpty
    ? contact.fullName
    : (contact.email.trim().isNotEmpty ? contact.email : '(No name)');

sealed class _ContactListEntry {
  const _ContactListEntry();
}

class _ContactSectionEntry extends _ContactListEntry {
  const _ContactSectionEntry(this.label);

  final String label;
}

class _ContactRowEntry extends _ContactListEntry {
  const _ContactRowEntry(this.contact);

  final Contact contact;
}

class _FailedSyncBanner extends StatelessWidget {
  const _FailedSyncBanner({
    required this.count,
    required this.onTap,
    required this.onRetry,
  });

  final int count;
  final VoidCallback onTap;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final label = count == 1
        ? '1 change failed to sync.'
        : '$count changes failed to sync.';

    return Material(
      color: colorScheme.errorContainer,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Icon(
                Icons.error_outline,
                color: colorScheme.onErrorContainer,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(color: colorScheme.onErrorContainer),
                ),
              ),
              TextButton(
                onPressed: onRetry,
                child: Text(
                  'Retry',
                  style: TextStyle(
                    color: colorScheme.onErrorContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PendingSyncStrip extends StatelessWidget {
  const _PendingSyncStrip({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final label = count == 1 ? '1 change pending' : '$count changes pending';

    return Material(
      color: colorScheme.tertiaryContainer,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            children: [
              Icon(
                Icons.schedule,
                size: 16,
                color: colorScheme.onTertiaryContainer,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: colorScheme.onTertiaryContainer),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RefreshErrorBanner extends StatelessWidget {
  const _RefreshErrorBanner({
    required this.failure,
    required this.onRetry,
    required this.onDismiss,
  });

  final Failure failure;
  final VoidCallback onRetry;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Material(
        color: colorScheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  failure.message,
                  style: TextStyle(color: colorScheme.onTertiaryContainer),
                ),
              ),
              TextButton(onPressed: onRetry, child: const Text('Retry')),
              IconButton(
                onPressed: onDismiss,
                tooltip: 'Dismiss',
                icon: const Icon(Icons.close, size: 18),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
