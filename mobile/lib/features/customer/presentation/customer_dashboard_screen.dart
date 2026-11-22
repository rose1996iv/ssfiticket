// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../app/router/route_paths.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/errors/app_failure.dart';
import '../../auth/domain/auth_identity.dart';
import '../../auth/domain/auth_state.dart';
import '../../auth/presentation/auth_controller.dart';
import 'customer_controller.dart';

class CustomerDashboardScreen extends ConsumerStatefulWidget {
  const CustomerDashboardScreen({super.key});

  @override
  ConsumerState<CustomerDashboardScreen> createState() =>
      _CustomerDashboardScreenState();
}

class _CustomerDashboardScreenState
    extends ConsumerState<CustomerDashboardScreen> {
  final _ticketVerifyCtrl = TextEditingController();

  static const _destinations = [
    NavDestinationItem(
      label: 'My Tickets',
      shortLabel: 'Tickets',
      icon: Icons.confirmation_number_outlined,
      selectedIcon: Icons.confirmation_number,
    ),
    NavDestinationItem(
      label: 'Order History',
      shortLabel: 'Orders',
      icon: Icons.shopping_bag_outlined,
      selectedIcon: Icons.shopping_bag,
    ),
    NavDestinationItem(
      label: 'Verify Ticket',
      shortLabel: 'Verify',
      icon: Icons.verified_outlined,
      selectedIcon: Icons.verified,
    ),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final config = ref.read(appConfigProvider);
      if (config.isSupabaseConfigured) {
        ref.read(customerControllerProvider.notifier).loadDashboard();
      }
    });
  }

  @override
  void dispose() {
    _ticketVerifyCtrl.dispose();
    super.dispose();
  }

  int _tabToIndex(CustomerWorkspaceTab tab) => switch (tab) {
        CustomerWorkspaceTab.overviewAndTickets => 0,
        CustomerWorkspaceTab.myOrders => 1,
        CustomerWorkspaceTab.verifyTicket => 2,
      };

  CustomerWorkspaceTab _indexToTab(int index) => switch (index) {
        1 => CustomerWorkspaceTab.myOrders,
        2 => CustomerWorkspaceTab.verifyTicket,
        _ => CustomerWorkspaceTab.overviewAndTickets,
      };

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final identity =
        authState is AuthAuthenticated ? authState.identity : null;
    final allowedWorkspaces = identity?.allowedWorkspaces ?? const [];
    final custState = ref.watch(customerControllerProvider);
    final custCtrl = ref.read(customerControllerProvider.notifier);
    final dash = custState.dashboard;
    final customer = dash?.customer;

    final offlineMsg = custState.dashboardError is NetworkFailure
        ? custState.dashboardError!.message
        : null;

    return AppScaffold(
      title: 'SSFI • Customer',
      destinations: _destinations,
      selectedIndex: _tabToIndex(custState.activeTab),
      onDestinationSelected: (idx) => custCtrl.setTab(_indexToTab(idx)),
      offlineMessage: offlineMsg,
      onRetryOffline: custCtrl.loadDashboard,
      onRefresh: () async {
        await Future.wait([
          ref.read(authControllerProvider.notifier).refreshRoles(),
          custCtrl.loadDashboard(),
        ]);
      },
      actions: [
        IconButton(
          tooltip: 'Refresh session and roles',
          icon: const Icon(Icons.refresh),
          onPressed: () {
            ref.read(authControllerProvider.notifier).refreshRoles();
            custCtrl.loadDashboard();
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
              message: 'End your Customer session on this device?',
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
            workspaceTitle: 'Customer Supporter Workspace',
            subtitle:
                'View your official digital tickets, track order & payment status, and verify lucky draw entries.',
            roleLabel: 'SUPPORTER',
            identityEmail: identity?.email,
            statusBadge: dash != null
                ? StatusBadge(
                    label: 'Campaign: ${dash.campaignStatus}',
                    tone: dash.campaignStatus == 'ACTIVE'
                        ? StatusTone.success
                        : StatusTone.neutral,
                  )
                : null,
            metaLine: customer != null ? 'Supporter: ${customer.fullName}' : null,
            currentWorkspace: AppWorkspace.customer,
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
          _buildQuickSectionChips(custState, custCtrl),
          const SizedBox(height: AppSpacing.md),
          if (custState.isLoadingDashboard && custState.dashboard == null)
            const LoadingSkeleton(cardCount: 3, height: 88)
          else
            switch (custState.activeTab) {
              CustomerWorkspaceTab.overviewAndTickets =>
                _buildOverviewAndTicketsTab(context, custState, custCtrl),
              CustomerWorkspaceTab.myOrders =>
                _buildMyOrdersTab(context, custState, custCtrl),
              CustomerWorkspaceTab.verifyTicket =>
                _buildVerifyTicketTab(context, custState, custCtrl),
            },
        ],
      ),
    );
  }

  Widget _buildQuickSectionChips(
    CustomerState custState,
    CustomerController custCtrl,
  ) {
    return Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      children: [
        ChoiceChip(
          label: const Text('My Tickets & Overview'),
          selected:
              custState.activeTab == CustomerWorkspaceTab.overviewAndTickets,
          onSelected: (_) =>
              custCtrl.setTab(CustomerWorkspaceTab.overviewAndTickets),
        ),
        ChoiceChip(
          label: const Text('My Orders & Payment Status'),
          selected: custState.activeTab == CustomerWorkspaceTab.myOrders,
          onSelected: (_) => custCtrl.setTab(CustomerWorkspaceTab.myOrders),
        ),
        ChoiceChip(
          label: const Text('Verify Ticket Number'),
          selected: custState.activeTab == CustomerWorkspaceTab.verifyTicket,
          onSelected: (_) => custCtrl.setTab(CustomerWorkspaceTab.verifyTicket),
        ),
      ],
    );
  }

  Future<void> _showTicketQrDialog(
    BuildContext context, {
    required String ticketNumber,
    required String orderNumber,
    required String status,
  }) async {
    final config = ref.read(appConfigProvider);
    final baseOrigin = config.apiBaseUrl
        .replaceAll(RegExp(r'/api/mobile/v1/?$'), '')
        .replaceAll(RegExp(r'/$'), '');
    final verifyUrl = '$baseOrigin/verify/${Uri.encodeComponent(ticketNumber)}';

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          key: const Key('customer_ticket_qr_dialog'),
          title: Text('Ticket $ticketNumber'),
          content: SizedBox(
            width: 260,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 216,
                    height: 216,
                    child: Container(
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(AppRadii.md),
                      ),
                      child: QrImageView(
                        key: const Key('customer_ticket_qr_image'),
                        data: verifyUrl,
                        version: QrVersions.auto,
                        size: 196,
                        backgroundColor: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Order: $orderNumber • Status: $status',
                    style: Theme.of(dialogContext).textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    'Scan to verify this official SSFI Lucky Draw ticket online.',
                    style: Theme.of(dialogContext).textTheme.labelSmall,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: ticketNumber));
                if (!dialogContext.mounted) return;
                ScaffoldMessenger.of(dialogContext).showSnackBar(
                  SnackBar(content: Text('Ticket $ticketNumber copied.')),
                );
              },
              icon: const Icon(Icons.copy, size: 16),
              label: const Text('Copy Ticket #'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  Widget _buildOverviewAndTicketsTab(
    BuildContext context,
    CustomerState custState,
    CustomerController custCtrl,
  ) {
    final dash = custState.dashboard;
    final tickets = dash?.tickets ?? const [];
    final orders = dash?.orders ?? const [];
    final winners = dash?.certifiedWinners ?? const [];
    final pendingPayments = orders
        .where((o) =>
            o.paymentStatus == 'PENDING' || o.paymentStatus == 'SUBMITTED')
        .length;
    final approvedPayments =
        orders.where((o) => o.paymentStatus == 'VERIFIED').length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (custState.dashboardError != null &&
            custState.dashboardError is! NetworkFailure) ...[
          ErrorState(
            title: 'Unable to Load Supporter Data',
            message: custState.dashboardError!.message,
            retryLabel: 'Retry Loading Supporter Data',
            onRetry: custCtrl.loadDashboard,
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        ResponsiveDashboardLayout(
          compactColumns: 2,
          mediumColumns: 4,
          expandedColumns: 4,
          children: [
            KPIStatCard(
              title: 'My Lucky Draw Tickets',
              value: '${tickets.length}',
              subtitle: dash?.campaignName ?? 'Digital tickets',
              icon: Icons.confirmation_number_outlined,
              tone: StatusTone.accent,
              onTap: () => custCtrl.setTab(CustomerWorkspaceTab.verifyTicket),
            ),
            KPIStatCard(
              title: 'Approved Payments',
              value: '$approvedPayments',
              subtitle: '${orders.length} total order(s)',
              icon: Icons.verified_outlined,
              tone: StatusTone.success,
              onTap: () => custCtrl.setTab(CustomerWorkspaceTab.myOrders),
            ),
            KPIStatCard(
              title: 'Pending Verification',
              value: '$pendingPayments',
              subtitle: 'Awaiting admin review',
              icon: Icons.hourglass_top_outlined,
              tone:
                  pendingPayments > 0 ? StatusTone.warning : StatusTone.neutral,
              onTap: () => custCtrl.setTab(CustomerWorkspaceTab.myOrders),
            ),
            KPIStatCard(
              title: 'Certified Winners',
              value: '${winners.length}',
              subtitle: winners.isNotEmpty
                  ? 'Ticket-number-only results'
                  : 'Draw results pending',
              icon: Icons.emoji_events_outlined,
              tone: StatusTone.neutral,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        if (dash != null) ...[
          SectionHeader(
            title: 'Issued Ticket History (${tickets.length})',
            subtitle: 'Tap any issued ticket to verify its official draw status',
          ),
          const SizedBox(height: AppSpacing.sm),
          if (tickets.isEmpty)
            const EmptyState(
              icon: Icons.confirmation_number_outlined,
              title: 'No Issued Tickets Yet',
              message:
                  'No issued tickets yet. Tickets appear here automatically once your order payment is verified.',
            )
          else
            ResponsiveDataList(
              items: tickets.map((t) {
                return Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor:
                          AppSemanticColors.of(context).accentContainer,
                      child: Icon(
                        Icons.confirmation_number_outlined,
                        color: AppSemanticColors.of(context).onAccentContainer,
                      ),
                    ),
                    title: Text(
                      t.ticketNumber,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text('Order: ${t.orderNumber}'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        StatusBadge(
                          label: t.status,
                          tone: t.status == 'ISSUED'
                              ? StatusTone.success
                              : StatusTone.neutral,
                        ),
                        IconButton(
                          key: Key('customer_ticket_qr_btn_${t.ticketNumber}'),
                          tooltip: 'Show Ticket QR',
                          icon: const Icon(Icons.qr_code_2),
                          onPressed: () => _showTicketQrDialog(
                            context,
                            ticketNumber: t.ticketNumber,
                            orderNumber: t.orderNumber,
                            status: t.status,
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            _ticketVerifyCtrl.text = t.ticketNumber;
                            custCtrl.setTab(CustomerWorkspaceTab.verifyTicket);
                            custCtrl.verifyTicket(t.ticketNumber);
                          },
                          child: const Text('Verify'),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(growable: false),
            ),
          const SizedBox(height: AppSpacing.md),
        ],
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.emoji_events_outlined,
                      color: AppSemanticColors.of(context).accent,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        'Draw Information & Certified Results',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  winners.isNotEmpty
                      ? 'Winning tickets: ${winners.map((w) => '#${w.prizeNumber} ${w.ticketNumber}').join(' • ')}'
                      : 'Public draw results follow SSFI ticket-number-only privacy protection. Certified winners will appear here after draw execution.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Card(
          child: ListTile(
            leading: const Icon(Icons.help_outline),
            title: const Text(
              'Help & Support',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text(
              'For ticket or payment queries, contact your authorized SSFI fundraising coordinator with your order number.',
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMyOrdersTab(
    BuildContext context,
    CustomerState custState,
    CustomerController custCtrl,
  ) {
    final orders = custState.dashboard?.orders ?? const [];
    final semantic = AppSemanticColors.of(context);

    if (orders.isEmpty) {
      return const EmptyState(
        icon: Icons.shopping_bag_outlined,
        title: 'No Orders Yet',
        message: 'No orders found for your customer account yet.',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'Order & Payment History (${orders.length})',
          subtitle: 'Only orders linked to your verified customer profile',
        ),
        const SizedBox(height: AppSpacing.sm),
        ...orders.map(
          (o) => Padding(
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
                            '${o.orderNumber} • ₹${o.totalAmountInr.toStringAsFixed(0)} (${o.quantity} ticket(s))',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        StatusBadge(
                          label: o.status,
                          tone: o.status == 'TICKETS_ISSUED'
                              ? StatusTone.success
                              : StatusTone.warning,
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      'Payment Status: ${o.paymentStatus}'
                      '${o.utrReference != null ? ' • Ref: ${o.utrReference}' : ''}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (o.rejectionReason != null) ...[
                      const SizedBox(height: AppSpacing.xs),
                      NoticeBanner(
                        tone: StatusTone.error,
                        message: 'Payment Note: ${o.rejectionReason}',
                      ),
                    ],
                    if (o.status == 'PENDING_PAYMENT') ...[
                      const SizedBox(height: AppSpacing.sm),
                      if (o.paymentSnapshot?.isQrAvailable == true &&
                          o.paymentSnapshot?.qrPreviewUrl != null)
                        Container(
                          key: Key('customer_seller_qr_card_${o.id}'),
                          padding: const EdgeInsets.all(AppSpacing.sm),
                          decoration: BoxDecoration(
                            color: semantic.surfaceSubtle,
                            borderRadius: BorderRadius.circular(AppRadii.md),
                            border: Border.all(color: semantic.borderSubtle),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'Assigned Seller UPI Payment (${o.paymentSnapshot!.accountName ?? o.paymentSnapshot!.sellerDisplayName ?? o.sellerDisplayName ?? 'Seller'})',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Center(
                                child: InkWell(
                                  key: Key('customer_enlarge_seller_qr_${o.id}'),
                                  onTap: () => showDialog<void>(
                                    context: context,
                                    builder: (dlgCtx) => AlertDialog(
                                      key: const Key(
                                        'customer_seller_qr_enlarged_dialog',
                                      ),
                                      title: Text('Pay ${o.orderNumber}'),
                                      content: SizedBox(
                                        width: 260,
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Image.network(
                                              o.paymentSnapshot!.qrPreviewUrl!,
                                              height: 240,
                                              width: 240,
                                              fit: BoxFit.contain,
                                              errorBuilder: (_, _, _) =>
                                                  const Icon(
                                                Icons.qr_code_2_outlined,
                                                size: 72,
                                              ),
                                            ),
                                            const SizedBox(height: AppSpacing.xs),
                                            Text(
                                              'UPI ID: ${o.paymentSnapshot!.upiId ?? ''}',
                                              textAlign: TextAlign.center,
                                            ),
                                          ],
                                        ),
                                      ),
                                      actions: [
                                        FilledButton(
                                          onPressed: () =>
                                              Navigator.of(dlgCtx).pop(),
                                          child: const Text('Close'),
                                        ),
                                      ],
                                    ),
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.all(AppSpacing.xs),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(
                                        AppRadii.sm,
                                      ),
                                    ),
                                    child: Image.network(
                                      o.paymentSnapshot!.qrPreviewUrl!,
                                      height: 150,
                                      width: 150,
                                      fit: BoxFit.contain,
                                      errorBuilder: (_, _, _) => const SizedBox(
                                        height: 100,
                                        width: 100,
                                        child: Center(
                                          child: Icon(
                                            Icons.qr_code_2_outlined,
                                            size: 40,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                'UPI ID: ${o.paymentSnapshot!.upiId ?? '—'}',
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              if (o.paymentSnapshot!.paymentInstructions !=
                                      null &&
                                  o.paymentSnapshot!.paymentInstructions!
                                      .trim()
                                      .isNotEmpty) ...[
                                const SizedBox(height: AppSpacing.xxs),
                                Text(
                                  o.paymentSnapshot!.paymentInstructions!.trim(),
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                              ],
                              const SizedBox(height: AppSpacing.xs),
                              Wrap(
                                alignment: WrapAlignment.center,
                                spacing: AppSpacing.xs,
                                children: [
                                  OutlinedButton.icon(
                                    key: Key('customer_copy_seller_upi_${o.id}'),
                                    onPressed: () async {
                                      await Clipboard.setData(
                                        ClipboardData(
                                          text: o.paymentSnapshot!.upiId ?? '',
                                        ),
                                      );
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Seller UPI ID copied to clipboard.',
                                          ),
                                        ),
                                      );
                                    },
                                    icon: const Icon(Icons.copy, size: 16),
                                    label: const Text('Copy UPI ID'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        )
                      else
                        NoticeBanner(
                          key: Key('customer_seller_qr_unavailable_${o.id}'),
                          tone: StatusTone.warning,
                          message:
                              'Assigned seller payment QR is currently unavailable or disabled. Please contact your seller for payment instructions.',
                        ),
                    ],
                    if (o.tickets.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'Issued Tickets: ${o.tickets.map((t) => t.ticketNumber).join(', ')}',
                        style: TextStyle(
                          color: semantic.success,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Row(
                        children: [
                          Text(
                            'Email Delivery: ',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          StatusBadge(
                            label: o.deliveryStatus ?? 'QUEUED',
                            tone: switch (o.deliveryStatus) {
                              'SENT' || 'SIMULATED' => StatusTone.success,
                              'FAILED' => StatusTone.error,
                              'RETRY' => StatusTone.warning,
                              _ => StatusTone.accent,
                            },
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildVerifyTicketTab(
    BuildContext context,
    CustomerState custState,
    CustomerController custCtrl,
  ) {
    final res = custState.verificationResult;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(
          title: 'Official SSFI Ticket Verification',
          subtitle: 'Verify any SSFI-XXXXXX ticket number against live records',
        ),
        const SizedBox(height: AppSpacing.sm),
        SearchAndFilterBar(
          controller: _ticketVerifyCtrl,
          fieldKey: const Key('customer_ticket_verify_field'),
          buttonKey: const Key('customer_ticket_verify_button'),
          labelText: 'Ticket Number (e.g. SSFI-000101)',
          actionLabel: 'Verify',
          isLoading: custState.isVerifyingTicket,
          errorText: custState.verificationError?.message,
          onSubmit: custCtrl.verifyTicket,
        ),
        if (res != null) ...[
          const SizedBox(height: AppSpacing.md),
          Builder(
            builder: (context) {
              final semantic = AppSemanticColors.of(context);
              final (Color bg, Color fg) = res.isValid
                  ? (semantic.successContainer, semantic.onSuccessContainer)
                  : (res.isVoid
                      ? (semantic.errorContainer, semantic.onErrorContainer)
                      : (
                          semantic.warningContainer,
                          semantic.onWarningContainer,
                        ));
              return Container(
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(AppRadii.lg),
                ),
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      res.isValid
                          ? 'Official Registered Ticket (${res.ticketNumber})'
                          : (res.isVoid
                              ? 'Ticket Entry Voided (${res.ticketNumber})'
                              : 'Ticket Record Pending or Not Found (${res.queriedTicketNumber})'),
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: fg,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      res.isValid
                          ? 'Status: Valid & Eligible for Draw • Campaign: ${res.campaignName ?? 'SSFI Fundraising Lucky Draw'}'
                          : (res.isVoid
                              ? 'Status: VOID${res.voidReason != null ? ' • Reason: ${res.voidReason}' : ''}'
                              : 'No active issued ticket matches this number.'),
                      style: Theme.of(context)
                          .textTheme
                          .bodyMedium
                          ?.copyWith(color: fg),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}
