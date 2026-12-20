import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:contacts_manager/core/theme/theme_storage.dart';

final themeStorageProvider = Provider<ThemeStorage>((ref) {
  return const SharedPreferencesThemeStorage();
});

class ThemeModeController extends Notifier<ThemeMode> {
  bool _disposed = false;
  bool _userChanged = false;

  ThemeStorage get _storage => ref.read(themeStorageProvider);

  @override
  ThemeMode build() {
    _disposed = false;
    _userChanged = false;
    ref.onDispose(() {
      _disposed = true;
    });

    unawaited(_loadSavedMode());
    return ThemeMode.system;
  }

  Future<void> _loadSavedMode() async {
    final saved = await _storage.loadThemeMode();
    if (_disposed || _userChanged || saved == null) return;
    state = saved;
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _userChanged = true;
    state = mode;
    await _storage.saveThemeMode(mode);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(
  ThemeModeController.new,
);
