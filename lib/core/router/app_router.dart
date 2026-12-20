import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:contacts_manager/features/contacts/presentation/pages/contact_detail_page.dart';
import 'package:contacts_manager/features/contacts/presentation/pages/contact_form_page.dart';
import 'package:contacts_manager/features/contacts/presentation/pages/contacts_list_page.dart';
import 'package:contacts_manager/features/contacts/presentation/pages/sync_activity_page.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(path: '/', builder: (context, state) => const ContactsListPage()),
      GoRoute(
        path: '/sync',
        builder: (context, state) => const SyncActivityPage(),
      ),
      // Declare /contact/new BEFORE /contact/:id so 'new' is not captured as an id.
      GoRoute(
        path: '/contact/new',
        builder: (context, state) => const ContactFormPage(),
      ),
      GoRoute(
        path: '/contact/:id',
        builder: (context, state) =>
            ContactDetailPage(contactId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/contact/:id/edit',
        builder: (context, state) =>
            ContactFormPage(contactId: state.pathParameters['id']),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
