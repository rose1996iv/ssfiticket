// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/router/route_paths.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/errors/app_failure.dart';
import '../../auth/domain/auth_identity.dart';
import '../../auth/domain/auth_state.dart';
import '../../auth/presentation/auth_controller.dart';
import 'super_admin_controller.dart';

class SuperAdminDashboardScreen extends ConsumerStatefulWidget {
  const SuperAdminDashboardScreen({super.key});

  @override
  ConsumerState<SuperAdminDashboardScreen> createState() =>
      _SuperAdminDashboardScreenState();
}

class _SuperAdminDashboardScreenState
    extends ConsumerState<SuperAdminDashboardScreen> {
  final _dualAuthNotesCtrl = TextEditingController();
  final _screenshotPaymentIdCtrl = TextEditingController();
  final _auditSearchCtrl = TextEditingController();
  String _auditQuery = '';

  static const _destinations = [
    NavDestinationItem(
      label: 'Executive Overview',
      shortLabel: 'Overview',
      icon: Icons.dashboard_outlined,
      selectedIcon: Icons.dashboard,
    ),
    NavDestinationItem(
      label: 'Users & Sellers',
      shortLabel: 'Sellers',
      icon: Icons.groups_outlined,
      selectedIcon: Icons.groups,
    ),
    NavDestinationItem(
      label: 'Dual Authorization',
      shortLabel: 'Dual Auth',
      icon: Icons.verified_user_outlined,
      selectedIcon: Icons.verified_user,
    ),
    NavDestinationItem(
      label: 'Audit & Proof',
      shortLabel: 'Audit',
      icon: Icons.policy_outlined,
      selectedIcon: Icons.policy,
    ),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final config = ref.read(appConfigProvider);
      if (config.isSupabaseConfigured) {
        ref.read(superAdminControllerProvider.notifier).loadOverview();
      }
    });
  }

  @override
  void dispose() {
    _dualAuthNotesCtrl.dispose();
    _screenshotPaymentIdCtrl.dispose();
    _auditSearchCtrl.dispose();
    super.dispose();
  }

  int _tabToIndex(SuperAdminWorkspaceTab tab) => switch (tab) {
        SuperAdminWorkspaceTab.governance => 0,
        SuperAdminWorkspaceTab.usersAndSellers => 1,
        SuperAdminWorkspaceTab.firstPrizeDualAuth => 2,
        SuperAdminWorkspaceTab.auditAndScreenshots => 3,
      };

  SuperAdminWorkspaceTab _indexToTab(int index) => switch (index) {
        1 => SuperAdminWorkspaceTab.usersAndSellers,
        2 => SuperAdminWorkspaceTab.firstPrizeDualAuth,
        3 => SuperAdminWorkspaceTab.auditAndScreenshots,
        _ => SuperAdminWorkspaceTab.governance,
      };

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final identity =
        authState is AuthAuthenticated ? authState.identity : null;
    final allowedWorkspaces = identity?.allowedWorkspaces ?? const [];
    final saState = ref.watch(superAdminControllerProvider);
    final saCtrl = ref.read(superAdminControllerProvider.notifier);
    final gov = saState.overview?.governance;

    final offlineMsg = saState.overviewError is NetworkFailure
        ? saState.overviewError!.message
        : null;

    return AppScaffold(
      title: 'SSFI • Super Admin',
      destinations: _destinations,
      selectedIndex: _tabToIndex(saState.activeTab),
      onDestinationSelected: (idx) => saCtrl.setTab(_indexToTab(idx)),
      offlineMessage: offlineMsg,
      onRetryOffline: saCtrl.loadOverview,
      onRefresh: () async {
        await Future.wait([
          ref.read(authControllerProvider.notifier).refreshRoles(),
          saCtrl.loadOverview(),
        ]);
      },
      actions: [
        IconButton(
          tooltip: 'Refresh session and roles',
          icon: const Icon(Icons.refresh),
          onPressed: () {
            ref.read(authControllerProvider.notifier).refreshRoles();
            saCtrl.loadOverview();
          },
        ),
        IconButton(
          tooltip: 'Profile',
          icon: const Icon(Icons.person_outline),
          onPressed: () => context.push(RoutePaths.profile),
        ),
        IconButton(
          tooltip: 'Sign out',
          icon: const Icon(Icons.logout),
          onPressed: () async {
            final ok = await ConfirmationDialog.show(
              context,
              title: 'Sign Out',
              message: 'End your Super Admin session on this device?',
              confirmLabel: 'Sign Out',
              isDestructive: true,
            );
            if (ok) {
              await ref.read(authControllerProvider.notifier).signOut();
            }
          },
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          WelcomeHeader(
            workspaceTitle: 'Super Admin Workspace',
            subtitle:
                'Executive governance, Policy A four-eyes authorization, seller lifecycle control, and security audit monitoring.',
            roleLabel: 'SUPER ADMIN',
            identityEmail: identity?.email,
            statusBadge: gov != null
                ? StatusBadge(
                    label: 'Campaign: ${gov.campaignStatus}',
                    tone: gov.campaignStatus == 'ACTIVE'
                        ? StatusTone.success
                        : StatusTone.warning,
                  )
                : null,
            metaLine: gov != null
                ? 'Verified Collection: ₹${gov.verifiedCollectionInr.toStringAsFixed(0)} • '
                    'Tickets Sold: ${gov.soldTicketCount}/${gov.totalTicketLimit} • '
                    'Active Sellers: ${gov.activeSellersCount}/${gov.totalSellersCount}'
                : null,
            currentWorkspace: AppWorkspace.superAdmin,
            allowedWorkspaces: allowedWorkspaces,
            onSwitchWorkspace: (ws) {
              final ok = ref
                  .read(authControllerProvider.notifier)
                  .switchWorkspace(ws);
              if (ok && context.mounted) {
                context.go(ws.path);
              }
            },
          ),
          const SizedBox(height: AppSpacing.md),
          _buildQuickSectionChips(saState, saCtrl),
          const SizedBox(height: AppSpacing.md),
          if (saState.actionNotice != null) ...[
            NoticeBanner(
              message: saState.actionNotice!,
              tone: StatusTone.success,
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (saState.actionError != null) ...[
            NoticeBanner(
              message: saState.actionError!.message,
              tone: StatusTone.error,
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (saState.isLoadingOverview && saState.overview == null)
            const LoadingSkeleton(cardCount: 4, height: 92)
          else
            switch (saState.activeTab) {
              SuperAdminWorkspaceTab.governance =>
                _buildGovernanceTab(context, saState, saCtrl),
              SuperAdminWorkspaceTab.usersAndSellers =>
                _buildUsersAndSellersTab(context, saState, saCtrl),
              SuperAdminWorkspaceTab.firstPrizeDualAuth =>
                _buildFirstPrizeDualAuthTab(
                  context,
                  identity,
                  saState,
                  saCtrl,
                ),
              SuperAdminWorkspaceTab.auditAndScreenshots =>
                _buildAuditAndScreenshotsTab(context, saState, saCtrl),
            },
        ],
      ),
    );
  }

  Widget _buildQuickSectionChips(
    SuperAdminState saState,
    SuperAdminController saCtrl,
  ) {
    return Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      children: [
        ChoiceChip(
          label: const Text('System Governance'),
          selected: saState.activeTab == SuperAdminWorkspaceTab.governance,
          onSelected: (_) => saCtrl.setTab(SuperAdminWorkspaceTab.governance),
        ),
        ChoiceChip(
          label: const Text('Users & Seller Lifecycle'),
          selected: saState.activeTab == SuperAdminWorkspaceTab.usersAndSellers,
          onSelected: (_) =>
              saCtrl.setTab(SuperAdminWorkspaceTab.usersAndSellers),
        ),
        ChoiceChip(
          label: const Text('1st Prize Dual Auth'),
          selected:
              saState.activeTab == SuperAdminWorkspaceTab.firstPrizeDualAuth,
          onSelected: (_) =>
              saCtrl.setTab(SuperAdminWorkspaceTab.firstPrizeDualAuth),
        ),
        ChoiceChip(
          label: const Text('Audit & Screenshot Access'),
          selected:
              saState.activeTab == SuperAdminWorkspaceTab.auditAndScreenshots,
          onSelected: (_) =>
              saCtrl.setTab(SuperAdminWorkspaceTab.auditAndScreenshots),
        ),
      ],
    );
  }

  Widget _buildGovernanceTab(
    BuildContext context,
    SuperAdminState saState,
    SuperAdminController saCtrl,
  ) {
    final gov = saState.overview?.governance;
    final dual = saState.overview?.firstPrizeDualAuth;
    final recentLogs = saState.overview?.recentAuditLogs ?? const [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (saState.overviewError != null &&
            saState.overviewError is! NetworkFailure) ...[
          ErrorState(
            title: 'Governance Sync Error',
            message: saState.overviewError!.message,
            retryLabel: 'Retry Governance Sync',
            onRetry: saCtrl.loadOverview,
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (gov != null) ...[
          const SectionHeader(
            title: 'Executive Fundraising Overview',
            subtitle: 'Live server-verified figures from Preview backend',
          ),
          const SizedBox(height: AppSpacing.sm),
          ResponsiveDashboardLayout(
            compactColumns: 2,
            mediumColumns: 2,
            expandedColumns: 4,
            children: [
              KPIStatCard(
                title: 'Verified Collection',
                value: '₹${gov.verifiedCollectionInr.toStringAsFixed(0)}',
                subtitle: '${gov.verifiedPaymentsCount} verified payments',
                icon: Icons.account_balance_wallet_outlined,
                tone: StatusTone.success,
              ),
              KPIStatCard(
                title: 'Tickets Issued',
                value: '${gov.soldTicketCount} / ${gov.totalTicketLimit}',
                subtitle: '${gov.remainingTicketCount} remaining',
                icon: Icons.confirmation_number_outlined,
                tone: StatusTone.accent,
              ),
              KPIStatCard(
                title: 'Pending Review',
                value: '${gov.pendingPaymentsCount}',
                subtitle: 'Awaiting payment verification',
                icon: Icons.pending_actions_outlined,
                tone: gov.pendingPaymentsCount > 0
                    ? StatusTone.warning
                    : StatusTone.neutral,
              ),
              KPIStatCard(
                title: 'Active Sellers',
                value: '${gov.activeSellersCount} / ${gov.totalSellersCount}',
                subtitle: '${gov.totalUsersCount} total profiles',
                icon: Icons.storefront_outlined,
                tone: StatusTone.neutral,
                onTap: () =>
                    saCtrl.setTab(SuperAdminWorkspaceTab.usersAndSellers),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          ResponsiveDashboardLayout(
            compactColumns: 1,
            mediumColumns: 2,
            expandedColumns: 2,
            children: [
              AnalyticsCard(
                title: 'Campaign Ticket Allocation',
                subtitle: gov.campaignName,
                primaryMetric:
                    '${((gov.totalTicketLimit > 0 ? gov.soldTicketCount / gov.totalTicketLimit : 0) * 100).toStringAsFixed(1)}% Sold',
                progress: gov.totalTicketLimit > 0
                    ? gov.soldTicketCount / gov.totalTicketLimit
                    : 0,
                progressLabel:
                    '${gov.soldTicketCount} issued of ${gov.totalTicketLimit} ticket cap (${gov.remainingTicketCount} available)',
                trailingBadge: StatusBadge(
                  label: gov.campaignStatus,
                  tone: gov.campaignStatus == 'ACTIVE'
                      ? StatusTone.success
                      : StatusTone.warning,
                ),
                footerNote:
                    'Time-series daily trend analytics require a dedicated backend endpoint.',
              ),
              ChartCard(
                title: 'Payment & Seller Distribution',
                subtitle: 'Live aggregate verification status',
                segments: [
                  ChartSegment(
                    label: 'Verified Payments',
                    value: gov.verifiedPaymentsCount,
                    tone: StatusTone.success,
                  ),
                  ChartSegment(
                    label: 'Pending Payments',
                    value: gov.pendingPaymentsCount,
                    tone: StatusTone.warning,
                  ),
                  ChartSegment(
                    label: 'Active Sellers',
                    value: gov.activeSellersCount,
                    tone: StatusTone.accent,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (dual != null) ...[
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.all(AppSpacing.md),
              leading: CircleAvatar(
                backgroundColor: AppSemanticColors.of(context).accentContainer,
                child: Icon(
                  Icons.shield_outlined,
                  color: AppSemanticColors.of(context).onAccentContainer,
                ),
              ),
              title: const Text(
                'First Prize Dual Authorization (Policy A)',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${dual.firstPrizeTitle} • Draw: ${dual.drawStatus} • '
                'Approval: ${dual.approval?.status ?? 'NOT REQUESTED'}',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () =>
                  saCtrl.setTab(SuperAdminWorkspaceTab.firstPrizeDualAuth),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        const SectionHeader(
          title: 'Governance Modules',
          subtitle: 'Direct access to authoritative Super Admin controls',
        ),
        const SizedBox(height: AppSpacing.sm),
        ResponsiveDataList(
          items: [
            _moduleCard(
              context,
              icon: Icons.verified_user_outlined,
              title: 'RBAC & Governance',
              subtitle:
                  'User & role roster, active profile checks, and system reports',
              onTap: () =>
                  saCtrl.setTab(SuperAdminWorkspaceTab.usersAndSellers),
            ),
            _moduleCard(
              context,
              icon: Icons.emoji_events_outlined,
              title: 'First Prize Dual Authorization',
              subtitle:
                  'Policy A four-eyes initiation & second-administrator approval',
              onTap: () =>
                  saCtrl.setTab(SuperAdminWorkspaceTab.firstPrizeDualAuth),
            ),
            _moduleCard(
              context,
              icon: Icons.storefront_outlined,
              title: 'Seller Lifecycle',
              subtitle:
                  'Seller activation, deactivation, and personal payment QR status',
              onTap: () =>
                  saCtrl.setTab(SuperAdminWorkspaceTab.usersAndSellers),
            ),
            _moduleCard(
              context,
              icon: Icons.mark_email_read_outlined,
              title: 'Delivery & Audit Status',
              subtitle:
                  'Centralized security audit trail & SUPER_ADMIN screenshot access',
              onTap: () =>
                  saCtrl.setTab(SuperAdminWorkspaceTab.auditAndScreenshots),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        RecentActivityCard(
          title: 'Recent Security & Governance Activity',
          emptyMessage: 'No recent audit events loaded yet.',
          trailingAction: TextButton(
            onPressed: () =>
                saCtrl.setTab(SuperAdminWorkspaceTab.auditAndScreenshots),
            child: const Text('View All'),
          ),
          items: recentLogs.take(4).map((log) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        log.action,
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${log.summary} • ${log.createdAt}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                StatusBadge(label: log.actorRole, tone: StatusTone.neutral),
              ],
            );
          }).toList(growable: false),
        ),
      ],
    );
  }

  Widget _moduleCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final semantic = AppSemanticColors.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.all(AppSpacing.md),
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: semantic.surfaceSubtle,
            borderRadius: BorderRadius.circular(AppRadii.sm),
          ),
          alignment: Alignment.center,
          child: Icon(icon, color: Theme.of(context).colorScheme.primary),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }

  Widget _buildUsersAndSellersTab(
    BuildContext context,
    SuperAdminState saState,
    SuperAdminController saCtrl,
  ) {
    final sellers = saState.overview?.sellers ?? const [];
    final users = saState.overview?.users ?? const [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'Seller Lifecycle Administration (${sellers.length})',
          subtitle: 'Activate or deactivate seller accounts & review UPI QR status',
        ),
        const SizedBox(height: AppSpacing.sm),
        if (sellers.isEmpty)
          const EmptyState(
            icon: Icons.storefront_outlined,
            title: 'No Seller Records',
            message: 'No seller records loaded yet.',
          )
        else
          ResponsiveDataList(
            items: sellers.map((s) {
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${s.displayName} (${s.sellerCode})',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          StatusBadge(
                            label: s.isActive ? 'ACTIVE' : 'INACTIVE',
                            tone: s.isActive
                                ? StatusTone.success
                                : StatusTone.error,
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'Payment QR: ${s.isQrActive ? 'ACTIVE' : 'INACTIVE'}'
                        '${s.upiId != null ? ' • ${s.upiId}' : ''}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Align(
                        alignment: Alignment.centerRight,
                        child: OutlinedButton(
                          key: Key('sa_toggle_seller_${s.id}'),
                          onPressed: saState.isProcessingAction
                              ? null
                              : () async {
                                  final ok = await ConfirmationDialog.show(
                                    context,
                                    title: s.isActive
                                        ? 'Deactivate Seller?'
                                        : 'Reactivate Seller?',
                                    message: s.isActive
                                        ? 'Deactivating ${s.displayName} (${s.sellerCode}) will block new seller operations until reactivated.'
                                        : 'Reactivate ${s.displayName} (${s.sellerCode}) for authorized seller operations?',
                                    confirmLabel:
                                        s.isActive ? 'Deactivate' : 'Reactivate',
                                    isDestructive: s.isActive,
                                  );
                                  if (ok) {
                                    await saCtrl.toggleSellerStatus(
                                      sellerId: s.id,
                                      activate: !s.isActive,
                                    );
                                  }
                                },
                          child: Text(s.isActive ? 'Deactivate' : 'Reactivate'),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(growable: false),
          ),
        const SizedBox(height: AppSpacing.lg),
        SectionHeader(
          title: 'User & Role Directory (${users.length})',
          subtitle: 'Authoritative profiles and staff RBAC assignments',
        ),
        const SizedBox(height: AppSpacing.sm),
        if (users.isEmpty)
          const EmptyState(
            icon: Icons.people_outline,
            title: 'No User Profiles',
            message: 'No user profiles loaded yet.',
          )
        else
          ResponsiveDataList(
            items: users.map((u) {
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              u.fullName,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          StatusBadge(
                            label: u.isActive ? 'ACTIVE' : 'INACTIVE',
                            tone: u.isActive
                                ? StatusTone.success
                                : StatusTone.error,
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        u.email ?? 'No email',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xxs,
                        children: u.roles.isEmpty
                            ? const [
                                StatusBadge(
                                  label: 'No Staff Role',
                                  tone: StatusTone.neutral,
                                ),
                              ]
                            : u.roles
                                .map(
                                  (r) => StatusBadge(
                                    label: r,
                                    tone: StatusTone.accent,
                                  ),
                                )
                                .toList(growable: false),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(growable: false),
          ),
      ],
    );
  }

  Widget _buildFirstPrizeDualAuthTab(
    BuildContext context,
    AuthIdentity? identity,
    SuperAdminState saState,
    SuperAdminController saCtrl,
  ) {
    final dual = saState.overview?.firstPrizeDualAuth;
    if (dual == null) {
      return const LoadingSkeleton(cardCount: 1, height: 140);
    }

    final approval = dual.approval;
    final isSelfInitiator = approval != null &&
        identity != null &&
        approval.initiatorId == identity.userId;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    'First Prize Dual Authorization (Policy A Four-Eyes Control)',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                StatusBadge(
                  label: approval?.status ?? 'NOT REQUESTED',
                  tone: switch (approval?.status) {
                    'APPROVED' => StatusTone.success,
                    'PENDING' => StatusTone.warning,
                    'REJECTED' => StatusTone.error,
                    _ => StatusTone.neutral,
                  },
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Prize: ${dual.firstPrizeTitle} • Draw Status: ${dual.drawStatus} • '
              'Eligible Tickets: ${dual.eligibleTicketCount}',
            ),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              'Locked Snapshot Hash: ${dual.snapshotHash ?? 'Not locked yet'}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const Divider(),
            if (approval == null) ...[
              const Text(
                'Current Approval State: NOT REQUESTED',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: AppSpacing.sm),
              FilledButton.icon(
                key: const Key('sa_initiate_first_prize_button'),
                onPressed: (!dual.canRequestApproval ||
                        saState.isProcessingAction)
                    ? null
                    : () => saCtrl.initiateFirstPrizeApproval(
                          drawId: dual.drawId!,
                          prizeId: dual.firstPrizeId!,
                          snapshotId: dual.lockedSnapshotId!,
                        ),
                icon: const Icon(Icons.security_outlined),
                label: const Text(
                  'Initiate 1st Prize Dual Approval (SUPER_ADMIN Only)',
                ),
              ),
            ] else ...[
              Text(
                'Approval Status: ${approval.status}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: AppSpacing.xxs),
              Text(
                'Initiated by: ${approval.initiatorEmail ?? approval.initiatorId}',
              ),
              if (approval.approverEmail != null)
                Text('Reviewed by: ${approval.approverEmail}'),
              if (approval.reviewNotes != null &&
                  approval.reviewNotes!.isNotEmpty)
                Text('Review Notes: ${approval.reviewNotes}'),
              if (approval.status == 'PENDING') ...[
                const SizedBox(height: AppSpacing.md),
                if (isSelfInitiator)
                  const NoticeBanner(
                    tone: StatusTone.warning,
                    message:
                        'Policy A Four-Eyes Guard: You initiated this request. A separate administrator must approve or reject it.',
                  )
                else ...[
                  TextField(
                    key: const Key('sa_dual_auth_notes_field'),
                    controller: _dualAuthNotesCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Review Notes (optional)',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  ResponsiveDashboardLayout(
                    compactColumns: 1,
                    mediumColumns: 2,
                    expandedColumns: 2,
                    children: [
                      FilledButton(
                        key: const Key('sa_approve_first_prize_button'),
                        onPressed: saState.isProcessingAction
                            ? null
                            : () async {
                                final ok = await ConfirmationDialog.show(
                                  context,
                                  title: 'Approve 1st Prize Draw?',
                                  message:
                                      'Confirm second-administrator Policy A approval bound to the locked snapshot hash.',
                                  confirmLabel: 'Approve',
                                );
                                if (ok) {
                                  await saCtrl.decideFirstPrizeApproval(
                                    approvalId: approval.id,
                                    decision: 'APPROVED',
                                    notes: _dualAuthNotesCtrl.text,
                                  );
                                }
                              },
                        child: const Text('Approve 1st Prize Draw'),
                      ),
                      OutlinedButton(
                        key: const Key('sa_reject_first_prize_button'),
                        onPressed: saState.isProcessingAction
                            ? null
                            : () async {
                                final ok = await ConfirmationDialog.show(
                                  context,
                                  title: 'Reject 1st Prize Request?',
                                  message:
                                      'Reject this pending First Prize dual-authorization request?',
                                  confirmLabel: 'Reject',
                                  isDestructive: true,
                                );
                                if (ok) {
                                  await saCtrl.decideFirstPrizeApproval(
                                    approvalId: approval.id,
                                    decision: 'REJECTED',
                                    notes: _dualAuthNotesCtrl.text,
                                  );
                                }
                              },
                        child: const Text('Reject Request'),
                      ),
                    ],
                  ),
                ],
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildAuditAndScreenshotsTab(
    BuildContext context,
    SuperAdminState saState,
    SuperAdminController saCtrl,
  ) {
    final allLogs = saState.overview?.recentAuditLogs ?? const [];
    final q = _auditQuery.trim().toLowerCase();
    final logs = q.isEmpty
        ? allLogs
        : allLogs
            .where(
              (log) =>
                  log.action.toLowerCase().contains(q) ||
                  log.summary.toLowerCase().contains(q) ||
                  log.actorRole.toLowerCase().contains(q),
            )
            .toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(
          title: 'SUPER_ADMIN Payment Screenshot Signed Access',
          subtitle:
              'Generates a 60-second signed link from private storage and logs an audit entry.',
        ),
        const SizedBox(height: AppSpacing.sm),
        SearchAndFilterBar(
          controller: _screenshotPaymentIdCtrl,
          fieldKey: const Key('sa_screenshot_payment_id_field'),
          buttonKey: const Key('sa_request_screenshot_button'),
          labelText: 'Payment UUID',
          actionLabel: 'Get Signed Link',
          isLoading: saState.isProcessingAction,
          onSubmit: saCtrl.requestPaymentScreenshotAccess,
        ),
        if (saState.screenshotAccess != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Card(
            key: const Key('sa_screenshot_access_card'),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          saState.screenshotAccess!.fileName,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      StatusBadge(
                        label:
                            'TTL ${saState.screenshotAccess!.expiresInSeconds}s',
                        tone: StatusTone.success,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadii.sm),
                    child: Image.network(
                      saState.screenshotAccess!.url,
                      height: 180,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const SizedBox(
                        height: 64,
                        child: Center(
                          child: Icon(Icons.image_outlined, size: 32),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      FilledButton.tonalIcon(
                        key: const Key('sa_open_screenshot_download_button'),
                        onPressed: () async {
                          final uri =
                              Uri.tryParse(saState.screenshotAccess!.url);
                          if (uri == null) return;
                          final launched = await launchUrl(
                            uri,
                            mode: LaunchMode.externalApplication,
                          );
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                launched
                                    ? 'Opening secure 60s signed download in browser...'
                                    : 'Unable to open browser automatically. Tap "Copy Signed Link" instead.',
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.download_outlined, size: 16),
                        label: const Text('Open / Download'),
                      ),
                      OutlinedButton.icon(
                        key: const Key('sa_copy_screenshot_url_button'),
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: saState.screenshotAccess!.url),
                          );
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content:
                                  Text('Signed download link copied (60s TTL).'),
                            ),
                          );
                        },
                        icon: const Icon(Icons.copy, size: 16),
                        label: const Text('Copy Signed Link'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        SectionHeader(
          title: 'Security & Operational Audit Logs (${logs.length})',
          subtitle: 'Authoritative server-recorded audit trail',
        ),
        const SizedBox(height: AppSpacing.xs),
        SearchAndFilterBar(
          controller: _auditSearchCtrl,
          fieldKey: const Key('sa_audit_search_field'),
          buttonKey: const Key('sa_audit_search_button'),
          labelText: 'Filter audit logs by action, actor role, or summary',
          actionLabel: 'Filter',
          isLoading: false,
          onSubmit: (val) => setState(() => _auditQuery = val),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (logs.isEmpty)
          EmptyState(
            icon: Icons.policy_outlined,
            title: 'No Audit Logs',
            message: q.isEmpty
                ? 'No audit log events loaded yet.'
                : 'No audit log events match "$q".',
          )
        else
          ...logs.map(
            (log) => Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Card(
                child: ListTile(
                  dense: true,
                  title: Text(
                    log.action,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text('${log.summary}\n${log.createdAt}'),
                  trailing: StatusBadge(
                    label: log.actorRole,
                    tone: StatusTone.neutral,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
