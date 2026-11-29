import 'dart:typed_data';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'package:ssfi_lucky_draw_mobile/core/config/app_config.dart';
import 'package:ssfi_lucky_draw_mobile/core/design_system/design_system.dart';
import 'package:ssfi_lucky_draw_mobile/features/admin/domain/admin_models.dart';
import 'package:ssfi_lucky_draw_mobile/features/admin/domain/admin_operations_repository.dart';
import 'package:ssfi_lucky_draw_mobile/features/admin/presentation/admin_dashboard_screen.dart';
import 'package:ssfi_lucky_draw_mobile/features/admin/presentation/admin_operations_controller.dart';
import 'package:ssfi_lucky_draw_mobile/features/auth/domain/auth_identity.dart';
import 'package:ssfi_lucky_draw_mobile/features/auth/domain/auth_state.dart';
import 'package:ssfi_lucky_draw_mobile/features/auth/presentation/auth_controller.dart';
import 'package:ssfi_lucky_draw_mobile/features/customer/domain/customer_models.dart';
import 'package:ssfi_lucky_draw_mobile/features/customer/domain/customer_repository.dart';
import 'package:ssfi_lucky_draw_mobile/features/customer/presentation/customer_controller.dart';
import 'package:ssfi_lucky_draw_mobile/features/customer/presentation/customer_dashboard_screen.dart';
import 'package:ssfi_lucky_draw_mobile/features/seller/domain/seller_models.dart';
import 'package:ssfi_lucky_draw_mobile/features/seller/domain/seller_operations_repository.dart';
import 'package:ssfi_lucky_draw_mobile/features/seller/presentation/seller_operations_controller.dart';
import 'package:ssfi_lucky_draw_mobile/features/seller/presentation/seller_payment_panel.dart';
import 'package:ssfi_lucky_draw_mobile/features/seller/presentation/seller_payment_settings_view.dart';

class _MockSellerRepo extends Mock implements SellerOperationsRepository {}

class _MockAdminRepo extends Mock implements AdminOperationsRepository {}

class _MockCustomerRepo extends Mock implements CustomerRepository {}

class _FakeAuthController extends AuthController {
  _FakeAuthController(this._initial);
  final AuthState _initial;

  @override
  AuthState build() => _initial;

  @override
  Future<void> refreshRoles() async {}
}

class _FakePicker implements PaymentScreenshotPicker {
  _FakePicker(this.file);
  final SelectedScreenshotFile? file;

  @override
  Future<SelectedScreenshotFile?> pickScreenshot() async => file;
}

const _previewConfig = AppConfig(
  supabaseUrl: 'https://jiyuiydzsfydjklosvvq.supabase.co',
  supabasePublishableKey: 'test-publishable-key',
  apiBaseUrl: 'https://preview.ssfi.test/api/mobile/v1',
);

final _validPng = Uint8List.fromList(<int>[
  0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d,
]);

void main() {
  setUpAll(() {
    registerFallbackValue(Uint8List(0));
  });

  group('Phase 5A — Seller Payment Settings & Advisory Recommendation', () {
    test('controller loads, updates, uploads, and removes seller payment QR',
        () async {
      final repo = _MockSellerRepo();
      const initialSettings = SellerPaymentSettings(
        sellerCode: 'SELLER-007',
        displayName: 'Alpha Seller',
        upiId: 'alpha@okaxis',
        accountName: 'Alpha SSFI',
        paymentInstructions: 'Pay exact amount',
        isQrActive: true,
        hasQrImage: true,
        qrPreviewUrl: 'https://signed.preview.test/qr.png',
        qrPreviewExpiresInSeconds: 60,
      );
      const removedSettings = SellerPaymentSettings(
        sellerCode: 'SELLER-007',
        displayName: 'Alpha Seller',
        upiId: 'alpha@okaxis',
        accountName: 'Alpha SSFI',
        paymentInstructions: 'Pay exact amount',
        isQrActive: false,
        hasQrImage: false,
      );

      when(() => repo.fetchPaymentSettings())
          .thenAnswer((_) async => initialSettings);
      when(
        () => repo.updatePaymentSettings(
          upiId: any(named: 'upiId'),
          accountName: any(named: 'accountName'),
          paymentInstructions: any(named: 'paymentInstructions'),
          isQrActive: any(named: 'isQrActive'),
        ),
      ).thenAnswer((_) async => initialSettings);
      when(
        () => repo.uploadPaymentQr(
          bytes: any(named: 'bytes'),
          fileName: any(named: 'fileName'),
          mimeType: any(named: 'mimeType'),
        ),
      ).thenAnswer((_) async {});
      when(() => repo.removePaymentQr()).thenAnswer((_) async {});

      final container = ProviderContainer(
        overrides: [
          sellerOperationsRepositoryProvider.overrideWithValue(repo),
          paymentScreenshotPickerProvider.overrideWithValue(
            _FakePicker(
              SelectedScreenshotFile(
                bytes: _validPng,
                fileName: 'qr.png',
                mimeType: 'image/png',
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(sellerOperationsControllerProvider.notifier);
      final loaded = await ctrl.loadPaymentSettings();
      expect(loaded?.sellerCode, 'SELLER-007');
      expect(loaded?.hasQrImage, isTrue);

      final saved = await ctrl.savePaymentSettings(
        upiId: 'alpha@okaxis',
        accountName: 'Alpha SSFI',
        isQrActive: true,
      );
      expect(saved?.isQrActive, isTrue);

      final uploaded = await ctrl.pickAndUploadPaymentQr();
      expect(uploaded?.hasQrImage, isTrue);

      // Preview-before-save flow
      final staged = await ctrl.pickPaymentQrForPreview();
      expect(staged, isNotNull);
      expect(
        container.read(sellerOperationsControllerProvider).stagedPaymentQr,
        isNotNull,
      );
      final confirmed = await ctrl.confirmUploadStagedPaymentQr();
      expect(confirmed?.hasQrImage, isTrue);
      expect(
        container.read(sellerOperationsControllerProvider).stagedPaymentQr,
        isNull,
      );

      when(() => repo.fetchPaymentSettings())
          .thenAnswer((_) async => removedSettings);
      final removed = await ctrl.removePaymentQr();
      expect(removed, isTrue);
      expect(
        container
            .read(sellerOperationsControllerProvider)
            .paymentSettings
            ?.isQrActive,
        isFalse,
      );
    });

    testWidgets(
        'SellerPaymentPanel renders advisory recommendation on PAYMENT_SUBMITTED without marking VERIFIED',
        (tester) async {
      final repo = _MockSellerRepo();
      when(
        () => repo.submitOrderRecommendation(
          orderId: any(named: 'orderId'),
          recommendation: any(named: 'recommendation'),
          note: any(named: 'note'),
        ),
      ).thenAnswer(
        (_) async => const SellerRecommendationResult(
          paymentId: 'pay-1',
          orderId: 'ord-1',
          orderNumber: 'ORD-2026-000101',
          paymentStatus: 'SUBMITTED',
          orderStatus: 'PAYMENT_SUBMITTED',
          recommendation: 'RECOMMENDED_APPROVAL',
          note: 'Bank SMS matched',
          reviewedAt: '2026-11-21T18:30:00Z',
        ),
      );

      const submittedOrder = SellerOrderItem(
        id: 'ord-1',
        orderNumber: 'ORD-2026-000101',
        quantity: 2,
        totalAmountPaise: 20000,
        status: 'PAYMENT_SUBMITTED',
        createdAt: '2026-11-21T18:00:00Z',
        customerFullName: 'Ramesh Kumar',
        customerWhatsapp: '+919999999999',
        payment: SellerOrderPaymentInfo(
          id: 'pay-1',
          status: 'SUBMITTED',
          hasScreenshot: true,
        ),
        upiInstructions: SellerUpiInstructions(
          payeeName: 'Alpha SSFI',
          currency: 'INR',
          amountPaise: 20000,
          isQrActive: true,
          upiId: 'alpha@okaxis',
        ),
        tickets: [],
      );

      final payerCtrl = TextEditingController();
      final noteCtrl = TextEditingController();
      addTearDown(() {
        payerCtrl.dispose();
        noteCtrl.dispose();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sellerOperationsRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: ThemeData.light(useMaterial3: true).copyWith(
              extensions: const [AppSemanticColors.light],
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                child: Consumer(
                  builder: (context, ref, _) {
                    final opsState =
                        ref.watch(sellerOperationsControllerProvider);
                    final opsCtrl =
                        ref.read(sellerOperationsControllerProvider.notifier);
                    return SellerPaymentPanel(
                      order: submittedOrder,
                      opsState: opsState,
                      opsCtrl: opsCtrl,
                      payerNameCtrl: payerCtrl,
                      paymentNoteCtrl: noteCtrl,
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );

      expect(
        find.byKey(const Key('seller_recommendation_section')),
        findsOneWidget,
      );
      expect(find.text('Advisory Only'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('seller_recommendation_note_field')),
        'Bank SMS matched',
      );
      await tester.tap(
        find.byKey(const Key('seller_submit_recommendation_button')),
      );
      await tester.pumpAndSettle();

      verify(
        () => repo.submitOrderRecommendation(
          orderId: 'ord-1',
          recommendation: 'RECOMMENDED_APPROVAL',
          note: 'Bank SMS matched',
        ),
      ).called(1);
    });

    testWidgets('SellerPaymentSettingsView renders controls and saves',
        (tester) async {
      final repo = _MockSellerRepo();
      const settings = SellerPaymentSettings(
        sellerCode: 'SELLER-007',
        displayName: 'Alpha Seller',
        upiId: 'alpha@okaxis',
        accountName: 'Alpha SSFI',
        isQrActive: false,
        hasQrImage: false,
      );

      when(
        () => repo.updatePaymentSettings(
          upiId: any(named: 'upiId'),
          accountName: any(named: 'accountName'),
          paymentInstructions: any(named: 'paymentInstructions'),
          isQrActive: any(named: 'isQrActive'),
        ),
      ).thenAnswer((_) async => settings);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sellerOperationsRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: ThemeData.light(useMaterial3: true).copyWith(
              extensions: const [AppSemanticColors.light],
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                child: Consumer(
                  builder: (context, ref, _) {
                    final opsCtrl =
                        ref.read(sellerOperationsControllerProvider.notifier);
                    return SellerPaymentSettingsView(
                      opsState: const SellerOperationsState(
                        paymentSettings: settings,
                      ),
                      opsCtrl: opsCtrl,
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );

      expect(
        find.byKey(const Key('seller_payment_settings_view')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('seller_settings_upload_qr_button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('seller_settings_save_button')),
        findsOneWidget,
      );
      final qrSwitch = tester.widget<SwitchListTile>(
        find.byKey(const Key('seller_settings_qr_active_switch')),
      );
      expect(qrSwitch.onChanged, isNull);
      expect(qrSwitch.value, isFalse);
      expect(find.text('NO QR UPLOADED'), findsOneWidget);
    });
  });

  group('Phase 5D — Admin Ticket Deliveries & Idempotent Retry', () {
    testWidgets(
        'AdminDashboardScreen displays Deliveries tab and retries FAILED job',
        (tester) async {
      final adminRepo = _MockAdminRepo();
      when(() => adminRepo.fetchCollectionSummary()).thenAnswer(
        (_) async => const AdminCollectionSummary(
          verifiedCollectionPaise: 50000,
          verifiedPaymentsCount: 5,
          pendingPaymentsCount: 1,
          rejectedPaymentsCount: 0,
          totalOrdersCount: 6,
          activeSellersCount: 2,
          campaignName: 'SSFI Preview',
          campaignStatus: 'ACTIVE',
          ticketPricePaise: 10000,
          totalTicketLimit: 1000,
          soldTicketCount: 5,
          remainingTicketCount: 995,
        ),
      );
      when(
        () => adminRepo.listPayments(
          status: any(named: 'status'),
          query: any(named: 'query'),
          sellerId: any(named: 'sellerId'),
        ),
      ).thenAnswer((_) async => const []);
      when(
        () => adminRepo.fetchDeliveries(
          status: any(named: 'status'),
          limit: any(named: 'limit'),
        ),
      ).thenAnswer(
        (_) async => const AdminDeliveriesData(
          metrics: AdminDeliveryMetrics(
            totalQueued: 1,
            totalSent: 4,
            totalFailed: 1,
            totalRetrying: 0,
          ),
          deliveries: [
            AdminDeliveryItem(
              id: 'del-1',
              orderNumber: 'ORD-2026-000101',
              eventType: 'TICKETS_ISSUED',
              recipientMasked: 'ra***@example.test',
              status: 'FAILED',
              attemptCount: 3,
              maxAttempts: 3,
              provider: 'apps_script',
              errorCategory: 'PROVIDER_TIMEOUT',
              createdAt: '2026-11-21T18:00:00Z',
              canRetry: true,
            ),
          ],
        ),
      );
      when(() => adminRepo.retryDelivery('del-1')).thenAnswer(
        (_) async => const AdminDeliveryRetryResult(
          id: 'del-1',
          status: 'QUEUED',
          attemptCount: 3,
          maxAttempts: 4,
        ),
      );

      const authState = AuthAuthenticated(
        identity: AuthIdentity(
          userId: 'admin-1',
          email: 'admin@ssfi.preview.internal',
          accountStatus: 'ACTIVE',
          roles: [MobileRbacRole.admin],
          primaryRole: MobileRbacRole.admin,
          customerProfileLinked: false,
        ),
        activeWorkspace: AppWorkspace.admin,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appConfigProvider.overrideWithValue(_previewConfig),
            authControllerProvider.overrideWith(
              () => _FakeAuthController(authState),
            ),
            adminOperationsRepositoryProvider.overrideWithValue(adminRepo),
          ],
          child: MaterialApp(
            theme: ThemeData.light(useMaterial3: true).copyWith(
              extensions: const [AppSemanticColors.light],
            ),
            home: const AdminDashboardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('admin_tab_deliveries_chip')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('admin_deliveries_tab')), findsOneWidget);
      expect(find.textContaining('ra***@example.test'), findsOneWidget);
      expect(find.textContaining('PROVIDER_TIMEOUT'), findsOneWidget);

      await tester.ensureVisible(
        find.byKey(const Key('admin_retry_delivery_del-1')),
      );
      await tester.tap(find.byKey(const Key('admin_retry_delivery_del-1')));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Re-queue Delivery'));
      await tester.pumpAndSettle();

      verify(() => adminRepo.retryDelivery('del-1')).called(1);
    });

    testWidgets(
        'AdminDashboardScreen Payment Detail supports audited screenshot preview, resend email, and WhatsApp prep',
        (tester) async {
      final adminRepo = _MockAdminRepo();
      when(() => adminRepo.fetchCollectionSummary()).thenAnswer(
        (_) async => const AdminCollectionSummary(
          verifiedCollectionPaise: 50000,
          verifiedPaymentsCount: 5,
          pendingPaymentsCount: 0,
          rejectedPaymentsCount: 0,
          totalOrdersCount: 5,
          activeSellersCount: 2,
          campaignName: 'SSFI Preview',
          campaignStatus: 'ACTIVE',
          ticketPricePaise: 10000,
          totalTicketLimit: 1000,
          soldTicketCount: 5,
          remainingTicketCount: 995,
        ),
      );
      when(
        () => adminRepo.listPayments(
          status: any(named: 'status'),
          query: any(named: 'query'),
          sellerId: any(named: 'sellerId'),
        ),
      ).thenAnswer(
        (_) async => const [
          AdminPaymentQueueItem(
            id: 'pay-99',
            status: 'VERIFIED',
            amountPaise: 10000,
            hasScreenshot: true,
            orderId: 'ord-99',
            orderNumber: 'ORD-2026-000099',
            quantity: 1,
            totalAmountPaise: 10000,
            orderStatus: 'TICKETS_ISSUED',
            customerName: 'Ramesh Kumar',
            sellerReviewStatus: 'RECOMMENDED_APPROVAL',
            sellerReviewNote: 'Confirmed',
            tickets: [
              SellerOrderTicket(ticketNumber: 'SSFI-000099', status: 'ISSUED'),
            ],
            events: [
              AdminPaymentEventItem(
                id: 'ev-1',
                eventType: 'VERIFIED',
                createdAt: '2026-11-21T18:10:00Z',
              ),
            ],
          ),
        ],
      );
      when(() => adminRepo.getPaymentScreenshotPreview('pay-99')).thenAnswer(
        (_) async => const AdminPaymentScreenshotPreview(
          url: 'https://signed.preview.test/proof.png',
          contentType: 'image/png',
          fileSizeBytes: 50000,
          expiresInSeconds: 120,
        ),
      );
      when(() => adminRepo.resendOrderTicketEmail('ord-99')).thenAnswer(
        (_) async => const AdminOrderResendEmailResult(
          id: 'del-99',
          orderId: 'ord-99',
          orderNumber: 'ORD-2026-000099',
          recipientMasked: 'ra***@example.test',
          status: 'QUEUED',
        ),
      );
      when(() => adminRepo.prepareOrderWhatsAppDelivery('ord-99')).thenAnswer(
        (_) async => const AdminOrderWhatsAppDelivery(
          orderId: 'ord-99',
          orderNumber: 'ORD-2026-000099',
          url: 'https://wa.me/919999999999?text=SSFI',
          recipientMasked: '91****9999',
          ticketNumbers: ['SSFI-000099'],
          messageText: 'SSFI-000099',
        ),
      );

      const authState = AuthAuthenticated(
        identity: AuthIdentity(
          userId: 'admin-1',
          email: 'admin@ssfi.preview.internal',
          accountStatus: 'ACTIVE',
          roles: [MobileRbacRole.admin],
          primaryRole: MobileRbacRole.admin,
          customerProfileLinked: false,
        ),
        activeWorkspace: AppWorkspace.admin,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appConfigProvider.overrideWithValue(_previewConfig),
            authControllerProvider.overrideWith(
              () => _FakeAuthController(authState),
            ),
            adminOperationsRepositoryProvider.overrideWithValue(adminRepo),
          ],
          child: MaterialApp(
            theme: ThemeData.light(useMaterial3: true).copyWith(
              extensions: const [AppSemanticColors.light],
            ),
            home: const AdminDashboardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Pending Payments & Issuance'));
      await tester.tap(find.text('Pending Payments & Issuance'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Details'));
      await tester.tap(find.text('Details'));
      await tester.pumpAndSettle();

      expect(find.textContaining('RECOMMENDED_APPROVAL'), findsOneWidget);
      expect(find.textContaining('Payment History (1 event(s))'), findsOneWidget);

      await tester.ensureVisible(
        find.byKey(const Key('admin_view_screenshot_button')),
      );
      await tester.tap(find.byKey(const Key('admin_view_screenshot_button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('admin_screenshot_preview_box')),
        findsOneWidget,
      );

      await tester.ensureVisible(
        find.byKey(const Key('admin_prepare_whatsapp_button')),
      );
      await tester.tap(find.byKey(const Key('admin_prepare_whatsapp_button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('admin_whatsapp_prepared_box')),
        findsOneWidget,
      );
      expect(find.textContaining('91****9999'), findsOneWidget);

      await tester.ensureVisible(
        find.byKey(const Key('admin_resend_email_button')),
      );
      await tester.tap(find.byKey(const Key('admin_resend_email_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Queue Resend'));
      await tester.pumpAndSettle();
      verify(() => adminRepo.resendOrderTicketEmail('ord-99')).called(1);
    });
  });

  group('Phase 5E — Customer Ticket QR Modal & KPIs', () {
    testWidgets('CustomerDashboardScreen opens canonical ticket QR dialog',
        (tester) async {
      final custRepo = _MockCustomerRepo();
      when(() => custRepo.fetchDashboard()).thenAnswer(
        (_) async => const CustomerDashboardData(
          customer: CustomerProfileSummary(
            fullName: 'Preview Customer',
            phone: '+919999999999',
            whatsappNumber: '+919999999999',
            email: 'preview-test-customer@ssfi.preview.internal',
          ),
          campaignName: 'SSFI Fundraising Lucky Draw',
          campaignStatus: 'ACTIVE',
          orders: [
            CustomerOrderSummaryItem(
              id: 'ord-1',
              orderNumber: 'ORD-2026-000201',
              quantity: 1,
              totalAmountPaise: 10000,
              status: 'TICKETS_ISSUED',
              createdAt: '2026-11-21T18:00:00Z',
              paymentStatus: 'VERIFIED',
              deliveryStatus: 'SENT',
              tickets: [
                SellerOrderTicket(
                  ticketNumber: 'SSFI-000201',
                  status: 'ISSUED',
                ),
              ],
            ),
            CustomerOrderSummaryItem(
              id: 'ord-2',
              orderNumber: 'ORD-2026-000202',
              quantity: 1,
              totalAmountPaise: 10000,
              status: 'PENDING_PAYMENT',
              createdAt: '2026-11-22T18:00:00Z',
              paymentStatus: 'PENDING',
              paymentSnapshot: CustomerOrderPaymentSnapshot(
                upiId: 'seller007@okaxis',
                accountName: 'Alpha SSFI',
                sellerDisplayName: 'Alpha Seller',
                paymentInstructions: 'Pay exact ₹100',
                qrPreviewUrl: 'https://signed.preview.test/seller-qr.png',
                isQrAvailable: true,
              ),
              tickets: [],
            ),
            CustomerOrderSummaryItem(
              id: 'ord-3',
              orderNumber: 'ORD-2026-000203',
              quantity: 1,
              totalAmountPaise: 10000,
              status: 'PENDING_PAYMENT',
              createdAt: '2026-11-22T18:05:00Z',
              paymentStatus: 'PENDING',
              paymentSnapshot: CustomerOrderPaymentSnapshot(
                isQrAvailable: false,
              ),
              tickets: [],
            ),
          ],
          tickets: [
            CustomerIssuedTicketItem(
              ticketNumber: 'SSFI-000201',
              status: 'ISSUED',
              orderNumber: 'ORD-2026-000201',
            ),
          ],
          certifiedWinners: [],
        ),
      );

      const authState = AuthAuthenticated(
        identity: AuthIdentity(
          userId: 'cust-user-1',
          email: 'preview-test-customer@ssfi.preview.internal',
          accountStatus: 'ACTIVE',
          roles: [],
          primaryRole: null,
          customerProfileLinked: true,
        ),
        activeWorkspace: AppWorkspace.customer,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appConfigProvider.overrideWithValue(_previewConfig),
            authControllerProvider.overrideWith(
              () => _FakeAuthController(authState),
            ),
            customerRepositoryProvider.overrideWithValue(custRepo),
          ],
          child: MaterialApp(
            theme: ThemeData.light(useMaterial3: true).copyWith(
              extensions: const [AppSemanticColors.light],
            ),
            home: const CustomerDashboardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Approved Payments'), findsOneWidget);
      expect(find.text('Pending Verification'), findsOneWidget);

      final qrBtn = find.byKey(const Key('customer_ticket_qr_btn_SSFI-000201'));
      await tester.ensureVisible(qrBtn);
      await tester.tap(qrBtn);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('customer_ticket_qr_dialog')), findsOneWidget);
      expect(find.byType(QrImageView), findsOneWidget);

      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('My Orders & Payment Status'));
      await tester.tap(find.text('My Orders & Payment Status'));
      await tester.pumpAndSettle();
      expect(find.text('SENT'), findsOneWidget);
      expect(
        find.byKey(const Key('customer_seller_qr_card_ord-2')),
        findsOneWidget,
      );
      expect(find.textContaining('seller007@okaxis'), findsOneWidget);
      expect(
        find.byKey(const Key('customer_seller_qr_unavailable_ord-3')),
        findsOneWidget,
      );
    });
  });
}
