import 'package:contacts_manager/core/errors/failures.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';
import 'package:contacts_manager/features/contacts/domain/entities/sync_operation.dart';

abstract interface class ContactsRepository {
  Stream<List<Contact>> watchContacts({
    String query = '',
    ContactSort sort = ContactSort.nameAsc,
    bool favoritesOnly = false,
  });

  /// Fetches page 1 from the server and upserts into the local DB.
  /// Returns `true` if more pages may exist on the server.
  Future<Result<bool>> refreshFirstPage();

  /// Fetches the next page based on the local count of rows with a `remoteId`.
  /// Returns `true` if more pages may exist on the server.
  Future<Result<bool>> loadNextPage();

  Future<void> createContact({
    required String firstName,
    required String lastName,
    required String email,
    required String phone,
    String? avatarUrl,
  });

  Future<void> updateContact(Contact contact);

  Future<void> setFavorite(String id, bool isFavorite);

  Future<void> deleteContact(String id);

  Future<Contact?> getById(String id);

  Stream<int> watchPendingCount();

  Stream<int> watchFailedCount();

  Stream<List<SyncOperation>> watchSyncOperations();

  Future<void> retryFailedSync();
}
