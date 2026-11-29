import '../../super_admin/domain/super_admin_models.dart';
import 'admin_models.dart';

abstract interface class AdminOperationsRepository {
  Future<AdminCollectionSummary> fetchCollectionSummary();

  Future<List<AdminPaymentQueueItem>> listPayments({
    String status = 'SUBMITTED',
    String query = '',
    String? sellerId,
  });

  Future<AdminPaymentQueueItem> getPaymentDetail(String paymentId);

  Future<AdminPaymentDecisionResult> verifyPaymentAndIssueTickets(
    String paymentId,
  );

  Future<AdminPaymentDecisionResult> rejectPayment({
    required String paymentId,
    required String reason,
  });

  Future<AdminLookupResults> lookupDirectory({
    required String query,
    String type = 'ALL',
  });

  Future<List<MobileAuditEventItem>> listAuditLogs() =>
      Future.value(const <MobileAuditEventItem>[]);

  Future<AdminDeliveriesData> fetchDeliveries({
    String status = 'ALL',
    int limit = 40,
  }) =>
      Future.value(const AdminDeliveriesData());

  Future<AdminDeliveryRetryResult> retryDelivery(String deliveryId) =>
      Future.error(UnimplementedError('retryDelivery not implemented'));

  Future<AdminPaymentScreenshotPreview> getPaymentScreenshotPreview(
    String paymentId,
  ) =>
      Future.error(
        UnimplementedError('getPaymentScreenshotPreview not implemented'),
      );

  Future<AdminOrderResendEmailResult> resendOrderTicketEmail(String orderId) =>
      Future.error(
        UnimplementedError('resendOrderTicketEmail not implemented'),
      );

  Future<AdminOrderWhatsAppDelivery> prepareOrderWhatsAppDelivery(
    String orderId,
  ) =>
      Future.error(
        UnimplementedError('prepareOrderWhatsAppDelivery not implemented'),
      );
}
