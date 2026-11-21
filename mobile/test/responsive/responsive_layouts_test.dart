import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:ssfi_lucky_draw_mobile/app/theme/app_theme.dart';
import 'package:ssfi_lucky_draw_mobile/features/admin/domain/admin_models.dart';
import 'package:ssfi_lucky_draw_mobile/features/admin/domain/admin_operations_repository.dart';
import 'package:ssfi_lucky_draw_mobile/features/admin/presentation/admin_dashboard_screen.dart';
import 'package:ssfi_lucky_draw_mobile/features/admin/presentation/admin_operations_controller.dart';
import 'package:ssfi_lucky_draw_mobile/features/auth/domain/auth_identity.dart';
import 'package:ssfi_lucky_draw_mobile/features/auth/domain/auth_repository.dart';
import 'package:ssfi_lucky_draw_mobile/features/auth/presentation/auth_controller.dart';
import 'package:ssfi_lucky_draw_mobile/features/customer/domain/customer_models.dart';
import 'package:ssfi_lucky_draw_mobile/features/customer/domain/customer_repository.dart';
import 'package:ssfi_lucky_draw_mobile/features/customer/presentation/customer_controller.dart';
import 'package:ssfi_lucky_draw_mobile/features/customer/presentation/customer_dashboard_screen.dart';
import 'package:ssfi_lucky_draw_mobile/features/seller/domain/seller_models.dart';
import 'package:ssfi_lucky_draw_mobile/features/seller/domain/seller_operations_repository.dart';
import 'package:ssfi_lucky_draw_mobile/features/seller/presentation/seller_dashboard_screen.dart';
import 'package:ssfi_lucky_draw_mobile/features/seller/presentation/seller_operations_controller.dart';
import 'package:ssfi_lucky_draw_mobile/features/super_admin/domain/super_admin_models.dart';
import 'package:ssfi_lucky_draw_mobile/features/super_admin/domain/super_admin_repository.dart';
import 'package:ssfi_lucky_draw_mobile/features/super_admin/presentation/super_admin_controller.dart';
import 'package:ssfi_lucky_draw_mobile/features/super_admin/presentation/super_admin_dashboard_screen.dart';

class _MockAuthRepo extends Mock implements AuthRepository {}

class _MockSuperAdminRepo extends Mock implements SuperAdminRepository {}

class _MockAdminRepo extends Mock implements AdminOperationsRepository {}

class _MockSellerRepo extends Mock implements SellerOperationsRepository {}

class _MockCustomerRepo extends Mock implements CustomerRepository {}

void main() {
  final viewports = <String, Size>{
    'small_phone_320x568': const Size(320, 568),
    'standard_phone_390x844': const Size(390, 844),
    'tablet_768x1024': const Size(768, 1024),
    'landscape_844x390': const Size(844, 390),
  };

  group('Responsive & Adaptive Layouts Across All Four Roles', () {
    for (final entry in viewports.entries) {
      testWidgets('SUPER_ADMIN renders without overflow on ${entry.key}', (tester) async {
        final authRepo = _MockAuthRepo();
        final saRepo = _MockSuperAdminRepo();
        final events = StreamController<AuthSessionEvent>.broadcast();
        addTearDown(events.close);

        when(() => authRepo.authEvents()).thenAnswer((_) => events.stream);
        when(() => authRepo.hasActiveSession()).thenAnswer((_) async => true);
        when(() => authRepo.fetchAuthoritativeIdentity()).thenAnswer(
          (_) async => const AuthIdentity(
            userId: 'sa-1',
            email: 'sa@ssfi.org',
            accountStatus: 'ACTIVE',
            roles: [MobileRbacRole.superAdmin],
            primaryRole: MobileRbacRole.superAdmin,
            customerProfileLinked: false,
          ),
        );
        when(() => saRepo.fetchOverview()).thenAnswer(
          (_) async => const SuperAdminOverviewData(
            governance: SuperAdminGovernanceMetrics(
              campaignName: 'SSFI Lucky Draw',
              campaignStatus: 'ACTIVE',
              verifiedCollectionPaise: 5000000,
              verifiedPaymentsCount: 50,
              pendingPaymentsCount: 3,
              soldTicketCount: 500,
              totalTicketLimit: 1000,
              remainingTicketCount: 500,
              activeSellersCount: 6,
              totalSellersCount: 7,
              totalUsersCount: 12,
            ),
            users: [],
            sellers: [],
            firstPrizeDualAuth: FirstPrizeDualAuthStatus(
              drawStatus: 'READY',
              firstPrizeTitle: '1st Prize',
              eligibleTicketCount: 500,
            ),
            recentAuditLogs: [],
          ),
        );

        tester.view.physicalSize = entry.value;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authRepositoryProvider.overrideWithValue(authRepo),
              superAdminRepositoryProvider.overrideWithValue(saRepo),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const SuperAdminDashboardScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        if (entry.value.width < 600) {
          expect(find.byType(NavigationBar), findsOneWidget);
        } else {
          expect(find.byType(NavigationRail), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('ADMIN, SELLER, and CUSTOMER render without overflow under 1.8x large text scaling on compact phone', (tester) async {
      final authRepo = _MockAuthRepo();
      final adminRepo = _MockAdminRepo();
      final sellerRepo = _MockSellerRepo();
      final customerRepo = _MockCustomerRepo();
      final events = StreamController<AuthSessionEvent>.broadcast();
      addTearDown(events.close);

      when(() => authRepo.authEvents()).thenAnswer((_) => events.stream);
      when(() => authRepo.hasActiveSession()).thenAnswer((_) async => true);
      when(() => authRepo.fetchAuthoritativeIdentity()).thenAnswer(
        (_) async => const AuthIdentity(
          userId: 'u-1',
          email: 'user@ssfi.org',
          accountStatus: 'ACTIVE',
          roles: [MobileRbacRole.admin],
          primaryRole: MobileRbacRole.admin,
          customerProfileLinked: true,
        ),
      );
      when(() => adminRepo.fetchCollectionSummary()).thenAnswer(
        (_) async => const AdminCollectionSummary(
          verifiedCollectionPaise: 100000,
          verifiedPaymentsCount: 5,
          pendingPaymentsCount: 2,
          rejectedPaymentsCount: 1,
          totalOrdersCount: 8,
          activeSellersCount: 4,
          campaignName: 'SSFI Lucky Draw',
          campaignStatus: 'ACTIVE',
          ticketPricePaise: 10000,
          totalTicketLimit: 1000,
          soldTicketCount: 10,
          remainingTicketCount: 990,
        ),
      );
      when(() => adminRepo.listPayments(status: 'SUBMITTED', query: ''))
          .thenAnswer((_) async => const []);
      when(() => sellerRepo.fetchDashboard()).thenAnswer(
        (_) async => const SellerDashboardData(
          seller: SellerProfileSummary(
            id: 's1',
            sellerCode: 'SELLER-007',
            displayName: 'Alpha Seller',
            isActive: true,
            isQrActive: true,
          ),
          campaign: SellerCampaignSummary(
            name: 'SSFI Lucky Draw',
            status: 'ACTIVE',
            isSellingOpen: true,
            scheduleDescription: 'Open',
            ticketPricePaise: 10000,
            totalTicketLimit: 1000,
            soldTicketCount: 10,
            remainingTicketCount: 990,
          ),
          metrics: SellerMetricsSummary(
            ticketsIssuedCount: 5,
            verifiedCollectionPaise: 50000,
            pendingPaymentsCount: 1,
            awaitingPaymentOrdersCount: 1,
            issuedOrdersCount: 3,
            totalOrdersCount: 5,
            unreadMessagesCount: 0,
          ),
          recentOrders: [],
        ),
      );
      when(() => customerRepo.fetchDashboard()).thenAnswer(
        (_) async => const CustomerDashboardData(
          customer: CustomerProfileSummary(
            fullName: 'Preview Synthetic Customer',
            phone: '+910000000099',
            whatsappNumber: '+910000000099',
          ),
          campaignName: 'SSFI Lucky Draw',
          campaignStatus: 'ACTIVE',
          orders: [],
          tickets: [],
          certifiedWinners: [],
        ),
      );

      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final screen in const <Widget>[
        AdminDashboardScreen(),
        SellerDashboardScreen(),
        CustomerDashboardScreen(),
      ]) {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authRepositoryProvider.overrideWithValue(authRepo),
              adminOperationsRepositoryProvider.overrideWithValue(adminRepo),
              sellerOperationsRepositoryProvider.overrideWithValue(sellerRepo),
              customerRepositoryProvider.overrideWithValue(customerRepo),
            ],
            child: MaterialApp(
              theme: AppTheme.dark,
              home: MediaQuery(
                data: const MediaQueryData(
                  size: Size(360, 740),
                  textScaler: TextScaler.linear(1.8),
                ),
                child: screen,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  });
}
