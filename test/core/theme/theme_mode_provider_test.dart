import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:contacts_manager/core/theme/theme_mode_provider.dart';
import 'package:contacts_manager/core/theme/theme_storage.dart';

class _FakeThemeStorage implements ThemeStorage {
  _FakeThemeStorage({this.initialMode});

  ThemeMode? initialMode;
  final List<ThemeMode> savedModes = <ThemeMode>[];
  Completer<ThemeMode?>? pendingLoad;

  @override
  Future<ThemeMode?> loadThemeMode() {
    if (pendingLoad != null) return pendingLoad!.future;
    return Future<ThemeMode?>.value(initialMode);
  }

  @override
  Future<void> saveThemeMode(ThemeMode mode) async {
    savedModes.add(mode);
    initialMode = mode;
  }
}

void main() {
  test('defaults to ThemeMode.system when nothing is saved', () async {
    final storage = _FakeThemeStorage();
    final container = ProviderContainer(
      overrides: [themeStorageProvider.overrideWithValue(storage)],
    );
    addTearDown(container.dispose);

    expect(container.read(themeModeProvider), ThemeMode.system);
    await pumpEventQueue();
    expect(container.read(themeModeProvider), ThemeMode.system);
  });

  test('loads saved ThemeMode from storage', () async {
    final storage = _FakeThemeStorage(initialMode: ThemeMode.dark);
    final container = ProviderContainer(
      overrides: [themeStorageProvider.overrideWithValue(storage)],
    );
    addTearDown(container.dispose);

    expect(container.read(themeModeProvider), ThemeMode.system);
    await pumpEventQueue();
    expect(container.read(themeModeProvider), ThemeMode.dark);
  });

  test('setThemeMode updates state immediately and persists choice', () async {
    final storage = _FakeThemeStorage(initialMode: ThemeMode.light);
    final container = ProviderContainer(
      overrides: [themeStorageProvider.overrideWithValue(storage)],
    );
    addTearDown(container.dispose);

    container.read(themeModeProvider);
    await pumpEventQueue();
    expect(container.read(themeModeProvider), ThemeMode.light);

    await container.read(themeModeProvider.notifier).setThemeMode(ThemeMode.dark);

    expect(container.read(themeModeProvider), ThemeMode.dark);
    expect(storage.savedModes, <ThemeMode>[ThemeMode.dark]);
  });

  test('late initial load does not overwrite an explicit user choice',
      () async {
    final storage = _FakeThemeStorage()..pendingLoad = Completer<ThemeMode?>();
    final container = ProviderContainer(
      overrides: [themeStorageProvider.overrideWithValue(storage)],
    );
    addTearDown(container.dispose);

    expect(container.read(themeModeProvider), ThemeMode.system);

    await container
        .read(themeModeProvider.notifier)
        .setThemeMode(ThemeMode.light);
    storage.pendingLoad!.complete(ThemeMode.dark);
    await pumpEventQueue();

    expect(container.read(themeModeProvider), ThemeMode.light);
  });
}
