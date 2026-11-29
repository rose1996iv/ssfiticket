import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/errors/app_failure.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/seller_operations_remote_datasource.dart';
import '../data/seller_operations_repository_impl.dart';
import '../domain/screenshot_validator.dart';
import '../domain/seller_models.dart';
import '../domain/seller_operations_repository.dart';

export '../domain/screenshot_validator.dart'
    show
        VerifiedImageFormat,
        inspectImageMagicBytes,
        isHeicOrHeifBytes,
        kMaxPaymentScreenshotBytes,
        validateAndNormalizeScreenshot;

abstract interface class PaymentScreenshotPicker {
  Future<SelectedScreenshotFile?> pickScreenshot();
}

/// Picks a gallery image safely on Android 12+ (`content://` backed Photo Picker)
/// without requesting EXIF/MediaStore metadata or relying on raw filesystem paths,
/// then validates and normalizes strictly from binary magic bytes.
class ImagePickerPaymentScreenshotPicker implements PaymentScreenshotPicker {
  ImagePickerPaymentScreenshotPicker({ImagePicker? picker})
      : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  static String _safeExtension(String name) {
    final dot = name.lastIndexOf('.');
    if (dot <= 0 || dot >= name.length - 1) return 'none';
    final ext = name.substring(dot + 1).toLowerCase();
    return ext.length <= 8 ? ext : 'other';
  }

  @override
  Future<SelectedScreenshotFile?> pickScreenshot() async {
    XFile? xFile;
    try {
      xFile = await _picker.pickImage(
        source: ImageSource.gallery,
        requestFullMetadata: false,
      );
    } on PlatformException catch (e) {
      debugPrint(
        '[SSFI][ScreenshotPicker] stage=pick source=gallery errorType=PlatformException code=${e.code}',
      );
      if (e.code == 'photo_access_denied') {
        throw const ValidationFailure(
          'Gallery access was denied. Allow photo access in Android Settings and try again.',
        );
      }
      if (e.code == 'already_active') {
        throw const ValidationFailure(
          'Image picker is already open. Please finish or cancel the current selection.',
        );
      }
      throw const ValidationFailure(
        'Could not open the image picker. Please try again.',
      );
    } catch (e) {
      debugPrint(
        '[SSFI][ScreenshotPicker] stage=pick source=gallery errorType=${e.runtimeType}',
      );
      throw const ValidationFailure(
        'Could not open the image picker. Please try again.',
      );
    }

    if (xFile == null) return null;

    final ext = _safeExtension(xFile.name);
    final mimeMeta = xFile.mimeType ?? 'unknown';

    Uint8List bytes;
    try {
      bytes = await xFile.readAsBytes();
    } catch (e) {
      debugPrint(
        '[SSFI][ScreenshotPicker] stage=read_bytes source=gallery ext=$ext mime=$mimeMeta errorType=${e.runtimeType}',
      );
      throw const ValidationFailure(
        'Unable to read the selected file from device storage. Please choose a JPEG, PNG, or WebP screenshot.',
      );
    }

    try {
      final normalized = validateAndNormalizeScreenshot(bytes);
      debugPrint(
        '[SSFI][ScreenshotPicker] stage=validated source=gallery ext=$ext mime=$mimeMeta bytes=${bytes.length} format=${normalized.mimeType}',
      );
      return normalized;
    } on AppFailure {
      final detected = inspectImageMagicBytes(bytes)?.mimeType ??
          (isHeicOrHeifBytes(bytes) ? 'image/heic' : 'unknown');
      debugPrint(
        '[SSFI][ScreenshotPicker] stage=validate source=gallery ext=$ext mime=$mimeMeta bytes=${bytes.length} detected=$detected',
      );
      rethrow;
    }
  }
}

final paymentScreenshotPickerProvider = Provider<PaymentScreenshotPicker>(
  (ref) => ImagePickerPaymentScreenshotPicker(),
);

final sellerOperationsRepositoryProvider =
    Provider<SellerOperationsRepository>((ref) {
  final dio = ref.watch(mobileDioProvider);
  return SellerOperationsRepositoryImpl(SellerOperationsRemoteDataSource(dio));
});

enum SellerWorkspaceTab { overview, newOrder, myOrders, paymentSettings }

class SellerOperationsState {
  const SellerOperationsState({
    this.activeTab = SellerWorkspaceTab.overview,
    this.isLoadingDashboard = false,
    this.dashboard,
    this.dashboardError,
    this.isLoadingOrders = false,
    this.orders = const [],
    this.ordersError,
    this.orderStatusFilter = 'ALL',
    this.orderSearchQuery = '',
    this.isSearchingCustomers = false,
    this.customerLookupResults = const [],
    this.customerLookupError,
    this.selectedOrder,
    this.stagedScreenshot,
    this.isSubmittingOrder = false,
    this.orderSubmissionError,
    this.isUploadingScreenshot = false,
    this.screenshotUploadError,
    this.isSubmittingUpi = false,
    this.upiSubmissionError,
    this.isLoadingPaymentSettings = false,
    this.isSavingPaymentSettings = false,
    this.isUploadingPaymentQr = false,
    this.stagedPaymentQr,
    this.paymentSettings,
    this.paymentSettingsError,
    this.isSubmittingRecommendation = false,
    this.recommendationError,
    this.lastRecommendation,
    this.lastSuccessNotice,
  });

  final SellerWorkspaceTab activeTab;
  final bool isLoadingDashboard;
  final SellerDashboardData? dashboard;
  final AppFailure? dashboardError;

  final bool isLoadingOrders;
  final List<SellerOrderItem> orders;
  final AppFailure? ordersError;
  final String orderStatusFilter;
  final String orderSearchQuery;

  final bool isSearchingCustomers;
  final List<SellerCustomerItem> customerLookupResults;
  final AppFailure? customerLookupError;

  final SellerOrderItem? selectedOrder;
  final SelectedScreenshotFile? stagedScreenshot;
  final bool isSubmittingOrder;
  final AppFailure? orderSubmissionError;

  final bool isUploadingScreenshot;
  final AppFailure? screenshotUploadError;

  final bool isSubmittingUpi;
  final AppFailure? upiSubmissionError;

  final bool isLoadingPaymentSettings;
  final bool isSavingPaymentSettings;
  final bool isUploadingPaymentQr;
  final SelectedScreenshotFile? stagedPaymentQr;
  final SellerPaymentSettings? paymentSettings;
  final AppFailure? paymentSettingsError;

  final bool isSubmittingRecommendation;
  final AppFailure? recommendationError;
  final SellerRecommendationResult? lastRecommendation;

  final String? lastSuccessNotice;

  SellerOperationsState copyWith({
    SellerWorkspaceTab? activeTab,
    bool? isLoadingDashboard,
    SellerDashboardData? dashboard,
    AppFailure? dashboardError,
    bool clearDashboardError = false,
    bool? isLoadingOrders,
    List<SellerOrderItem>? orders,
    AppFailure? ordersError,
    bool clearOrdersError = false,
    String? orderStatusFilter,
    String? orderSearchQuery,
    bool? isSearchingCustomers,
    List<SellerCustomerItem>? customerLookupResults,
    AppFailure? customerLookupError,
    bool clearCustomerLookupError = false,
    SellerOrderItem? selectedOrder,
    bool clearSelectedOrder = false,
    SelectedScreenshotFile? stagedScreenshot,
    bool clearStagedScreenshot = false,
    bool? isSubmittingOrder,
    AppFailure? orderSubmissionError,
    bool clearOrderSubmissionError = false,
    bool? isUploadingScreenshot,
    AppFailure? screenshotUploadError,
    bool clearScreenshotUploadError = false,
    bool? isSubmittingUpi,
    AppFailure? upiSubmissionError,
    bool clearUpiSubmissionError = false,
    bool? isLoadingPaymentSettings,
    bool? isSavingPaymentSettings,
    bool? isUploadingPaymentQr,
    SelectedScreenshotFile? stagedPaymentQr,
    bool clearStagedPaymentQr = false,
    SellerPaymentSettings? paymentSettings,
    AppFailure? paymentSettingsError,
    bool clearPaymentSettingsError = false,
    bool? isSubmittingRecommendation,
    AppFailure? recommendationError,
    bool clearRecommendationError = false,
    SellerRecommendationResult? lastRecommendation,
    bool clearLastRecommendation = false,
    String? lastSuccessNotice,
    bool clearLastSuccessNotice = false,
  }) {
    return SellerOperationsState(
      activeTab: activeTab ?? this.activeTab,
      isLoadingDashboard: isLoadingDashboard ?? this.isLoadingDashboard,
      dashboard: dashboard ?? this.dashboard,
      dashboardError:
          clearDashboardError ? null : (dashboardError ?? this.dashboardError),
      isLoadingOrders: isLoadingOrders ?? this.isLoadingOrders,
      orders: orders ?? this.orders,
      ordersError: clearOrdersError ? null : (ordersError ?? this.ordersError),
      orderStatusFilter: orderStatusFilter ?? this.orderStatusFilter,
      orderSearchQuery: orderSearchQuery ?? this.orderSearchQuery,
      isSearchingCustomers: isSearchingCustomers ?? this.isSearchingCustomers,
      customerLookupResults:
          customerLookupResults ?? this.customerLookupResults,
      customerLookupError: clearCustomerLookupError
          ? null
          : (customerLookupError ?? this.customerLookupError),
      selectedOrder:
          clearSelectedOrder ? null : (selectedOrder ?? this.selectedOrder),
      stagedScreenshot: clearStagedScreenshot
          ? null
          : (stagedScreenshot ?? this.stagedScreenshot),
      isSubmittingOrder: isSubmittingOrder ?? this.isSubmittingOrder,
      orderSubmissionError: clearOrderSubmissionError
          ? null
          : (orderSubmissionError ?? this.orderSubmissionError),
      isUploadingScreenshot:
          isUploadingScreenshot ?? this.isUploadingScreenshot,
      screenshotUploadError: clearScreenshotUploadError
          ? null
          : (screenshotUploadError ?? this.screenshotUploadError),
      isSubmittingUpi: isSubmittingUpi ?? this.isSubmittingUpi,
      upiSubmissionError: clearUpiSubmissionError
          ? null
          : (upiSubmissionError ?? this.upiSubmissionError),
      isLoadingPaymentSettings:
          isLoadingPaymentSettings ?? this.isLoadingPaymentSettings,
      isSavingPaymentSettings:
          isSavingPaymentSettings ?? this.isSavingPaymentSettings,
      isUploadingPaymentQr: isUploadingPaymentQr ?? this.isUploadingPaymentQr,
      stagedPaymentQr: clearStagedPaymentQr
          ? null
          : (stagedPaymentQr ?? this.stagedPaymentQr),
      paymentSettings: paymentSettings ?? this.paymentSettings,
      paymentSettingsError: clearPaymentSettingsError
          ? null
          : (paymentSettingsError ?? this.paymentSettingsError),
      isSubmittingRecommendation:
          isSubmittingRecommendation ?? this.isSubmittingRecommendation,
      recommendationError: clearRecommendationError
          ? null
          : (recommendationError ?? this.recommendationError),
      lastRecommendation: clearLastRecommendation
          ? null
          : (lastRecommendation ?? this.lastRecommendation),
      lastSuccessNotice: clearLastSuccessNotice
          ? null
          : (lastSuccessNotice ?? this.lastSuccessNotice),
    );
  }
}

final sellerOperationsControllerProvider =
    NotifierProvider<SellerOperationsController, SellerOperationsState>(
  SellerOperationsController.new,
);

class SellerOperationsController extends Notifier<SellerOperationsState> {
  @override
  SellerOperationsState build() {
    ref.watch(sellerOperationsRepositoryProvider);
    return const SellerOperationsState();
  }

  void setTab(SellerWorkspaceTab tab) {
    state = state.copyWith(
      activeTab: tab,
      clearOrderSubmissionError: true,
      clearScreenshotUploadError: true,
      clearUpiSubmissionError: true,
      clearLastSuccessNotice: true,
    );
  }

  void selectOrder(SellerOrderItem? order) {
    state = state.copyWith(
      selectedOrder: order,
      clearSelectedOrder: order == null,
      clearStagedScreenshot: true,
      clearScreenshotUploadError: true,
      clearUpiSubmissionError: true,
      clearLastSuccessNotice: true,
    );
  }

  void clearStagedScreenshot() {
    state = state.copyWith(
      clearStagedScreenshot: true,
      clearScreenshotUploadError: true,
    );
  }

  Future<SelectedScreenshotFile?> pickScreenshotForPreview() async {
    if (state.isUploadingScreenshot || state.isSubmittingUpi) return null;
    state = state.copyWith(
      clearScreenshotUploadError: true,
      clearUpiSubmissionError: true,
    );
    try {
      final picker = ref.read(paymentScreenshotPickerProvider);
      final selected = await picker.pickScreenshot();
      if (selected == null) return null;
      final normalized = validateAndNormalizeScreenshot(
        selected.bytes,
        claimedMimeType: selected.mimeType,
      );
      state = state.copyWith(
        stagedScreenshot: normalized,
        clearScreenshotUploadError: true,
      );
      return normalized;
    } on AppFailure catch (e) {
      state = state.copyWith(
        clearStagedScreenshot: true,
        screenshotUploadError: e,
      );
      return null;
    } catch (e) {
      debugPrint(
        '[SSFI][ScreenshotPicker] stage=preview_stage errorType=${e.runtimeType}',
      );
      state = state.copyWith(
        clearStagedScreenshot: true,
        screenshotUploadError: const ValidationFailure(
          'Unable to process the selected screenshot. Please select a JPEG, PNG, or WebP image (max 2 MB).',
        ),
      );
      return null;
    }
  }

  Future<void> loadDashboard() async {
    final repo = ref.read(sellerOperationsRepositoryProvider);
    state = state.copyWith(
      isLoadingDashboard: true,
      clearDashboardError: true,
    );
    try {
      final data = await repo.fetchDashboard();
      state = state.copyWith(
        isLoadingDashboard: false,
        dashboard: data,
        orders: state.orders.isEmpty ? data.recentOrders : state.orders,
      );
    } on AppFailure catch (e) {
      state = state.copyWith(
        isLoadingDashboard: false,
        dashboardError: e,
      );
    } catch (_) {
      state = state.copyWith(
        isLoadingDashboard: false,
        dashboardError: const UnknownFailure(),
      );
    }
  }

  Future<void> loadOrders({String? status, String? query}) async {
    final repo = ref.read(sellerOperationsRepositoryProvider);
    final nextStatus = status ?? state.orderStatusFilter;
    final nextQuery = query ?? state.orderSearchQuery;
    state = state.copyWith(
      isLoadingOrders: true,
      orderStatusFilter: nextStatus,
      orderSearchQuery: nextQuery,
      clearOrdersError: true,
    );
    try {
      final list = await repo.listOrders(status: nextStatus, query: nextQuery);
      state = state.copyWith(
        isLoadingOrders: false,
        orders: list,
      );
    } on AppFailure catch (e) {
      state = state.copyWith(
        isLoadingOrders: false,
        ordersError: e,
      );
    } catch (_) {
      state = state.copyWith(
        isLoadingOrders: false,
        ordersError: const UnknownFailure(),
      );
    }
  }

  Future<void> searchCustomers(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      state = state.copyWith(
        customerLookupResults: const [],
        clearCustomerLookupError: true,
      );
      return;
    }
    if (trimmed.length < 2) {
      state = state.copyWith(
        customerLookupError: const ValidationFailure(
          'Enter at least 2 characters to search customers.',
        ),
      );
      return;
    }

    final repo = ref.read(sellerOperationsRepositoryProvider);
    state = state.copyWith(
      isSearchingCustomers: true,
      clearCustomerLookupError: true,
    );
    try {
      final results = await repo.lookupCustomers(trimmed);
      state = state.copyWith(
        isSearchingCustomers: false,
        customerLookupResults: results,
      );
    } on AppFailure catch (e) {
      state = state.copyWith(
        isSearchingCustomers: false,
        customerLookupError: e,
      );
    } catch (_) {
      state = state.copyWith(
        isSearchingCustomers: false,
        customerLookupError: const UnknownFailure(),
      );
    }
  }

  Future<SellerOrderItem?> createOrder({
    required String name,
    required String whatsapp,
    required String email,
    required int quantity,
  }) async {
    if (state.isSubmittingOrder) return null;

    final cleanName = name.trim();
    final cleanWhatsapp = whatsapp.trim();
    final cleanEmail = email.trim();
    if (cleanName.length < 2) {
      state = state.copyWith(
        orderSubmissionError: const ValidationFailure(
          'Customer full name must be at least 2 characters.',
        ),
      );
      return null;
    }
    final digits = cleanWhatsapp.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 7 || digits.length > 15) {
      state = state.copyWith(
        orderSubmissionError: const ValidationFailure(
          'WhatsApp number must contain between 7 and 15 digits.',
        ),
      );
      return null;
    }
    if (!cleanEmail.contains('@') || !cleanEmail.contains('.')) {
      state = state.copyWith(
        orderSubmissionError: const ValidationFailure(
          'Enter a valid customer email address.',
        ),
      );
      return null;
    }
    if (quantity < 1 || quantity > 1000) {
      state = state.copyWith(
        orderSubmissionError: const ValidationFailure(
          'Ticket quantity must be between 1 and 1,000.',
        ),
      );
      return null;
    }

    final repo = ref.read(sellerOperationsRepositoryProvider);
    state = state.copyWith(
      isSubmittingOrder: true,
      clearOrderSubmissionError: true,
      clearLastSuccessNotice: true,
    );
    try {
      final created = await repo.createOrder(
        name: cleanName,
        whatsapp: cleanWhatsapp,
        email: cleanEmail,
        quantity: quantity,
      );
      state = state.copyWith(
        isSubmittingOrder: false,
        selectedOrder: created,
        clearStagedScreenshot: true,
        orders: [created, ...state.orders.where((o) => o.id != created.id)],
        lastSuccessNotice:
            'Order ${created.orderNumber} created. Upload a payment screenshot to submit for verification.',
      );
      return created;
    } on AppFailure catch (e) {
      state = state.copyWith(
        isSubmittingOrder: false,
        orderSubmissionError: e,
      );
      return null;
    } catch (_) {
      state = state.copyWith(
        isSubmittingOrder: false,
        orderSubmissionError: const UnknownFailure(),
      );
      return null;
    }
  }

  Future<SellerScreenshotUploadResult?> pickAndUploadScreenshot(
    String orderId,
  ) async {
    if (state.isUploadingScreenshot) return null;
    final picker = ref.read(paymentScreenshotPickerProvider);
    final selected = await picker.pickScreenshot();
    if (selected == null) return null;
    return uploadScreenshotBytes(
      orderId: orderId,
      bytes: selected.bytes,
      fileName: selected.fileName,
      mimeType: selected.mimeType,
    );
  }

  Future<SellerScreenshotUploadResult?> uploadScreenshotBytes({
    required String orderId,
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
  }) async {
    if (state.isUploadingScreenshot) return null;

    final SelectedScreenshotFile normalized;
    try {
      normalized = validateAndNormalizeScreenshot(
        bytes,
        claimedMimeType: mimeType,
      );
    } on AppFailure catch (e) {
      state = state.copyWith(screenshotUploadError: e);
      return null;
    }

    final repo = ref.read(sellerOperationsRepositoryProvider);
    state = state.copyWith(
      isUploadingScreenshot: true,
      clearScreenshotUploadError: true,
      clearLastSuccessNotice: true,
    );
    try {
      final result = await repo.uploadOrderScreenshot(
        orderId: orderId,
        bytes: normalized.bytes,
        fileName: normalized.fileName,
        mimeType: normalized.mimeType,
      );
      final updatedOrder = result.order;
      final nextOrders = updatedOrder != null
          ? state.orders
              .map((o) => o.id == updatedOrder.id ? updatedOrder : o)
              .toList(growable: false)
          : state.orders;
      state = state.copyWith(
        isUploadingScreenshot: false,
        selectedOrder: updatedOrder ?? state.selectedOrder,
        clearStagedScreenshot: true,
        orders: nextOrders,
        lastSuccessNotice: result.replaced
            ? 'Payment screenshot replaced securely. You can now submit payment proof.'
            : 'Payment screenshot uploaded securely. You can now submit payment proof.',
      );
      return result;
    } on AppFailure catch (e) {
      state = state.copyWith(
        isUploadingScreenshot: false,
        screenshotUploadError: e,
      );
      return null;
    } catch (_) {
      state = state.copyWith(
        isUploadingScreenshot: false,
        screenshotUploadError: const UnknownFailure(),
      );
      return null;
    }
  }

  /// Primary Phase 4G screenshot-only payment proof submission flow.
  /// Uploads any staged screenshot first, requires a verified screenshot,
  /// omits UTR, and transitions the order to PAYMENT_SUBMITTED for manual
  /// admin review (never VERIFIED, never issues tickets).
  Future<SellerOrderItem?> submitPaymentProof({
    required String orderId,
    String payerName = '',
    String paymentNote = '',
  }) async {
    if (state.isSubmittingUpi || state.isUploadingScreenshot) return null;

    final staged = state.stagedScreenshot;
    final hasUploadedScreenshot =
        state.selectedOrder?.id == orderId &&
        state.selectedOrder?.payment.hasScreenshot == true;

    if (staged == null && !hasUploadedScreenshot) {
      state = state.copyWith(
        upiSubmissionError: const ValidationFailure(
          'A payment confirmation screenshot is required before submitting payment proof.',
        ),
      );
      return null;
    }

    if (staged != null) {
      final uploaded = await uploadScreenshotBytes(
        orderId: orderId,
        bytes: staged.bytes,
        fileName: staged.fileName,
        mimeType: staged.mimeType,
      );
      if (uploaded == null) {
        return null;
      }
    }

    return submitManualUpi(
      orderId: orderId,
      utr: '',
      payerName: payerName,
      paymentNote: paymentNote,
    );
  }

  Future<SellerOrderItem?> submitManualUpi({
    required String orderId,
    String utr = '',
    String payerName = '',
    String paymentNote = '',
  }) async {
    if (state.isSubmittingUpi) return null;

    final cleanUtr = utr.trim();
    if (cleanUtr.isNotEmpty && cleanUtr.length < 6) {
      state = state.copyWith(
        upiSubmissionError: const ValidationFailure(
          'UTR / Reference must be at least 6 characters when provided.',
        ),
      );
      return null;
    }

    final cleanNote = paymentNote.trim();
    if (cleanNote.length > 300) {
      state = state.copyWith(
        upiSubmissionError: const ValidationFailure(
          'Payment note cannot exceed 300 characters.',
        ),
      );
      return null;
    }

    final repo = ref.read(sellerOperationsRepositoryProvider);
    state = state.copyWith(
      isSubmittingUpi: true,
      clearUpiSubmissionError: true,
      clearLastSuccessNotice: true,
    );
    try {
      final updated = await repo.submitManualUpi(
        orderId: orderId,
        utr: cleanUtr,
        payerName: payerName.trim(),
        paymentNote: cleanNote,
      );
      final nextOrders = state.orders
          .map((o) => o.id == updated.id ? updated : o)
          .toList(growable: false);
      state = state.copyWith(
        isSubmittingUpi: false,
        selectedOrder: updated,
        clearStagedScreenshot: true,
        orders: nextOrders,
        lastSuccessNotice:
            'Payment proof submitted for ${updated.orderNumber}. Awaiting admin verification.',
      );
      return updated;
    } on AppFailure catch (e) {
      state = state.copyWith(
        isSubmittingUpi: false,
        upiSubmissionError: e,
      );
      return null;
    } catch (_) {
      state = state.copyWith(
        isSubmittingUpi: false,
        upiSubmissionError: const UnknownFailure(),
      );
      return null;
    }
  }

  Future<SellerPaymentSettings?> loadPaymentSettings() async {
    final repo = ref.read(sellerOperationsRepositoryProvider);
    state = state.copyWith(
      isLoadingPaymentSettings: true,
      clearPaymentSettingsError: true,
    );
    try {
      final settings = await repo.fetchPaymentSettings();
      state = state.copyWith(
        isLoadingPaymentSettings: false,
        paymentSettings: settings,
      );
      return settings;
    } on AppFailure catch (e) {
      state = state.copyWith(
        isLoadingPaymentSettings: false,
        paymentSettingsError: e,
      );
      return null;
    } catch (_) {
      state = state.copyWith(
        isLoadingPaymentSettings: false,
        paymentSettingsError: const UnknownFailure(),
      );
      return null;
    }
  }

  Future<SellerPaymentSettings?> savePaymentSettings({
    String? upiId,
    String? accountName,
    String? paymentInstructions,
    bool? isQrActive,
  }) async {
    if (state.isSavingPaymentSettings) return null;
    final repo = ref.read(sellerOperationsRepositoryProvider);
    state = state.copyWith(
      isSavingPaymentSettings: true,
      clearPaymentSettingsError: true,
      clearLastSuccessNotice: true,
    );
    try {
      final updated = await repo.updatePaymentSettings(
        upiId: upiId,
        accountName: accountName,
        paymentInstructions: paymentInstructions,
        isQrActive: isQrActive,
      );
      state = state.copyWith(
        isSavingPaymentSettings: false,
        paymentSettings: updated,
        lastSuccessNotice:
            'Seller payment settings saved. Existing orders preserve their original payment snapshot.',
      );
      return updated;
    } on AppFailure catch (e) {
      state = state.copyWith(
        isSavingPaymentSettings: false,
        paymentSettingsError: e,
      );
      return null;
    } catch (_) {
      state = state.copyWith(
        isSavingPaymentSettings: false,
        paymentSettingsError: const UnknownFailure(),
      );
      return null;
    }
  }

  void clearStagedPaymentQr() {
    state = state.copyWith(
      clearStagedPaymentQr: true,
      clearPaymentSettingsError: true,
    );
  }

  Future<SelectedScreenshotFile?> pickPaymentQrForPreview() async {
    if (state.isUploadingPaymentQr) return null;
    state = state.copyWith(
      clearPaymentSettingsError: true,
      clearLastSuccessNotice: true,
    );
    try {
      final picker = ref.read(paymentScreenshotPickerProvider);
      final selected = await picker.pickScreenshot();
      if (selected == null) return null;
      final normalized = validateAndNormalizeScreenshot(
        selected.bytes,
        claimedMimeType: selected.mimeType,
      );
      state = state.copyWith(
        stagedPaymentQr: normalized,
        clearPaymentSettingsError: true,
      );
      return normalized;
    } on AppFailure catch (e) {
      state = state.copyWith(
        clearStagedPaymentQr: true,
        paymentSettingsError: e,
      );
      return null;
    } catch (_) {
      state = state.copyWith(
        clearStagedPaymentQr: true,
        paymentSettingsError: const ValidationFailure(
          'Unable to process the selected QR image. Choose a JPEG, PNG, or WebP file (max 2 MB).',
        ),
      );
      return null;
    }
  }

  Future<SellerPaymentSettings?> confirmUploadStagedPaymentQr() async {
    final staged = state.stagedPaymentQr;
    if (staged == null || state.isUploadingPaymentQr) return null;
    final repo = ref.read(sellerOperationsRepositoryProvider);
    state = state.copyWith(
      isUploadingPaymentQr: true,
      clearPaymentSettingsError: true,
      clearLastSuccessNotice: true,
    );
    try {
      await repo.uploadPaymentQr(
        bytes: staged.bytes,
        fileName: staged.fileName,
        mimeType: staged.mimeType,
      );
      final refreshed = await repo.fetchPaymentSettings();
      state = state.copyWith(
        isUploadingPaymentQr: false,
        clearStagedPaymentQr: true,
        paymentSettings: refreshed,
        lastSuccessNotice:
            'Personal UPI QR uploaded to private storage. Save your UPI details and await Administrator verification to activate it.',
      );
      return refreshed;
    } on AppFailure catch (e) {
      state = state.copyWith(
        isUploadingPaymentQr: false,
        paymentSettingsError: e,
      );
      return null;
    } catch (_) {
      state = state.copyWith(
        isUploadingPaymentQr: false,
        paymentSettingsError: const UnknownFailure(),
      );
      return null;
    }
  }

  Future<SellerPaymentSettings?> pickAndUploadPaymentQr() async {
    if (state.isUploadingPaymentQr) return null;
    state = state.copyWith(
      clearPaymentSettingsError: true,
      clearLastSuccessNotice: true,
    );
    try {
      final picker = ref.read(paymentScreenshotPickerProvider);
      final selected = await picker.pickScreenshot();
      if (selected == null) return null;
      final normalized = validateAndNormalizeScreenshot(
        selected.bytes,
        claimedMimeType: selected.mimeType,
      );

      final repo = ref.read(sellerOperationsRepositoryProvider);
      state = state.copyWith(isUploadingPaymentQr: true);
      await repo.uploadPaymentQr(
        bytes: normalized.bytes,
        fileName: normalized.fileName,
        mimeType: normalized.mimeType,
      );
      final refreshed = await repo.fetchPaymentSettings();
      state = state.copyWith(
        isUploadingPaymentQr: false,
        paymentSettings: refreshed,
        lastSuccessNotice:
            'Personal UPI QR uploaded to private storage. Save your UPI details and await Administrator verification to activate it.',
      );
      return refreshed;
    } on AppFailure catch (e) {
      state = state.copyWith(
        isUploadingPaymentQr: false,
        paymentSettingsError: e,
      );
      return null;
    } catch (_) {
      state = state.copyWith(
        isUploadingPaymentQr: false,
        paymentSettingsError: const UnknownFailure(),
      );
      return null;
    }
  }

  Future<bool> removePaymentQr() async {
    if (state.isUploadingPaymentQr) return false;
    final repo = ref.read(sellerOperationsRepositoryProvider);
    state = state.copyWith(
      isUploadingPaymentQr: true,
      clearPaymentSettingsError: true,
      clearLastSuccessNotice: true,
    );
    try {
      await repo.removePaymentQr();
      final refreshed = await repo.fetchPaymentSettings();
      state = state.copyWith(
        isUploadingPaymentQr: false,
        paymentSettings: refreshed,
        lastSuccessNotice:
            'Personal UPI QR removed and deactivated. Existing orders keep their historical snapshot.',
      );
      return true;
    } on AppFailure catch (e) {
      state = state.copyWith(
        isUploadingPaymentQr: false,
        paymentSettingsError: e,
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        isUploadingPaymentQr: false,
        paymentSettingsError: const UnknownFailure(),
      );
      return false;
    }
  }

  Future<SellerRecommendationResult?> submitOrderRecommendation({
    required String orderId,
    required String recommendation,
    String note = '',
  }) async {
    if (state.isSubmittingRecommendation) return null;
    final repo = ref.read(sellerOperationsRepositoryProvider);
    state = state.copyWith(
      isSubmittingRecommendation: true,
      clearRecommendationError: true,
      clearLastSuccessNotice: true,
    );
    try {
      final result = await repo.submitOrderRecommendation(
        orderId: orderId,
        recommendation: recommendation,
        note: note.trim(),
      );
      state = state.copyWith(
        isSubmittingRecommendation: false,
        lastRecommendation: result,
        lastSuccessNotice:
            'Advisory recommendation (${result.recommendation}) recorded for ${result.orderNumber}. Final payment verification remains with Admin.',
      );
      return result;
    } on AppFailure catch (e) {
      state = state.copyWith(
        isSubmittingRecommendation: false,
        recommendationError: e,
      );
      return null;
    } catch (_) {
      state = state.copyWith(
        isSubmittingRecommendation: false,
        recommendationError: const UnknownFailure(),
      );
      return null;
    }
  }
}
