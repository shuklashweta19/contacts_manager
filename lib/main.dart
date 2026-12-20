import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:contacts_manager/core/router/app_router.dart';
import 'package:contacts_manager/core/theme/app_theme.dart';
import 'package:contacts_manager/core/theme/theme_mode_provider.dart';
import 'package:contacts_manager/features/contacts/data/contacts_data_providers.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    const ProviderScope(
      child: ContactsManagerApp(),
    ),
  );
}

class ContactsManagerApp extends ConsumerWidget {
  const ContactsManagerApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Watch once at startup so the sync engine starts immediately and stays
    // alive for the lifetime of the app.
    ref.watch(syncEngineProvider);
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp.router(
      title: 'Contacts Manager',
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      routerConfig: router,
      debugShowCheckedModeBanner: false,
    );
  }
}
