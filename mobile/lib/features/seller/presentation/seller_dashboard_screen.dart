// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/route_paths.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/errors/app_failure.dart';
import '../../auth/domain/auth_identity.dart';
import '../../auth/domain/auth_state.dart';
import '../../auth/presentation/auth_controller.dart';
import '../domain/seller_models.dart';
import 'seller_operations_controller.dart';
import 'seller_payment_panel.dart';
import 'seller_payment_settings_view.dart';

class SellerDashboardScreen extends ConsumerStatefulWidget {
  const SellerDashboardScreen({super.key});

  @override
  ConsumerState<SellerDashboardScreen> createState() =>
      _SellerDashboardScreenState();
}

class _SellerDashboardScreenState extends ConsumerState<SellerDashboardScreen> {
  final _nameCtrl = TextEditingController();
  final _whatsappCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _customerLookupCtrl = TextEditingController();
  final _orderSearchCtrl = TextEditingController();
  final _payerNameCtrl = TextEditingController();
  final _paymentNoteCtrl = TextEditingController();
  int _quantity = 1;

  static const _destinations = [
    NavDestinationItem(
      label: 'Sales Overview',
      shortLabel: 'Overview',
      icon: Icons.dashboard_outlined,
      selectedIcon: Icons.dashboard,
    ),
    NavDestinationItem(
      label: 'New Sale',
      shortLabel: 'Sell',
      icon: Icons.add_shopping_cart_outlined,
      selectedIcon: Icons.add_shopping_cart,
    ),
    NavDestinationItem(
      label: 'My Orders',
      shortLabel: 'Orders',
      icon: Icons.receipt_long_outlined,
      selectedIcon: Icons.receipt_long,
    ),
    NavDestinationItem(
      label: 'Payment Settings',
      shortLabel: 'UPI QR',
      icon: Icons.qr_code_2_outlined,
      selectedIcon: Icons.qr_code_2,
    ),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final config = ref.read(appConfigProvider);
      if (config.isSupabaseConfigured) {
        ref.read(sellerOperationsControllerProvider.notifier).loadDashboard();
      }
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _whatsappCtrl.dispose();
    _emailCtrl.dispose();
    _customerLookupCtrl.dispose();
    _orderSearchCtrl.dispose();
    _payerNameCtrl.dispose();
    _paymentNoteCtrl.dispose();
    super.dispose();
  }

  void _applyCustomerLookup(SellerCustomerItem customer) {
    setState(() {
      _nameCtrl.text = customer.fullName;
      _whatsappCtrl.text = customer.whatsappNumber.isNotEmpty
          ? customer.whatsappNumber
          : customer.phone;
      _emailCtrl.text = customer.email ?? '';
    });
  }

  int _tabToIndex(SellerWorkspaceTab tab) => switch (tab) {
        SellerWorkspaceTab.overview => 0,
        SellerWorkspaceTab.newOrder => 1,
        SellerWorkspaceTab.myOrders => 2,
        SellerWorkspaceTab.paymentSettings => 3,
      };

  void _selectTabIndex(
    int index,
    SellerOperationsState opsState,
    SellerOperationsController opsCtrl,
  ) {
    final tab = switch (index) {
      1 => SellerWorkspaceTab.newOrder,
      2 => SellerWorkspaceTab.myOrders,
      3 => SellerWorkspaceTab.paymentSettings,
      _ => SellerWorkspaceTab.overview,
    };
    opsCtrl.setTab(tab);
    if (tab == SellerWorkspaceTab.myOrders && opsState.orders.isEmpty) {
      opsCtrl.loadOrders();
    } else if (tab == SellerWorkspaceTab.paymentSettings &&
        opsState.paymentSettings == null) {
      opsCtrl.loadPaymentSettings();
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final identity =
        authState is AuthAuthenticated ? authState.identity : null;
    final allowedWorkspaces = identity?.allowedWorkspaces ?? const [];
    final opsState = ref.watch(sellerOperationsControllerProvider);
    final opsCtrl = ref.read(sellerOperationsControllerProvider.notifier);
    final seller = opsState.dashboard?.seller;
    final campaign = opsState.dashboard?.campaign;

    final offlineMsg = opsState.dashboardError is NetworkFailure
        ? opsState.dashboardError!.message
        : (opsState.ordersError is NetworkFailure
            ? opsState.ordersError!.message
            : null);

    return AppScaffold(
      title: 'SSFI • Seller',
      destinations: _destinations,
      selectedIndex: _tabToIndex(opsState.activeTab),
      onDestinationSelected: (idx) => _selectTabIndex(idx, opsState, opsCtrl),
      offlineMessage: offlineMsg,
      onRetryOffline: () {
        opsCtrl.loadDashboard();
        if (opsState.activeTab == SellerWorkspaceTab.myOrders) {
          opsCtrl.loadOrders();
        }
      },
      onRefresh: () async {
        await Future.wait([
          ref.read(authControllerProvider.notifier).refreshRoles(),
          opsCtrl.loadDashboard(),
          if (opsState.activeTab == SellerWorkspaceTab.myOrders)
            opsCtrl.loadOrders(),
        ]);
      },
      actions: [
        IconButton(
          tooltip: 'Refresh session and roles',
          icon: const Icon(Icons.refresh),
          onPressed: () {
            ref.read(authControllerProvider.notifier).refreshRoles();
            opsCtrl.loadDashboard();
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
              message: 'End your Seller session on this device?',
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
            workspaceTitle: 'Seller Workspace',
            subtitle:
                'Direct ticket sales, customer orders, personal UPI payment proof submission, and issued ticket tracking.',
            roleLabel: seller != null ? seller.sellerCode : 'SELLER',
            identityEmail: identity?.email,
            statusBadge: seller != null
                ? StatusBadge(
                    label: seller.isQrActive ? 'UPI QR ACTIVE' : 'QR INACTIVE',
                    tone: seller.isQrActive
                        ? StatusTone.success
                        : StatusTone.warning,
                  )
                : null,
            metaLine: campaign != null
                ? '${seller?.displayName ?? 'Seller'} • '
                    '₹${campaign.ticketPriceInr.toStringAsFixed(0)}/ticket • '
                    '${campaign.remainingTicketCount}/${campaign.totalTicketLimit} remaining'
                : null,
            currentWorkspace: AppWorkspace.seller,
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
          if (opsState.lastSuccessNotice != null) ...[
            NoticeBanner(
              message: opsState.lastSuccessNotice!,
              tone: StatusTone.success,
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (opsState.selectedOrder != null) ...[
            SellerPaymentPanel(
              order: opsState.selectedOrder!,
              seller: seller,
              opsState: opsState,
              opsCtrl: opsCtrl,
              payerNameCtrl: _payerNameCtrl,
              paymentNoteCtrl: _paymentNoteCtrl,
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          switch (opsState.activeTab) {
            SellerWorkspaceTab.overview =>
              _buildOverviewTab(context, opsState, opsCtrl),
            SellerWorkspaceTab.newOrder =>
              _buildNewOrderTab(context, opsState, opsCtrl),
            SellerWorkspaceTab.myOrders =>
              _buildMyOrdersTab(context, opsState, opsCtrl),
            SellerWorkspaceTab.paymentSettings => SellerPaymentSettingsView(
                opsState: opsState,
                opsCtrl: opsCtrl,
              ),
          },
        ],
      ),
    );
  }

  Widget _buildQuickSectionChips(
    SellerOperationsState opsState,
    SellerOperationsController opsCtrl,
  ) {
    return Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      children: [
        ChoiceChip(
          label: const Text('Operational Overview'),
          selected: opsState.activeTab == SellerWorkspaceTab.overview,
          onSelected: (_) => opsCtrl.setTab(SellerWorkspaceTab.overview),
        ),
        ChoiceChip(
          label: const Text('New Manual Sale'),
          selected: opsState.activeTab == SellerWorkspaceTab.newOrder,
          onSelected: (_) => opsCtrl.setTab(SellerWorkspaceTab.newOrder),
        ),
        ChoiceChip(
          label: const Text('My Orders & Payments'),
          selected: opsState.activeTab == SellerWorkspaceTab.myOrders,
          onSelected: (_) {
            opsCtrl.setTab(SellerWorkspaceTab.myOrders);
            if (opsState.orders.isEmpty) {
              opsCtrl.loadOrders();
            }
          },
        ),
        ChoiceChip(
          key: const Key('seller_tab_payment_settings_chip'),
          label: const Text('Payment Settings & QR'),
          selected: opsState.activeTab == SellerWorkspaceTab.paymentSettings,
          onSelected: (_) {
            opsCtrl.setTab(SellerWorkspaceTab.paymentSettings);
            if (opsState.paymentSettings == null) {
              opsCtrl.loadPaymentSettings();
            }
          },
        ),
      ],
    );
  }

  Widget _buildOverviewTab(
    BuildContext context,
    SellerOperationsState opsState,
    SellerOperationsController opsCtrl,
  ) {
    final metrics = opsState.dashboard?.metrics;
    final campaign = opsState.dashboard?.campaign;
    final seller = opsState.dashboard?.seller;
    final recentOrders = opsState.dashboard?.recentOrders ?? const [];

    if (opsState.isLoadingDashboard && opsState.dashboard == null) {
      return const LoadingSkeleton(cardCount: 4, height: 88);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (opsState.dashboardError != null &&
            opsState.dashboardError is! NetworkFailure) ...[
          ErrorState(
            title: 'Seller Dashboard Error',
            message: opsState.dashboardError!.message,
            retryLabel: 'Retry Dashboard Sync',
            onRetry: opsCtrl.loadDashboard,
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (metrics != null) ...[
          const SectionHeader(
            title: 'Personal Sales Summary',
            subtitle: 'Strictly scoped to your verified seller account',
          ),
          const SizedBox(height: AppSpacing.sm),
          ResponsiveDashboardLayout(
            compactColumns: 2,
            mediumColumns: 2,
            expandedColumns: 4,
            children: [
              KPIStatCard(
                title: 'Tickets Issued',
                value: '${metrics.ticketsIssuedCount}',
                subtitle: '${metrics.issuedOrdersCount} completed orders',
                icon: Icons.confirmation_number_outlined,
                tone: StatusTone.accent,
              ),
              KPIStatCard(
                title: 'Verified Collection',
                value: '₹${metrics.verifiedCollectionInr.toStringAsFixed(0)}',
                subtitle: '${metrics.totalOrdersCount} total orders',
                icon: Icons.currency_rupee,
                tone: StatusTone.success,
              ),
              KPIStatCard(
                title: 'Pending Verification',
                value: '${metrics.pendingPaymentsCount}',
                subtitle: 'Submitted for admin review',
                icon: Icons.hourglass_top_outlined,
                tone: metrics.pendingPaymentsCount > 0
                    ? StatusTone.warning
                    : StatusTone.neutral,
              ),
              KPIStatCard(
                title: 'Awaiting Payment',
                value: '${metrics.awaitingPaymentOrdersCount}',
                subtitle: 'Needs screenshot & UTR',
                icon: Icons.payment_outlined,
                tone: metrics.awaitingPaymentOrdersCount > 0
                    ? StatusTone.warning
                    : StatusTone.neutral,
                onTap: () {
                  opsCtrl.setTab(SellerWorkspaceTab.myOrders);
                  opsCtrl.loadOrders(status: 'PENDING_PAYMENT');
                },
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (campaign != null) ...[
          AnalyticsCard(
            title: 'Campaign Ticket Inventory',
            subtitle: campaign.name,
            primaryMetric:
                '${campaign.remainingTicketCount} / ${campaign.totalTicketLimit} Remaining',
            progress: campaign.totalTicketLimit > 0
                ? campaign.soldTicketCount / campaign.totalTicketLimit
                : 0,
            progressLabel:
                '${campaign.soldTicketCount} tickets issued • ₹${campaign.ticketPriceInr.toStringAsFixed(0)} per ticket',
            trailingBadge: StatusBadge(
              label: campaign.isSellingOpen ? 'SELLING OPEN' : campaign.status,
              tone: campaign.isSellingOpen
                  ? StatusTone.success
                  : StatusTone.warning,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        const SectionHeader(title: 'Quick Sales Actions'),
        const SizedBox(height: AppSpacing.sm),
        ResponsiveDataList(
          items: [
            _moduleCard(
              context,
              icon: Icons.point_of_sale_outlined,
              title: 'My Sales & Orders',
              subtitle: 'Seller-scoped orders & manual sale creation',
              onTap: () => opsCtrl.setTab(SellerWorkspaceTab.newOrder),
            ),
            _moduleCard(
              context,
              icon: Icons.qr_code_2_outlined,
              title: 'Payment QR Status',
              subtitle: seller != null
                  ? (seller.isQrActive
                      ? 'Active personal UPI QR (${seller.upiId ?? ''})'
                      : 'Personal payment QR inactive or unconfigured')
                  : 'Verified seller UPI QR status',
              onTap: () {
                opsCtrl.setTab(SellerWorkspaceTab.paymentSettings);
                if (opsState.paymentSettings == null) {
                  opsCtrl.loadPaymentSettings();
                }
              },
            ),
            _moduleCard(
              context,
              icon: Icons.confirmation_number_outlined,
              title: 'Issued Tickets',
              subtitle: 'Own customer orders, UTR status & issued tickets',
              onTap: () {
                opsCtrl.setTab(SellerWorkspaceTab.myOrders);
                opsCtrl.loadOrders();
              },
            ),
            _moduleCard(
              context,
              icon: Icons.forum_outlined,
              title: 'Admin Messages',
              subtitle: metrics != null
                  ? '${metrics.unreadMessagesCount} unread notice(s)'
                  : 'Seller support notices',
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        RecentActivityCard(
          title: 'Recent Sales',
          emptyMessage: 'No recent orders recorded yet.',
          trailingAction: TextButton(
            onPressed: () {
              opsCtrl.setTab(SellerWorkspaceTab.myOrders);
              opsCtrl.loadOrders();
            },
            child: const Text('All Orders'),
          ),
          items: recentOrders.take(5).map((order) {
            return InkWell(
              onTap: () {
                _payerNameCtrl.text = order.payment.payerName ?? '';
                _paymentNoteCtrl.clear();
                opsCtrl.selectOrder(order);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${order.orderNumber} • ${order.customerFullName}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            '${order.quantity} ticket(s) • ₹${order.totalAmountInr.toStringAsFixed(0)}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    StatusBadge(
                      label: order.status,
                      tone: order.isTicketsIssued
                          ? StatusTone.success
                          : StatusTone.warning,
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

  Widget _buildNewOrderTab(
    BuildContext context,
    SellerOperationsState opsState,
    SellerOperationsController opsCtrl,
  ) {
    final campaign = opsState.dashboard?.campaign;
    final unitPriceInr = campaign?.ticketPriceInr ?? 100.0;
    final maxAllowed = campaign != null
        ? campaign.remainingTicketCount.clamp(1, 1000)
        : 1000;
    final totalInr = _quantity * unitPriceInr;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(
          title: 'Existing Customer Lookup (Own Sales Only)',
          subtitle: 'Reuse details from your own prior customers',
        ),
        const SizedBox(height: AppSpacing.xs),
        SearchAndFilterBar(
          controller: _customerLookupCtrl,
          fieldKey: const Key('seller_customer_lookup_field'),
          buttonKey: const Key('seller_customer_lookup_button'),
          labelText: 'Search by customer name, phone, or email',
          actionLabel: 'Lookup',
          isLoading: opsState.isSearchingCustomers,
          errorText: opsState.customerLookupError?.message,
          onSubmit: opsCtrl.searchCustomers,
        ),
        if (opsState.customerLookupResults.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Column(
                children: opsState.customerLookupResults
                    .map(
                      (c) => ListTile(
                        dense: true,
                        title: Text(
                          c.fullName,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          '${c.whatsappNumber} • ${c.email ?? 'No email'} (${c.totalOrdersWithSeller} order(s))',
                        ),
                        trailing: TextButton(
                          onPressed: () => _applyCustomerLookup(c),
                          child: const Text('Use Details'),
                        ),
                      ),
                    )
                    .toList(growable: false),
              ),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Record New Manual Sale',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: AppSpacing.sm),
                if (opsState.orderSubmissionError != null) ...[
                  NoticeBanner(
                    tone: StatusTone.error,
                    message: opsState.orderSubmissionError!.message,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                TextField(
                  key: const Key('seller_order_name_field'),
                  controller: _nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Customer Full Name *',
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  key: const Key('seller_order_whatsapp_field'),
                  controller: _whatsappCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'WhatsApp Number *',
                    hintText: '+91 98765 43210',
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  key: const Key('seller_order_email_field'),
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Customer Email Address *',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Ticket Quantity',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Row(
                      children: [
                        IconButton(
                          key: const Key('seller_order_qty_decrement'),
                          onPressed: _quantity > 1
                              ? () => setState(() => _quantity -= 1)
                              : null,
                          icon: const Icon(Icons.remove_circle_outline),
                        ),
                        Text(
                          '$_quantity',
                          key: const Key('seller_order_qty_text'),
                          style: AppTypography.kpiValue(context),
                        ),
                        IconButton(
                          key: const Key('seller_order_qty_increment'),
                          onPressed: _quantity < maxAllowed
                              ? () => setState(() => _quantity += 1)
                              : null,
                          icon: const Icon(Icons.add_circle_outline),
                        ),
                      ],
                    ),
                  ],
                ),
                Wrap(
                  spacing: AppSpacing.xs,
                  children: [1, 5, 10, 20].map((preset) {
                    return ActionChip(
                      label: Text('$preset'),
                      onPressed: preset <= maxAllowed
                          ? () => setState(() => _quantity = preset)
                          : null,
                    );
                  }).toList(growable: false),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Total Amount Due: ₹${totalInr.toStringAsFixed(2)}',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: AppSpacing.md),
                AppPrimaryButton(
                  key: const Key('seller_create_order_submit_button'),
                  isLoading: opsState.isSubmittingOrder,
                  label: opsState.isSubmittingOrder
                      ? 'Creating Order...'
                      : 'Create Order & View UPI Payment Instructions',
                  onPressed: opsState.isSubmittingOrder
                      ? null
                      : () async {
                          await opsCtrl.createOrder(
                            name: _nameCtrl.text,
                            whatsapp: _whatsappCtrl.text,
                            email: _emailCtrl.text,
                            quantity: _quantity,
                          );
                        },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMyOrdersTab(
    BuildContext context,
    SellerOperationsState opsState,
    SellerOperationsController opsCtrl,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SearchAndFilterBar(
          controller: _orderSearchCtrl,
          fieldKey: const Key('seller_orders_search_field'),
          labelText: 'Search own orders by number, customer, or UTR',
          actionLabel: 'Filter',
          isLoading: opsState.isLoadingOrders,
          filters: const [
            'ALL',
            'PENDING_PAYMENT',
            'PAYMENT_SUBMITTED',
            'TICKETS_ISSUED',
          ],
          selectedFilter: opsState.orderStatusFilter,
          onSubmit: (q) => opsCtrl.loadOrders(query: q),
          onFilterSelected: (status) => opsCtrl.loadOrders(status: status),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (opsState.isLoadingOrders && opsState.orders.isEmpty)
          const LoadingSkeleton(cardCount: 3, height: 88)
        else if (opsState.ordersError != null &&
            opsState.ordersError is! NetworkFailure)
          ErrorState(
            title: 'Unable to Load Orders',
            message: opsState.ordersError!.message,
            retryLabel: 'Retry Loading Orders',
            onRetry: () => opsCtrl.loadOrders(),
          )
        else if (opsState.orders.isEmpty)
          const EmptyState(
            icon: Icons.receipt_long_outlined,
            title: 'No Orders Found',
            message:
                'No orders found for your seller account matching the current filter.',
          )
        else
          ...opsState.orders.map(
            (order) => Padding(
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
                              '${order.orderNumber} • ${order.customerFullName}',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          StatusBadge(
                            label: order.status,
                            tone: order.isTicketsIssued
                                ? StatusTone.success
                                : StatusTone.warning,
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        '${order.quantity} ticket(s) • ₹${order.totalAmountInr.toStringAsFixed(0)} • '
                        'Payment: ${order.payment.status}'
                        '${order.payment.utrReference != null ? ' • UTR: ${order.payment.utrReference}' : ''}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: () {
                            _payerNameCtrl.text = order.payment.payerName ?? '';
                            _paymentNoteCtrl.clear();
                            opsCtrl.selectOrder(order);
                          },
                          child: Text(
                            order.isAwaitingPayment
                                ? 'Submit Proof'
                                : 'View Detail',
                          ),
                        ),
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
}
