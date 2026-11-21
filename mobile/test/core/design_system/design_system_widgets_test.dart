// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssfi_lucky_draw_mobile/app/theme/app_theme.dart';
import 'package:ssfi_lucky_draw_mobile/core/design_system/design_system.dart';

void main() {
  group('Hybrid Design System Components', () {
    testWidgets('KPIStatCard, StatusBadge, AnalyticsCard, and ChartCard render cleanly in Light and Dark themes', (tester) async {
      for (final theme in [AppTheme.light, AppTheme.dark]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: const [
                    KPIStatCard(
                      title: 'Verified Collection',
                      value: '₹45,000',
                      subtitle: '45 verified payments',
                      icon: Icons.account_balance_wallet_outlined,
                      tone: StatusTone.success,
                    ),
                    SizedBox(height: 12),
                    AnalyticsCard(
                      title: 'Campaign Ticket Allocation',
                      primaryMetric: '45.0% Sold',
                      progress: 0.45,
                      progressLabel: '450 / 1000 tickets',
                      trailingBadge: StatusBadge(
                        label: 'ACTIVE',
                        tone: StatusTone.success,
                      ),
                    ),
                    SizedBox(height: 12),
                    ChartCard(
                      title: 'Payment Distribution',
                      segments: [
                        ChartSegment(
                          label: 'Verified',
                          value: 45,
                          tone: StatusTone.success,
                        ),
                        ChartSegment(
                          label: 'Pending',
                          value: 5,
                          tone: StatusTone.warning,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Verified Collection'), findsOneWidget);
        expect(find.text('₹45,000'), findsOneWidget);
        expect(find.text('45.0% Sold'), findsOneWidget);
        expect(find.text('Verified: 45 (90%)'), findsOneWidget);
        expect(find.text('Pending: 5 (10%)'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('EmptyState, ErrorState, LoadingSkeleton, OfflineBanner, and ConfirmationDialog interact properly', (tester) async {
      var retried = false;
      bool? confirmed;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    OfflineBanner(
                      message: 'Offline mode active',
                      onRetry: () => retried = true,
                    ),
                    const SizedBox(height: 12),
                    const LoadingSkeleton(cardCount: 2),
                    const SizedBox(height: 12),
                    const EmptyState(
                      icon: Icons.inbox_outlined,
                      title: 'Nothing Here',
                      message: 'No records available.',
                    ),
                    const SizedBox(height: 12),
                    ErrorState(
                      message: 'Backend unavailable',
                      onRetry: () => retried = true,
                    ),
                    const SizedBox(height: 12),
                    AppPrimaryButton(
                      label: 'Open Confirm',
                      onPressed: () async {
                        confirmed = await ConfirmationDialog.show(
                          context,
                          title: 'Confirm Action',
                          message: 'Proceed with test action?',
                          confirmLabel: 'Proceed',
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Offline mode active'), findsOneWidget);
      expect(find.text('Nothing Here'), findsOneWidget);
      expect(find.text('Backend unavailable'), findsOneWidget);

      await tester.tap(find.text('Retry').first);
      expect(retried, isTrue);

      await tester.ensureVisible(find.text('Open Confirm'));
      await tester.tap(find.text('Open Confirm'));
      await tester.pumpAndSettle();

      expect(find.text('Confirm Action'), findsOneWidget);
      await tester.tap(find.text('Proceed'));
      await tester.pumpAndSettle();
      expect(confirmed, isTrue);
    });

    testWidgets('SearchAndFilterBar submits query and triggers filter selection cleanly on narrow width', (tester) async {
      final ctrl = TextEditingController();
      addTearDown(ctrl.dispose);
      String? lastQuery;
      String? lastFilter;

      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(12),
              child: SearchAndFilterBar(
                controller: ctrl,
                labelText: 'Search orders',
                actionLabel: 'Search',
                filters: const ['ALL', 'VERIFIED'],
                selectedFilter: 'ALL',
                onSubmit: (q) => lastQuery = q,
                onFilterSelected: (f) => lastFilter = f,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'ORD-001');
      await tester.tap(find.text('Search'));
      await tester.tap(find.text('VERIFIED'));
      await tester.pumpAndSettle();

      expect(lastQuery, 'ORD-001');
      expect(lastFilter, 'VERIFIED');
      expect(tester.takeException(), isNull);
    });
  });
}
