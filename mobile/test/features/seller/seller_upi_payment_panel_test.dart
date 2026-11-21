// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:ssfi_lucky_draw_mobile/app/theme/app_theme.dart';
import 'package:ssfi_lucky_draw_mobile/features/seller/domain/seller_models.dart';
import 'package:ssfi_lucky_draw_mobile/features/seller/domain/seller_operations_repository.dart';
import 'package:ssfi_lucky_draw_mobile/features/seller/domain/upi_payment_validator.dart';
import 'package:ssfi_lucky_draw_mobile/features/seller/presentation/seller_operations_controller.dart';
import 'package:ssfi_lucky_draw_mobile/features/seller/presentation/seller_payment_panel.dart';

class _MockSellerOpsRepo extends Mock implements SellerOperationsRepository {}

class _MockScreenshotPicker extends Mock implements PaymentScreenshotPicker {}

class _FakeUpiLauncher implements UpiAppLauncher {
  _FakeUpiLauncher({required this.outcome});

  final UpiLaunchOutcome outcome;
  Uri? lastLaunchedUri;

  @override
  Future<UpiLaunchOutcome> launchUpiUri(Uri uri) async {
    lastLaunchedUri = uri;
    return outcome;
  }
}

SellerOrderItem _buildOrder({
  String status = 'PENDING_PAYMENT',
  String paymentStatus = 'PENDING',
  int totalAmountPaise = 20000,
  String? upiId = 'seller007@upi',
  String? upiUri = 'upi://pay?pa=seller007%40upi&pn=Alpha+Seller&am=200.00&cu=INR&tn=ORD-2026-000101',
  bool isQrActive = true,
  bool hasScreenshot = false,
  String? instructions = 'Pay exact amount and upload screenshot.',
}) {
  return SellerOrderItem(
    id: 'ord-4h-1',
    orderNumber: 'ORD-2026-000101',
    quantity: 2,
    totalAmountPaise: totalAmountPaise,
    status: status,
    createdAt: '2026-11-21T13:00:00Z',
    customerFullName: 'Ramesh Kumar',
    payment: SellerOrderPaymentInfo(
      id: 'pay-4h-1',
      status: paymentStatus,
      hasScreenshot: hasScreenshot,
    ),
    tickets: const [],
    upiInstructions: SellerUpiInstructions(
      payeeName: 'Alpha Seller',
      upiId: upiId,
      amountPaise: totalAmountPaise,
      currency: 'INR',
      upiUri: upiUri,
      paymentInstructions: instructions,
      isQrActive: isQrActive,
    ),
  );
}

void main() {
  group('Phase 4H — Server-Authoritative UPI Validation', () {
    test('accepts valid active seller UPI QR with matching UPI ID and order amount', () {
      final res = validateServerUpiPayment(
        order: _buildOrder(),
        seller: const SellerProfileSummary(
          id: 's1',
          sellerCode: 'SELLER-007',
          displayName: 'Alpha Seller',
          isActive: true,
          isQrActive: true,
          upiId: 'seller007@upi',
        ),
      );
      expect(res.isValid, isTrue);
      expect(res.upiId, 'seller007@upi');
      expect(res.payeeName, 'Alpha Seller');
      expect(res.parsedUri?.queryParameters['am'], '200.00');
    });

    test('rejects inactive seller, missing/inactive UPI config, and invalid/mismatched UPI URI', () {
      // Inactive seller
      final inactive = validateServerUpiPayment(
        order: _buildOrder(),
        seller: const SellerProfileSummary(
          id: 's1',
          sellerCode: 'SELLER-007',
          displayName: 'Alpha Seller',
          isActive: false,
          isQrActive: true,
          upiId: 'seller007@upi',
        ),
      );
      expect(inactive.isValid, isFalse);
      expect(inactive.unavailableReason, contains('inactive'));

      // Missing UPI config
      final missing = validateServerUpiPayment(
        order: _buildOrder(upiId: null, isQrActive: false, upiUri: null),
      );
      expect(missing.isValid, isFalse);

      // Invalid scheme (e.g. https instead of upi://pay)
      final badScheme = validateServerUpiPayment(
        order: _buildOrder(upiUri: 'https://evil.example/pay?pa=seller007@upi&am=200.00'),
      );
      expect(badScheme.isValid, isFalse);

      // Mismatched UPI ID in URI vs server seller UPI ID
      final mismatchedPa = validateServerUpiPayment(
        order: _buildOrder(upiUri: 'upi://pay?pa=attacker%40upi&am=200.00&cu=INR'),
      );
      expect(mismatchedPa.isValid, isFalse);

      // Mismatched order amount in URI vs backend-authoritative order amount
      final mismatchedAmount = validateServerUpiPayment(
        order: _buildOrder(upiUri: 'upi://pay?pa=seller007%40upi&am=1.00&cu=INR'),
      );
      expect(mismatchedAmount.isValid, isFalse);
    });
  });

  group('Phase 4H — SellerPaymentPanel Widget & Workflow Tests', () {
    testWidgets('renders QR code, copies UPI ID & link, handles available/unavailable UPI app, and submits screenshot-only proof without UTR or auto-verification', (tester) async {
      final repo = _MockSellerOpsRepo();
      final picker = _MockScreenshotPicker();
      final unavailableLauncher =
          _FakeUpiLauncher(outcome: UpiLaunchOutcome.noCompatibleApp);
      final jpegBytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10]);

      String? clipboardText;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboardText = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );

      when(() => picker.pickScreenshot()).thenAnswer(
        (_) async => SelectedScreenshotFile(
          bytes: jpegBytes,
          fileName: 'payment-proof.jpg',
          mimeType: 'image/jpeg',
        ),
      );
      when(
        () => repo.uploadOrderScreenshot(
          orderId: 'ord-4h-1',
          bytes: jpegBytes,
          fileName: 'payment-proof.jpg',
          mimeType: 'image/jpeg',
        ),
      ).thenAnswer(
        (_) async => SellerScreenshotUploadResult(
          replaced: false,
          contentType: 'image/jpeg',
          fileSizeBytes: jpegBytes.length,
          uploadedAt: '2026-11-21T13:10:00Z',
          order: _buildOrder(hasScreenshot: true),
        ),
      );
      when(
        () => repo.submitManualUpi(
          orderId: 'ord-4h-1',
          utr: '',
          payerName: 'Ramesh Kumar',
          paymentNote: 'Paid via QR',
        ),
      ).thenAnswer(
        (_) async => _buildOrder(
          status: 'PAYMENT_SUBMITTED',
          paymentStatus: 'SUBMITTED',
          hasScreenshot: true,
        ),
      );

      final payerCtrl = TextEditingController();
      final noteCtrl = TextEditingController();
      addTearDown(payerCtrl.dispose);
      addTearDown(noteCtrl.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sellerOperationsRepositoryProvider.overrideWithValue(repo),
            paymentScreenshotPickerProvider.overrideWithValue(picker),
            upiAppLauncherProvider.overrideWithValue(unavailableLauncher),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Consumer(
                  builder: (context, ref, _) {
                    final opsState =
                        ref.watch(sellerOperationsControllerProvider);
                    final opsCtrl =
                        ref.read(sellerOperationsControllerProvider.notifier);
                    final order = opsState.selectedOrder ?? _buildOrder();
                    return SellerPaymentPanel(
                      order: order,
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
      await tester.pumpAndSettle();

      // 1. QR rendered BEFORE screenshot upload; UTR field does NOT exist
      expect(find.byType(QrImageView), findsOneWidget);
      expect(find.byKey(const Key('seller_upi_qr_view')), findsOneWidget);
      expect(find.text('UPI ID: seller007@upi'), findsOneWidget);
      expect(find.text('₹200.00 INR'), findsOneWidget);
      expect(find.byKey(const Key('seller_upi_utr_field')), findsNothing);

      // 2. Copy UPI ID & Copy Payment Link
      await tester.ensureVisible(find.byKey(const Key('seller_copy_upi_id_button')));
      await tester.tap(find.byKey(const Key('seller_copy_upi_id_button')));
      await tester.pumpAndSettle();
      expect(clipboardText, 'seller007@upi');

      await tester.ensureVisible(find.byKey(const Key('seller_copy_upi_uri_button')));
      await tester.tap(find.byKey(const Key('seller_copy_upi_uri_button')));
      await tester.pumpAndSettle();
      expect(clipboardText, startsWith('upi://pay?pa=seller007'));

      // 3. Open UPI App unavailable handled gracefully (no crash, no fake verified state)
      await tester.ensureVisible(find.byKey(const Key('seller_open_upi_app_button')));
      await tester.tap(find.byKey(const Key('seller_open_upi_app_button')));
      await tester.pumpAndSettle();
      expect(unavailableLauncher.lastLaunchedUri?.scheme, 'upi');
      expect(find.textContaining('No compatible UPI app'), findsOneWidget);

      // 4. Select screenshot, fill optional details, submit proof without UTR
      await tester.ensureVisible(find.byKey(const Key('seller_upload_screenshot_button')));
      await tester.tap(find.byKey(const Key('seller_upload_screenshot_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('seller_screenshot_preview_image')), findsOneWidget);

      await tester.enterText(find.byKey(const Key('seller_upi_payer_field')), 'Ramesh Kumar');
      await tester.enterText(find.byKey(const Key('seller_payment_note_field')), 'Paid via QR');
      await tester.ensureVisible(find.byKey(const Key('seller_submit_upi_button')));
      await tester.tap(find.byKey(const Key('seller_submit_upi_button')));
      await tester.pumpAndSettle();

      // 5. Transitions to PAYMENT_SUBMITTED (awaiting manual admin review), never VERIFIED or tickets issued
      expect(find.text('PAYMENT_SUBMITTED'), findsOneWidget);
      expect(find.text('Payment: SUBMITTED'), findsOneWidget);
      expect(find.textContaining('Awaiting manual admin verification'), findsOneWidget);
      expect(find.textContaining('Issued Tickets'), findsNothing);
    });

    testWidgets('hides QR and shows unavailable banner when seller UPI configuration is missing', (tester) async {
      final payerCtrl = TextEditingController();
      final noteCtrl = TextEditingController();
      addTearDown(payerCtrl.dispose);
      addTearDown(noteCtrl.dispose);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Consumer(
                  builder: (context, ref, _) {
                    return SellerPaymentPanel(
                      order: _buildOrder(
                        upiId: null,
                        upiUri: null,
                        isQrActive: false,
                      ),
                      opsState: ref.watch(sellerOperationsControllerProvider),
                      opsCtrl:
                          ref.read(sellerOperationsControllerProvider.notifier),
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
      await tester.pumpAndSettle();

      expect(find.byType(QrImageView), findsNothing);
      expect(find.byKey(const Key('seller_open_upi_app_button')), findsNothing);
      expect(find.byKey(const Key('seller_upi_unavailable_banner')), findsOneWidget);
    });

    test('rejects HEIC/HEIF and oversized screenshots with actionable ValidationFailure messages', () {
      final heicBytes = Uint8List.fromList([
        0x00, 0x00, 0x00, 0x18,
        0x66, 0x74, 0x79, 0x70, // ftyp
        0x68, 0x65, 0x69, 0x63, // heic
      ]);
      expect(isHeicOrHeifBytes(heicBytes), isTrue);
      expect(
        () => validateAndNormalizeScreenshot(heicBytes),
        throwsA(
          predicate(
            (e) => e.toString().contains('HEIC/HEIF'),
          ),
        ),
      );

      final oversized = Uint8List(kMaxPaymentScreenshotBytes + 1);
      oversized[0] = 0xFF;
      oversized[1] = 0xD8;
      oversized[2] = 0xFF;
      expect(
        () => validateAndNormalizeScreenshot(oversized),
        throwsA(
          predicate(
            (e) => e.toString().contains('2 MB'),
          ),
        ),
      );
    });
  });
}
