import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:contacts_manager/core/errors/failures.dart';
import 'package:contacts_manager/core/utils/debouncer.dart';
import 'package:contacts_manager/features/contacts/data/contacts_data_providers.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';
import 'package:contacts_manager/features/contacts/domain/entities/sync_operation.dart';
import 'package:contacts_manager/features/contacts/domain/repositories/contacts_repository.dart';

class ContactsListState extends Equatable {
  const ContactsListState({
    this.rawQuery = '',
    this.debouncedQuery = '',
    this.sort = ContactSort.nameAsc,
    this.favoritesOnly = false,
    this.isInitialLoading = true,
    this.isRefreshing = false,
    this.isLoadingMore = false,
    this.hasMore = true,
    this.refreshError,
    this.loadMoreError,
  });

  final String rawQuery;
  final String debouncedQuery;
  final ContactSort sort;
  final bool favoritesOnly;
  final bool isInitialLoading;
  final bool isRefreshing;
  final bool isLoadingMore;
  final bool hasMore;
  final Failure? refreshError;
  final Failure? loadMoreError;

  ContactsListState copyWith({
    String? rawQuery,
    String? debouncedQuery,
    ContactSort? sort,
    bool? favoritesOnly,
    bool? isInitialLoading,
    bool? isRefreshing,
    bool? isLoadingMore,
    bool? hasMore,
    Failure? refreshError,
    bool clearRefreshError = false,
    Failure? loadMoreError,
    bool clearLoadMoreError = false,
  }) {
    return ContactsListState(
      rawQuery: rawQuery ?? this.rawQuery,
      debouncedQuery: debouncedQuery ?? this.debouncedQuery,
      sort: sort ?? this.sort,
      favoritesOnly: favoritesOnly ?? this.favoritesOnly,
      isInitialLoading: isInitialLoading ?? this.isInitialLoading,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMore: hasMore ?? this.hasMore,
      refreshError: clearRefreshError
          ? null
          : (refreshError ?? this.refreshError),
      loadMoreError: clearLoadMoreError
          ? null
          : (loadMoreError ?? this.loadMoreError),
    );
  }

  @override
  List<Object?> get props => [
    rawQuery,
    debouncedQuery,
    sort,
    favoritesOnly,
    isInitialLoading,
    isRefreshing,
    isLoadingMore,
    hasMore,
    refreshError,
    loadMoreError,
  ];
}

class ContactsListController extends Notifier<ContactsListState> {
  late final Debouncer _searchDebouncer;
  bool _isDisposed = false;

  ContactsRepository get _repository => ref.read(contactsRepositoryProvider);

  @override
  ContactsListState build() {
    _isDisposed = false;
    _searchDebouncer = Debouncer(duration: const Duration(milliseconds: 350));
    ref.onDispose(() {
      _isDisposed = true;
      _searchDebouncer.dispose();
    });

    Future.microtask(() => refreshFirstPage(isInitial: true));

    return const ContactsListState();
  }

  void onSearchChanged(String value) {
    state = state.copyWith(rawQuery: value);
    _searchDebouncer.run(() {
      if (_isDisposed) return;
      state = state.copyWith(debouncedQuery: value.trim());
    });
  }

  void clearSearch() {
    _searchDebouncer.cancel();
    state = state.copyWith(rawQuery: '', debouncedQuery: '');
  }

  void setSort(ContactSort sort) {
    if (state.sort == sort) return;
    state = state.copyWith(sort: sort);
  }

  void setFavoritesOnly(bool favoritesOnly) {
    if (state.favoritesOnly == favoritesOnly) return;
    state = state.copyWith(favoritesOnly: favoritesOnly);
  }

  Future<void> refreshFirstPage({bool isInitial = false}) async {
    if (_isDisposed || state.isRefreshing) return;

    state = state.copyWith(
      isRefreshing: true,
      isInitialLoading: isInitial ? true : state.isInitialLoading,
      clearRefreshError: true,
      clearLoadMoreError: true,
    );

    final result = await _repository.refreshFirstPage();
    if (_isDisposed) return;

    switch (result) {
      case Success<bool>(:final value):
        state = state.copyWith(
          isInitialLoading: false,
          isRefreshing: false,
          hasMore: value,
          clearRefreshError: true,
        );
      case Error<bool>(:final failure):
        state = state.copyWith(
          isInitialLoading: false,
          isRefreshing: false,
          refreshError: failure,
        );
    }
  }

  Future<void> loadNextPage() async {
    if (_isDisposed) return;
    if (state.debouncedQuery.isNotEmpty) return;
    if (state.favoritesOnly) return;
    if (state.isInitialLoading || state.isRefreshing || state.isLoadingMore) {
      return;
    }
    if (!state.hasMore) return;

    state = state.copyWith(isLoadingMore: true, clearLoadMoreError: true);

    final result = await _repository.loadNextPage();
    if (_isDisposed) return;

    switch (result) {
      case Success<bool>(:final value):
        state = state.copyWith(
          isLoadingMore: false,
          hasMore: value,
          clearLoadMoreError: true,
        );
      case Error<bool>(:final failure):
        state = state.copyWith(isLoadingMore: false, loadMoreError: failure);
    }
  }

  void dismissRefreshError() {
    state = state.copyWith(clearRefreshError: true);
  }

  Future<void> retryFailedSync() {
    return _repository.retryFailedSync();
  }
}

final contactsListControllerProvider =
    NotifierProvider<ContactsListController, ContactsListState>(
      ContactsListController.new,
    );

typedef ContactsQueryKey = ({
  String query,
  ContactSort sort,
  bool favoritesOnly,
});

/// Keyed by debounced query and sort: when either changes, Riverpod cancels
/// the previous stream subscription so stale emissions never overwrite newer ones.
final contactsStreamProvider = StreamProvider.autoDispose
    .family<List<Contact>, ContactsQueryKey>((ref, key) {
      return ref
          .watch(contactsRepositoryProvider)
          .watchContacts(
            query: key.query,
            sort: key.sort,
            favoritesOnly: key.favoritesOnly,
          );
    });

final contactByIdProvider = StreamProvider.autoDispose.family<Contact?, String>(
  (ref, id) {
    return ref
        .watch(contactsRepositoryProvider)
        .watchContacts()
        .map((contacts) => contacts.where((c) => c.id == id).firstOrNull);
  },
);

final pendingCountProvider = StreamProvider<int>((ref) {
  return ref.watch(contactsRepositoryProvider).watchPendingCount();
});

final failedCountProvider = StreamProvider<int>((ref) {
  return ref.watch(contactsRepositoryProvider).watchFailedCount();
});

final syncOperationsProvider = StreamProvider<List<SyncOperation>>((ref) {
  return ref.watch(contactsRepositoryProvider).watchSyncOperations();
});

/// Presentation-facing handle to repository mutations so pages/widgets do not
/// import the data layer directly.
final contactsActionsProvider = Provider<ContactsRepository>((ref) {
  return ref.watch(contactsRepositoryProvider);
});
