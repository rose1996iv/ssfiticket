// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/presentation/auth_controller.dart';
import '../security/secure_token_storage.dart';

const String kThemeModeStorageKey = 'ssfi_theme_mode_preference_v1';

/// Parses a persisted string into [ThemeMode], defaulting safely to [ThemeMode.system].
ThemeMode parseThemeMode(String? raw) {
  return switch (raw?.trim().toLowerCase()) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };
}

/// Serializes [ThemeMode] for local persistence.
String serializeThemeMode(ThemeMode mode) {
  return switch (mode) {
    ThemeMode.light => 'light',
    ThemeMode.dark => 'dark',
    ThemeMode.system => 'system',
  };
}

/// Loads saved [ThemeMode] prior to `runApp` so cold restart renders without theme flash.
Future<ThemeMode> loadSavedThemeMode(SecureKeyValueStore store) async {
  try {
    final raw = await store.read(kThemeModeStorageKey);
    return parseThemeMode(raw);
  } catch (_) {
    return ThemeMode.system;
  }
}

/// Overridden in `main.dart` with the preloaded preference; defaults to [ThemeMode.system].
final initialThemeModeProvider = Provider<ThemeMode>((ref) => ThemeMode.system);

final themeModeControllerProvider =
    NotifierProvider<ThemeModeController, ThemeMode>(ThemeModeController.new);

class ThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    return ref.watch(initialThemeModeProvider);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    try {
      final store = ref.read(secureKeyValueStoreProvider);
      await store.write(kThemeModeStorageKey, serializeThemeMode(mode));
    } catch (_) {
      // Keep in-memory selection even if platform storage is unavailable in tests
    }
  }

  Future<void> reloadFromStorage() async {
    final store = ref.read(secureKeyValueStoreProvider);
    state = await loadSavedThemeMode(store);
  }
}
