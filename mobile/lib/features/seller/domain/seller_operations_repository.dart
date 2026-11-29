import 'dart:typed_data';

import 'seller_models.dart';

abstract interface class SellerOperationsRepository {
  Future<SellerDashboardData> fetchDashboard();

  Future<List<SellerCustomerItem>> lookupCustomers(String query);

  Future<List<SellerOrderItem>> listOrders({
    String status = 'ALL',
    String query = '',
  });

  Future<SellerOrderItem> getOrderDetail(String orderId);

  Future<SellerOrderItem> createOrder({
    required String name,
    required String whatsapp,
    required String email,
    required int quantity,
  });

  Future<SellerScreenshotUploadResult> uploadOrderScreenshot({
    required String orderId,
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
  });

  Future<SellerOrderItem> submitManualUpi({
    required String orderId,
    String utr = '',
    String payerName = '',
    String paymentNote = '',
  });

  Future<SellerPaymentSettings> fetchPaymentSettings();

  Future<SellerPaymentSettings> updatePaymentSettings({
    String? upiId,
    String? accountName,
    String? paymentInstructions,
    bool? isQrActive,
  });

  Future<void> uploadPaymentQr({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
  });

  Future<void> removePaymentQr();

  Future<SellerRecommendationResult> submitOrderRecommendation({
    required String orderId,
    required String recommendation,
    String note = '',
  });
}
