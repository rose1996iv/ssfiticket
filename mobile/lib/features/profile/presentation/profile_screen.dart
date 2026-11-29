// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design_system/design_system.dart';
import '../../../core/theme/theme_controller.dart';
import '../../auth/domain/auth_state.dart';
import '../../auth/presentation/auth_controller.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authControllerProvider);
    final themeMode = ref.watch(themeModeControllerProvider);
    final identity =
        authState is AuthAuthenticated ? authState.identity : null;

    return Scaffold(
      appBar: AppBar(title: const Text('Account & Permissions')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: identity == null
                ? const Padding(
                    padding: EdgeInsets.all(AppSpacing.lg),
                    child: EmptyState(
                      icon: Icons.person_off_outlined,
                      title: 'No Active Session',
                      message: 'Sign in to view your server-verified account permissions.',
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Server-Verified Identity',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                  StatusBadge(
                                    label: identity.accountStatus,
                                    tone: identity.isAccountActive
                                        ? StatusTone.success
                                        : StatusTone.error,
                                  ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.md),
                              _InfoRow(
                                label: 'Email',
                                value: identity.email ?? 'Not provided',
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              _InfoRow(
                                label: 'RBAC Roles',
                                value: identity.roles.isEmpty
                                    ? 'None (Non-Staff)'
                                    : identity.roles
                                        .map((r) => r.displayLabel)
                                        .join(', '),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              _InfoRow(
                                label: 'Customer Account Linked',
                                value:
                                    identity.customerProfileLinked ? 'Yes' : 'No',
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Appearance & Theme',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: AppSpacing.xxs),
                              Text(
                                'Applies across all workspaces and persists across restarts.',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              SegmentedButton<ThemeMode>(
                                key: const Key('profile_theme_mode_selector'),
                                segments: const [
                                  ButtonSegment<ThemeMode>(
                                    value: ThemeMode.system,
                                    label: Text('System'),
                                    icon: Icon(Icons.brightness_auto_outlined),
                                  ),
                                  ButtonSegment<ThemeMode>(
                                    value: ThemeMode.light,
                                    label: Text('Light'),
                                    icon: Icon(Icons.light_mode_outlined),
                                  ),
                                  ButtonSegment<ThemeMode>(
                                    value: ThemeMode.dark,
                                    label: Text('Dark'),
                                    icon: Icon(Icons.dark_mode_outlined),
                                  ),
                                ],
                                selected: {themeMode},
                                onSelectionChanged: (selection) {
                                  if (selection.isEmpty) return;
                                  ref
                                      .read(
                                        themeModeControllerProvider.notifier,
                                      )
                                      .setThemeMode(selection.first);
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      AppPrimaryButton(
                        label: 'Refresh Authoritative Roles',
                        icon: Icons.refresh,
                        onPressed: () => ref
                            .read(authControllerProvider.notifier)
                            .refreshRoles(),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      AppSecondaryButton(
                        label: 'Sign Out',
                        icon: Icons.logout,
                        onPressed: () async {
                          final confirmed = await ConfirmationDialog.show(
                            context,
                            title: 'Sign Out',
                            message:
                                'Are you sure you want to end your current SSFI session?',
                            confirmLabel: 'Sign Out',
                            isDestructive: true,
                          );
                          if (confirmed) {
                            await ref
                                .read(authControllerProvider.notifier)
                                .signOut();
                          }
                        },
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 150,
          child: Text(label, style: textTheme.bodySmall),
        ),
        Expanded(
          child: Text(
            value,
            style: textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
