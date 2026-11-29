// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/route_paths.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/errors/app_failure.dart';
import '../../auth/domain/auth_identity.dart';
import '../../auth/domain/auth_state.dart';
import '../../auth/presentation/auth_controller.dart';
import 'admin_operations_controller.dart';

class AdminDashboardScreen extends ConsumerStatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  ConsumerState<AdminDashboardScreen> createState() =>
      _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends ConsumerState<AdminDashboardScreen> {
  final _paymentSearchCtrl = TextEditingController();
  final _rejectionReasonCtrl = TextEditingController();
  final _directoryQueryCtrl = TextEditingController();

  static const _destinations = [
    NavDestinationItem(
      label: 'Operations Overview',
      shortLabel: 'Overview',
      icon: Icons.dashboard_outlined,
      selectedIcon: Icons.dashboard,
    ),
    NavDestinationItem(
      label: 'Payment Queue',
      shortLabel: 'Payments',
      icon: Icons.receipt_long_outlined,
      selectedIcon: Icons.receipt_long,
    ),
    NavDestinationItem(
      label: 'Directory Lookup',
      shortLabel: 'Lookup',
      icon: Icons.manage_search_outlined,
      selectedIcon: Icons.manage_search,
    ),
    NavDestinationItem(
      label: 'Ticket Deliveries',
      shortLabel: 'Deliveries',
      icon: Icons.mail_outline,
      selectedIcon: Icons.mail,
    ),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final config = ref.read(appConfigProvider);
      if (config.isSupabaseConfigured) {
        final ctrl = ref.read(adminOperationsControllerProvider.notifier);
        ctrl.loadCollectionSummary();
        ctrl.loadPayments();
      }
    });
  }

  @override
  void dispose() {
    _paymentSearchCtrl.dispose();
    _rejectionReasonCtrl.dispose();
    _directoryQueryCtrl.dispose();
    super.dispose();
  }

  int _tabToIndex(AdminWorkspaceTab tab) => switch (tab) {
        AdminWorkspaceTab.overview => 0,
        AdminWorkspaceTab.pendingPayments => 1,
        AdminWorkspaceTab.directoryLookup => 2,
        AdminWorkspaceTab.deliveries => 3,
      };

  void _selectTabIndex(
    int index,
    AdminOperationsState opsState,
    AdminOperationsController opsCtrl,
  ) {
    final tab = switch (index) {
      1 => AdminWorkspaceTab.pendingPayments,
      2 => AdminWorkspaceTab.directoryLookup,
      3 => AdminWorkspaceTab.deliveries,
      _ => AdminWorkspaceTab.overview,
    };
    opsCtrl.setTab(tab);
    if (tab == AdminWorkspaceTab.pendingPayments && opsState.payments.isEmpty) {
      opsCtrl.loadPayments();
    } else if (tab == AdminWorkspaceTab.deliveries &&
        opsState.deliveriesData.deliveries.isEmpty) {
      opsCtrl.loadDeliveries();
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final identity =
        authState is AuthAuthenticated ? authState.identity : null;
    final allowedWorkspaces = identity?.allowedWorkspaces ?? const [];
    final opsState = ref.watch(adminOperationsControllerProvider);
    final opsCtrl = ref.read(adminOperationsControllerProvider.notifier);
    final summary = opsState.summary;

    final offlineMsg = opsState.summaryError is NetworkFailure
        ? opsState.summaryError!.message
        : (opsState.paymentsError is NetworkFailure
            ? opsState.paymentsError!.message
            : null);

    return AppScaffold(
      title: 'SSFI • Admin',
      destinations: _destinations,
      selectedIndex: _tabToIndex(opsState.activeTab),
      onDestinationSelected: (idx) => _selectTabIndex(idx, opsState, opsCtrl),
      offlineMessage: offlineMsg,
      onRetryOffline: () {
        opsCtrl.loadCollectionSummary();
        opsCtrl.loadPayments();
      },
      onRefresh: () async {
        await Future.wait([
          ref.read(authControllerProvider.notifier).refreshRoles(),
          opsCtrl.loadCollectionSummary(),
          opsCtrl.loadPayments(),
        ]);
      },
      actions: [
        IconButton(
          tooltip: 'Refresh session and roles',
          icon: const Icon(Icons.refresh),
          onPressed: () {
            ref.read(authControllerProvider.notifier).refreshRoles();
            opsCtrl.loadCollectionSummary();
            opsCtrl.loadPayments();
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
              message: 'End your Admin session on this device?',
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
            workspaceTitle: 'Admin Operations Workspace',
            subtitle:
                'Daily operational management, payment verification, sequential ticket issuance, and directory lookup.',
            roleLabel: 'ADMIN',
            identityEmail: identity?.email,
            statusBadge: summary != null
                ? StatusBadge(
                    label: 'Campaign: ${summary.campaignStatus}',
                    tone: summary.campaignStatus == 'ACTIVE'
                        ? StatusTone.success
                        : StatusTone.warning,
                  )
                : null,
            metaLine: summary != null
                ? 'Verified Collection: ₹${summary.verifiedCollectionInr.toStringAsFixed(0)} '
                    '(${summary.verifiedPaymentsCount} verified) • '
                    'Tickets Sold: ${summary.soldTicketCount}/${summary.totalTicketLimit} • '
                    'Pending Payments: ${summary.pendingPaymentsCount}'
                : null,
            currentWorkspace: AppWorkspace.admin,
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
          _buildQuickSectionChips(opsState, opsCtrl),
          const SizedBox(height: AppSpacing.md),
          if (opsState.lastDecisionNotice != null) ...[
            NoticeBanner(
              message: opsState.lastDecisionNotice!,
              tone: StatusTone.success,
              icon: Icons.verified_outlined,
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (opsState.selectedPayment != null) ...[
            _buildPaymentDetailCard(context, opsState, opsCtrl),
            const SizedBox(height: AppSpacing.md),
          ],
          switch (opsState.activeTab) {
            AdminWorkspaceTab.overview =>
              _buildOverviewTab(context, opsState, opsCtrl),
            AdminWorkspaceTab.pendingPayments =>
              _buildPendingPaymentsTab(context, opsState, opsCtrl),
            AdminWorkspaceTab.directoryLookup =>
              _buildDirectoryLookupTab(context, opsState, opsCtrl),
            AdminWorkspaceTab.deliveries =>
              _buildDeliveriesTab(context, opsState, opsCtrl),
          },
        ],
      ),
    );
  }

  Widget _buildQuickSectionChips(
    AdminOperationsState opsState,
    AdminOperationsController opsCtrl,
  ) {
    return Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      children: [
        ChoiceChip(
          label: const Text('Collection Summary'),
          selected: opsState.activeTab == AdminWorkspaceTab.overview,
          onSelected: (_) => opsCtrl.setTab(AdminWorkspaceTab.overview),
        ),
        ChoiceChip(
          label: const Text('Pending Payments & Issuance'),
          selected: opsState.activeTab == AdminWorkspaceTab.pendingPayments,
          onSelected: (_) {
            opsCtrl.setTab(AdminWorkspaceTab.pendingPayments);
            if (opsState.payments.isEmpty) {
              opsCtrl.loadPayments();
            }
          },
        ),
        ChoiceChip(
          label: const Text('Seller / Customer / Order Lookup'),
          selected: opsState.activeTab == AdminWorkspaceTab.directoryLookup,
          onSelected: (_) => opsCtrl.setTab(AdminWorkspaceTab.directoryLookup),
        ),
        ChoiceChip(
          key: const Key('admin_tab_deliveries_chip'),
          label: const Text('Ticket Deliveries & Retry'),
          selected: opsState.activeTab == AdminWorkspaceTab.deliveries,
          onSelected: (_) {
            opsCtrl.setTab(AdminWorkspaceTab.deliveries);
            if (opsState.deliveriesData.deliveries.isEmpty) {
              opsCtrl.loadDeliveries();
            }
          },
        ),
      ],
    );
  }

  Widget _buildOverviewTab(
    BuildContext context,
    AdminOperationsState opsState,
    AdminOperationsController opsCtrl,
  ) {
    final summary = opsState.summary;

    if (opsState.isLoadingSummary && summary == null) {
      return const LoadingSkeleton(cardCount: 4, height: 90);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (opsState.summaryError != null &&
            opsState.summaryError is! NetworkFailure) ...[
          ErrorState(
            title: 'Summary Sync Error',
            message: opsState.summaryError!.message,
            retryLabel: 'Retry Summary Sync',
            onRetry: opsCtrl.loadCollectionSummary,
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (summary != null) ...[
          const SectionHeader(
            title: 'Operational Metrics',
            subtitle: 'Live campaign collection & verification queue status',
          ),
          const SizedBox(height: AppSpacing.sm),
          ResponsiveDashboardLayout(
            compactColumns: 2,
            mediumColumns: 2,
            expandedColumns: 4,
            children: [
              KPIStatCard(
                title: 'Verified Collection',
                value: '₹${summary.verifiedCollectionInr.toStringAsFixed(0)}',
                subtitle: '${summary.verifiedPaymentsCount} verified payment(s)',
                icon: Icons.account_balance_wallet_outlined,
                tone: StatusTone.success,
              ),
              KPIStatCard(
                title: 'Tickets Issued',
                value: '${summary.soldTicketCount} / ${summary.totalTicketLimit}',
                subtitle: '${summary.remainingTicketCount} remaining',
                icon: Icons.confirmation_number_outlined,
                tone: StatusTone.accent,
              ),
              KPIStatCard(
                title: 'Pending Verification',
                value: '${summary.pendingPaymentsCount}',
                subtitle: 'Awaiting UTR & proof review',
                icon: Icons.pending_actions_outlined,
                tone: summary.pendingPaymentsCount > 0
                    ? StatusTone.warning
                    : StatusTone.neutral,
                onTap: () {
                  opsCtrl.setTab(AdminWorkspaceTab.pendingPayments);
                  opsCtrl.loadPayments();
                },
              ),
              KPIStatCard(
                title: 'Active Sellers',
                value: '${summary.activeSellersCount}',
                subtitle: '${summary.totalOrdersCount} total orders',
                icon: Icons.people_outline,
                tone: StatusTone.neutral,
                onTap: () => opsCtrl.setTab(AdminWorkspaceTab.directoryLookup),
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
                subtitle: summary.campaignName,
                primaryMetric:
                    '${((summary.totalTicketLimit > 0 ? summary.soldTicketCount / summary.totalTicketLimit : 0) * 100).toStringAsFixed(1)}% Allocated',
                progress: summary.totalTicketLimit > 0
                    ? summary.soldTicketCount / summary.totalTicketLimit
                    : 0,
                progressLabel:
                    '${summary.soldTicketCount} issued • ${summary.remainingTicketCount} remaining of ${summary.totalTicketLimit}',
                trailingBadge: StatusBadge(
                  label: summary.campaignStatus,
                  tone: summary.campaignStatus == 'ACTIVE'
                      ? StatusTone.success
                      : StatusTone.warning,
                ),
              ),
              ChartCard(
                title: 'Payment Verification Breakdown',
                subtitle: 'Authoritative payment queue distribution',
                segments: [
                  ChartSegment(
                    label: 'Verified',
                    value: summary.verifiedPaymentsCount,
                    tone: StatusTone.success,
                  ),
                  ChartSegment(
                    label: 'Pending',
                    value: summary.pendingPaymentsCount,
                    tone: StatusTone.warning,
                  ),
                  ChartSegment(
                    label: 'Rejected',
                    value: summary.rejectedPaymentsCount,
                    tone: StatusTone.error,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        const SectionHeader(
          title: 'Operational Modules',
          subtitle: 'Permitted ADMIN workflows (SUPER_ADMIN-only tools excluded)',
        ),
        const SizedBox(height: AppSpacing.sm),
        ResponsiveDataList(
          items: [
            _moduleCard(
              context,
              icon: Icons.receipt_long_outlined,
              title: 'Orders & Payments',
              subtitle:
                  'Verify submitted payments & issue sequential tickets via issue_tickets()',
              onTap: () {
                opsCtrl.setTab(AdminWorkspaceTab.pendingPayments);
                opsCtrl.loadPayments();
              },
            ),
            _moduleCard(
              context,
              icon: Icons.confirmation_number_outlined,
              title: 'Tickets & Verification',
              subtitle: 'Issued ticket lookup & order search',
              onTap: () => opsCtrl.setTab(AdminWorkspaceTab.directoryLookup),
            ),
            _moduleCard(
              context,
              icon: Icons.people_outline,
              title: 'Sellers & Members',
              subtitle: 'Seller & customer directory lookup',
              onTap: () => opsCtrl.setTab(AdminWorkspaceTab.directoryLookup),
            ),
            _moduleCard(
              context,
              icon: Icons.mail_outline,
              title: 'Delivery Outbox Status',
              subtitle:
                  'Monitor ticket email outbox logs and safely retry FAILED/RETRY deliveries',
              onTap: () {
                opsCtrl.setTab(AdminWorkspaceTab.deliveries);
                opsCtrl.loadDeliveries();
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _moduleCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    VoidCallback? onTap,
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
        trailing: onTap != null ? const Icon(Icons.chevron_right) : null,
        onTap: onTap,
      ),
    );
  }

  Widget _buildPendingPaymentsTab(
    BuildContext context,
    AdminOperationsState opsState,
    AdminOperationsController opsCtrl,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SearchAndFilterBar(
          controller: _paymentSearchCtrl,
          fieldKey: const Key('admin_payments_search_field'),
          labelText: 'Search by order number, UTR, customer, or seller',
          actionLabel: 'Search',
          isLoading: opsState.isLoadingPayments,
          filters: const ['SUBMITTED', 'VERIFIED', 'FAILED', 'ALL'],
          selectedFilter: opsState.paymentStatusFilter,
          onSubmit: (q) => opsCtrl.loadPayments(query: q),
          onFilterSelected: (status) => opsCtrl.loadPayments(status: status),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (opsState.isLoadingPayments && opsState.payments.isEmpty)
          const LoadingSkeleton(cardCount: 3, height: 92)
        else if (opsState.paymentsError != null &&
            opsState.paymentsError is! NetworkFailure)
          ErrorState(
            title: 'Payment Queue Error',
            message: opsState.paymentsError!.message,
            retryLabel: 'Retry Payments Queue',
            onRetry: () => opsCtrl.loadPayments(),
          )
        else if (opsState.payments.isEmpty)
          const EmptyState(
            icon: Icons.receipt_long_outlined,
            title: 'No Matching Payments',
            message: 'No payments found matching the selected filter.',
          )
        else
          ...opsState.payments.map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${item.orderNumber} • ₹${item.amountInr.toStringAsFixed(0)} (${item.quantity} ticket(s))',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          StatusBadge(
                            label: item.status,
                            tone: _paymentTone(item.status),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        'Customer: ${item.customerName} • '
                        'Seller: ${item.sellerCode ?? 'Public'} • '
                        'UTR: ${item.utrReference ?? 'None'}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          StatusBadge(
                            label: item.hasScreenshot
                                ? 'Screenshot Uploaded'
                                : 'Screenshot Missing',
                            tone: item.hasScreenshot
                                ? StatusTone.success
                                : StatusTone.warning,
                          ),
                          TextButton(
                            onPressed: () {
                              _rejectionReasonCtrl.clear();
                              opsCtrl.selectPayment(item);
                            },
                            child: Text(
                              item.isAwaitingVerification
                                  ? 'Review'
                                  : 'Details',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  StatusTone _paymentTone(String status) => switch (status) {
        'VERIFIED' => StatusTone.success,
        'SUBMITTED' => StatusTone.warning,
        'FAILED' || 'REJECTED' => StatusTone.error,
        _ => StatusTone.neutral,
      };

  Widget _buildPaymentDetailCard(
    BuildContext context,
    AdminOperationsState opsState,
    AdminOperationsController opsCtrl,
  ) {
    final item = opsState.selectedPayment!;
    final semantic = AppSemanticColors.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Payment Review • ${item.orderNumber}',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                StatusBadge(
                  label: item.status,
                  tone: _paymentTone(item.status),
                ),
                IconButton(
                  tooltip: 'Close payment review',
                  onPressed: () => opsCtrl.selectPayment(null),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Customer: ${item.customerName} (${item.customerWhatsapp ?? item.customerPhone ?? '—'}) • '
              'Email: ${item.customerEmail ?? '—'}',
            ),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              'Amount: ₹${item.amountInr.toStringAsFixed(2)} • Quantity: ${item.quantity} ticket(s) • '
              'UTR: ${item.utrReference ?? 'Not provided'} • Payer: ${item.payerName ?? 'Not provided'}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              'Attributed Seller: ${item.sellerDisplayName ?? 'Direct/Public'} '
              '${item.sellerCode != null ? '(${item.sellerCode})' : ''} • '
              'Snapshot UPI: ${item.snapshotUpiId ?? '—'} • '
              'Proof Screenshot: ${item.hasScreenshot ? 'Uploaded' : 'Missing'}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (item.sellerReviewStatus != null) ...[
              const SizedBox(height: AppSpacing.xs),
              NoticeBanner(
                tone: StatusTone.accent,
                message:
                    'Seller Advisory Review: ${item.sellerReviewStatus}${item.sellerReviewNote != null ? ' — ${item.sellerReviewNote}' : ''}',
              ),
            ],
            if (item.hasScreenshot) ...[
              const SizedBox(height: AppSpacing.sm),
              if (opsState.screenshotPreview != null) ...[
                Container(
                  key: const Key('admin_screenshot_preview_box'),
                  padding: const EdgeInsets.all(AppSpacing.xs),
                  decoration: BoxDecoration(
                    color: semantic.surfaceSubtle,
                    borderRadius: BorderRadius.circular(AppRadii.md),
                    border: Border.all(color: semantic.borderSubtle),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadii.sm),
                        child: Image.network(
                          opsState.screenshotPreview!.url,
                          height: 180,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => const SizedBox(
                            height: 80,
                            child: Center(
                              child: Icon(Icons.image_outlined, size: 32),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        'View-only signed preview (expires in ${opsState.screenshotPreview!.expiresInSeconds}s). Audit logged.',
                        style: Theme.of(context).textTheme.labelSmall,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      const Center(
                        child: StatusBadge(
                          label: 'View Only • SUPER_ADMIN Required to Download',
                          tone: StatusTone.neutral,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      Center(
                        child: TextButton.icon(
                          key: const Key('admin_refresh_screenshot_button'),
                          onPressed: opsState.isLoadingScreenshotPreview
                              ? null
                              : () =>
                                  opsCtrl.loadPaymentScreenshotPreview(item.id),
                          icon: const Icon(Icons.refresh, size: 16),
                          label: const Text('Refresh Signed Preview'),
                        ),
                      ),
                    ],
                  ),
                ),
              ] else ...[
                OutlinedButton.icon(
                  key: const Key('admin_view_screenshot_button'),
                  onPressed: opsState.isLoadingScreenshotPreview
                      ? null
                      : () => opsCtrl.loadPaymentScreenshotPreview(item.id),
                  icon: const Icon(Icons.visibility_outlined),
                  label: Text(
                    opsState.isLoadingScreenshotPreview
                        ? 'Loading Secure Preview...'
                        : 'View Payment Screenshot (Audited)',
                  ),
                ),
              ],
              if (opsState.screenshotPreviewError != null) ...[
                const SizedBox(height: AppSpacing.xs),
                NoticeBanner(
                  tone: StatusTone.error,
                  message: opsState.screenshotPreviewError!.message,
                ),
                const SizedBox(height: AppSpacing.xxs),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: opsState.isLoadingScreenshotPreview
                        ? null
                        : () => opsCtrl.loadPaymentScreenshotPreview(item.id),
                    icon: const Icon(Icons.refresh, size: 16),
                    label: const Text('Retry Preview'),
                  ),
                ),
              ],
            ],
            if (item.events.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Payment History (${item.events.length} event(s))',
                style: Theme.of(context)
                    .textTheme
                    .labelLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: AppSpacing.xxs),
              ...item.events.take(5).map(
                    (ev) => Text(
                      '• ${ev.eventType} (${ev.createdAt})',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
            ],
            if (item.tickets.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Issued Tickets (${item.tickets.length}): '
                '${item.tickets.map((t) => t.ticketNumber).join(', ')}',
                style: TextStyle(
                  color: semantic.success,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  OutlinedButton.icon(
                    key: const Key('admin_resend_email_button'),
                    onPressed: opsState.isSendingDeliveryAction
                        ? null
                        : () async {
                            final ok = await ConfirmationDialog.show(
                              context,
                              title: 'Resend Ticket Email?',
                              message:
                                  'Queue a ticket confirmation email for ${item.orderNumber}? Duplicate sends are blocked automatically.',
                              confirmLabel: 'Queue Resend',
                            );
                            if (ok) {
                              await opsCtrl.resendOrderTicketEmail(item.orderId);
                            }
                          },
                    icon: const Icon(Icons.forward_to_inbox_outlined, size: 16),
                    label: const Text('Resend Ticket Email'),
                  ),
                  OutlinedButton.icon(
                    key: const Key('admin_prepare_whatsapp_button'),
                    onPressed: opsState.isSendingDeliveryAction
                        ? null
                        : () => opsCtrl.prepareOrderWhatsApp(item.orderId),
                    icon: const Icon(Icons.chat_outlined, size: 16),
                    label: const Text('Prepare WhatsApp Link'),
                  ),
                ],
              ),
              if (opsState.preparedWhatsApp != null &&
                  opsState.preparedWhatsApp!.orderId == item.orderId) ...[
                const SizedBox(height: AppSpacing.xs),
                Container(
                  key: const Key('admin_whatsapp_prepared_box'),
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: semantic.surfaceSubtle,
                    borderRadius: BorderRadius.circular(AppRadii.md),
                    border: Border.all(color: semantic.borderSubtle),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'WhatsApp Click-to-Chat ready for ${opsState.preparedWhatsApp!.recipientMasked}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      TextButton.icon(
                        key: const Key('admin_copy_whatsapp_link_button'),
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: opsState.preparedWhatsApp!.url),
                          );
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('WhatsApp delivery link copied.'),
                            ),
                          );
                        },
                        icon: const Icon(Icons.copy, size: 16),
                        label: const Text('Copy Link'),
                      ),
                    ],
                  ),
                ),
              ],
            ],
            if (opsState.decisionError != null) ...[
              const SizedBox(height: AppSpacing.xs),
              NoticeBanner(
                tone: StatusTone.error,
                message: opsState.decisionError!.message,
              ),
            ],
            if (item.isAwaitingVerification) ...[
              const Divider(),
              FilledButton.icon(
                key: const Key('admin_verify_payment_button'),
                onPressed: opsState.isProcessingDecision
                    ? null
                    : () async {
                        final ok = await ConfirmationDialog.show(
                          context,
                          title: 'Verify Payment & Issue Tickets?',
                          message:
                              'Confirm UTR ${item.utrReference ?? 'reference'} for ${item.orderNumber} (₹${item.amountInr.toStringAsFixed(0)}). This will issue ${item.quantity} sequential ticket(s).',
                          confirmLabel: 'Verify & Issue',
                        );
                        if (ok) {
                          await opsCtrl.verifyPaymentAndIssueTickets(item.id);
                        }
                      },
                icon: const Icon(Icons.check_circle_outline),
                label: Text(
                  opsState.isProcessingDecision
                      ? 'Processing...'
                      : 'Verify Payment & Issue Tickets (issue_tickets)',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                key: const Key('admin_reject_reason_field'),
                controller: _rejectionReasonCtrl,
                decoration: const InputDecoration(
                  labelText: 'Rejection Reason (required to reject, min 3 chars)',
                  isDense: true,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              OutlinedButton.icon(
                key: const Key('admin_reject_payment_button'),
                onPressed: opsState.isProcessingDecision
                    ? null
                    : () async {
                        await opsCtrl.rejectPayment(
                          paymentId: item.id,
                          reason: _rejectionReasonCtrl.text,
                        );
                      },
                icon: const Icon(Icons.cancel_outlined),
                label: const Text('Reject Payment'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDirectoryLookupTab(
    BuildContext context,
    AdminOperationsState opsState,
    AdminOperationsController opsCtrl,
  ) {
    final results = opsState.lookupResults;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SearchAndFilterBar(
          controller: _directoryQueryCtrl,
          fieldKey: const Key('admin_directory_lookup_field'),
          buttonKey: const Key('admin_directory_lookup_button'),
          labelText:
              'Lookup seller code, customer name/phone, or order number',
          actionLabel: 'Lookup',
          isLoading: opsState.isSearchingDirectory,
          filters: const ['ALL', 'SELLERS', 'CUSTOMERS', 'ORDERS'],
          selectedFilter: opsState.lookupType,
          errorText: opsState.lookupError?.message,
          onSubmit: (q) => opsCtrl.searchDirectory(query: q),
          onFilterSelected: (type) => opsCtrl.searchDirectory(
            query: _directoryQueryCtrl.text,
            type: type,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (opsState.isSearchingDirectory)
          const LoadingSkeleton(cardCount: 2, height: 76)
        else if (results.isEmpty && opsState.lookupError == null)
          const EmptyState(
            icon: Icons.manage_search_outlined,
            title: 'Search Directory',
            message:
                'Enter at least 2 characters to search sellers, customers, or orders.',
          )
        else ...[
          if (results.sellers.isNotEmpty) ...[
            SectionHeader(title: 'Sellers (${results.sellers.length})'),
            const SizedBox(height: AppSpacing.xs),
            ResponsiveDataList(
              items: results.sellers
                  .map(
                    (s) => Card(
                      child: ListTile(
                        title: Text(
                          '${s.displayName} (${s.sellerCode})',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          'Account: ${s.isActive ? 'ACTIVE' : 'INACTIVE'} • '
                          'QR: ${s.isQrActive ? 'ACTIVE' : 'INACTIVE'}',
                        ),
                        trailing: StatusBadge(
                          label: s.isActive ? 'ACTIVE' : 'INACTIVE',
                          tone: s.isActive
                              ? StatusTone.success
                              : StatusTone.error,
                        ),
                      ),
                    ),
                  )
                  .toList(growable: false),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          if (results.customers.isNotEmpty) ...[
            SectionHeader(title: 'Customers (${results.customers.length})'),
            const SizedBox(height: AppSpacing.xs),
            ResponsiveDataList(
              items: results.customers
                  .map(
                    (c) => Card(
                      child: ListTile(
                        title: Text(
                          c.fullName,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          'WhatsApp: ${c.whatsappNumber} • Phone: ${c.phone} • '
                          'Email: ${c.email ?? '—'}',
                        ),
                      ),
                    ),
                  )
                  .toList(growable: false),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          if (results.orders.isNotEmpty) ...[
            SectionHeader(title: 'Orders (${results.orders.length})'),
            const SizedBox(height: AppSpacing.xs),
            ResponsiveDataList(
              items: results.orders
                  .map(
                    (o) => Card(
                      child: ListTile(
                        title: Text(
                          '${o.orderNumber} • ₹${o.totalAmountInr.toStringAsFixed(0)} (${o.quantity} ticket(s))',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          'Status: ${o.status} • Customer: ${o.customerName ?? '—'} • '
                          'Seller: ${o.sellerCode ?? 'Public'}',
                        ),
                        trailing: StatusBadge(
                          label: o.status,
                          tone: o.status == 'TICKETS_ISSUED'
                              ? StatusTone.success
                              : StatusTone.warning,
                        ),
                      ),
                    ),
                  )
                  .toList(growable: false),
            ),
          ],
        ],
      ],
    );
  }

  Widget _buildDeliveriesTab(
    BuildContext context,
    AdminOperationsState opsState,
    AdminOperationsController opsCtrl,
  ) {
    final data = opsState.deliveriesData;
    final metrics = data.metrics;
    final deliveries = data.deliveries;

    return Column(
      key: const Key('admin_deliveries_tab'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(
          title: 'Ticket Email Delivery Outbox',
          subtitle:
              'Monitor masked customer delivery jobs and safely re-queue FAILED or RETRY jobs',
        ),
        const SizedBox(height: AppSpacing.sm),
        ResponsiveDashboardLayout(
          compactColumns: 2,
          mediumColumns: 4,
          expandedColumns: 4,
          children: [
            KPIStatCard(
              title: 'Sent',
              value: '${metrics.totalSent}',
              subtitle: 'Delivered emails',
              icon: Icons.mark_email_read_outlined,
              tone: StatusTone.success,
            ),
            KPIStatCard(
              title: 'Queued',
              value: '${metrics.totalQueued}',
              subtitle: 'Awaiting dispatch',
              icon: Icons.schedule_send_outlined,
              tone: StatusTone.accent,
            ),
            KPIStatCard(
              title: 'Failed',
              value: '${metrics.totalFailed}',
              subtitle: 'Eligible for retry',
              icon: Icons.error_outline,
              tone: metrics.totalFailed > 0
                  ? StatusTone.error
                  : StatusTone.neutral,
            ),
            KPIStatCard(
              title: 'Retrying',
              value: '${metrics.totalRetrying}',
              subtitle: 'Backoff scheduled',
              icon: Icons.replay_outlined,
              tone: metrics.totalRetrying > 0
                  ? StatusTone.warning
                  : StatusTone.neutral,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: const ['ALL', 'FAILED', 'RETRY', 'QUEUED', 'SENT']
              .map(
                (status) => ChoiceChip(
                  label: Text(status),
                  selected: opsState.deliveryStatusFilter == status,
                  onSelected: (_) => opsCtrl.loadDeliveries(status: status),
                ),
              )
              .toList(growable: false),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (opsState.deliveriesError != null) ...[
          NoticeBanner(
            tone: StatusTone.error,
            message: opsState.deliveriesError!.message,
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (opsState.isLoadingDeliveries && deliveries.isEmpty)
          const LoadingSkeleton(cardCount: 3, height: 84)
        else if (deliveries.isEmpty)
          const EmptyState(
            icon: Icons.mail_outline,
            title: 'No Delivery Jobs',
            message: 'No ticket email delivery jobs match the selected filter.',
          )
        else
          ...deliveries.map((d) {
            final isRetryingThis = opsState.retryingDeliveryId == d.id;
            return Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${d.orderNumber ?? 'Order'} • ${d.recipientMasked}',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          StatusBadge(
                            label: d.status,
                            tone: switch (d.status) {
                              'SENT' => StatusTone.success,
                              'FAILED' => StatusTone.error,
                              'RETRY' => StatusTone.warning,
                              _ => StatusTone.accent,
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        'Event: ${d.eventType} • Attempts: ${d.attemptCount}/${d.maxAttempts} • Provider: ${d.provider}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (d.errorCategory != null) ...[
                        const SizedBox(height: AppSpacing.xxs),
                        Text(
                          'Error Category: ${d.errorCategory}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                      if (d.canRetry) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Align(
                          alignment: Alignment.centerRight,
                          child: OutlinedButton.icon(
                            key: Key('admin_retry_delivery_${d.id}'),
                            onPressed: isRetryingThis
                                ? null
                                : () async {
                                    final ok = await ConfirmationDialog.show(
                                      context,
                                      title: 'Re-queue Ticket Email Delivery?',
                                      message:
                                          'Re-queue delivery for ${d.orderNumber ?? d.id} (${d.recipientMasked})? Already sent emails cannot be duplicated.',
                                      confirmLabel: 'Re-queue Delivery',
                                    );
                                    if (ok) {
                                      await opsCtrl.retryDelivery(d.id);
                                    }
                                  },
                            icon: const Icon(Icons.replay, size: 16),
                            label: Text(
                              isRetryingThis ? 'Re-queuing...' : 'Retry Delivery',
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }
}
