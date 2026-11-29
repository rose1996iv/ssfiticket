// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssfi_lucky_draw_mobile/app/theme/app_theme.dart';
import 'package:ssfi_lucky_draw_mobile/core/security/secure_token_storage.dart';
import 'package:ssfi_lucky_draw_mobile/core/theme/theme_controller.dart';
import 'package:ssfi_lucky_draw_mobile/features/auth/domain/auth_identity.dart';
import 'package:ssfi_lucky_draw_mobile/features/auth/domain/auth_state.dart';
import 'package:ssfi_lucky_draw_mobile/features/auth/presentation/auth_controller.dart';
import 'package:ssfi_lucky_draw_mobile/features/profile/presentation/profile_screen.dart';

class _InMemoryStore implements SecureKeyValueStore {
  final Map<String, String> _data = {};

  @override
  Future<bool> containsKey(String key) async => _data.containsKey(key);

  @override
  Future<void> delete(String key) async => _data.remove(key);

  @override
  Future<String?> read(String key) async => _data[key];

  @override
  Future<void> write(String key, String value) async => _data[key] = value;
}

class _FixedAuthController extends AuthController {
  @override
  AuthState build() => const AuthAuthenticated(
        identity: AuthIdentity(
          userId: 'u-theme-1',
          email: 'seller1@ssfi.org',
          accountStatus: 'ACTIVE',
          roles: [MobileRbacRole.seller],
          primaryRole: MobileRbacRole.seller,
          customerProfileLinked: false,
        ),
        activeWorkspace: AppWorkspace.seller,
      );
}

void main() {
  group('ThemeModeController Persistence & Cold Restart', () {
    test('defaults to ThemeMode.system and persists Light / Dark across cold restart', () async {
      final store = _InMemoryStore();

      // Initial cold boot with empty store -> System
      final initial = await loadSavedThemeMode(store);
      expect(initial, ThemeMode.system);

      final container1 = ProviderContainer(
        overrides: [
          secureKeyValueStoreProvider.overrideWithValue(store),
          initialThemeModeProvider.overrideWithValue(initial),
        ],
      );
      addTearDown(container1.dispose);
      expect(container1.read(themeModeControllerProvider), ThemeMode.system);

      // Switch to Dark and verify persisted
      await container1
          .read(themeModeControllerProvider.notifier)
          .setThemeMode(ThemeMode.dark);
      expect(container1.read(themeModeControllerProvider), ThemeMode.dark);
      expect(await store.read(kThemeModeStorageKey), 'dark');

      // Simulate cold restart with fresh ProviderContainer reading same store
      final restoredDark = await loadSavedThemeMode(store);
      expect(restoredDark, ThemeMode.dark);

      final container2 = ProviderContainer(
        overrides: [
          secureKeyValueStoreProvider.overrideWithValue(store),
          initialThemeModeProvider.overrideWithValue(restoredDark),
        ],
      );
      addTearDown(container2.dispose);
      expect(container2.read(themeModeControllerProvider), ThemeMode.dark);

      // Switch to Light and verify cold restart
      await container2
          .read(themeModeControllerProvider.notifier)
          .setThemeMode(ThemeMode.light);
      expect(await loadSavedThemeMode(store), ThemeMode.light);
    });

    testWidgets('ProfileScreen toggles System, Light, and Dark themes cleanly', (tester) async {
      final store = _InMemoryStore();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            secureKeyValueStoreProvider.overrideWithValue(store),
            initialThemeModeProvider.overrideWithValue(ThemeMode.system),
            authControllerProvider.overrideWith(_FixedAuthController.new),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              final mode = ref.watch(themeModeControllerProvider);
              return MaterialApp(
                theme: AppTheme.light,
                darkTheme: AppTheme.dark,
                themeMode: mode,
                home: const ProfileScreen(),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('profile_theme_mode_selector')), findsOneWidget);

      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(await store.read(kThemeModeStorageKey), 'dark');

      await tester.tap(find.text('Light'));
      await tester.pumpAndSettle();
      expect(await store.read(kThemeModeStorageKey), 'light');

      await tester.tap(find.text('System'));
      await tester.pumpAndSettle();
      expect(await store.read(kThemeModeStorageKey), 'system');
      expect(tester.takeException(), isNull);
    });
  });
}
