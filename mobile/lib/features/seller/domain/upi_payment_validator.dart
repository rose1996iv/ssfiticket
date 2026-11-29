import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import 'seller_models.dart';

/// Result of validating server-authoritative UPI payment configuration for an order.
class UpiPaymentResolution {
  const UpiPaymentResolution._({
    required this.isValid,
    this.upiUri,
    this.parsedUri,
    this.upiId,
    this.payeeName,
    this.unavailableReason,
  });

  factory UpiPaymentResolution.valid({
    required String upiUri,
    required Uri parsedUri,
    required String upiId,
    required String payeeName,
  }) {
    return UpiPaymentResolution._(
      isValid: true,
      upiUri: upiUri,
      parsedUri: parsedUri,
      upiId: upiId,
      payeeName: payeeName,
    );
  }

  factory UpiPaymentResolution.unavailable(String reason) {
    return UpiPaymentResolution._(
      isValid: false,
      unavailableReason: reason,
    );
  }

  final bool isValid;
  final String? upiUri;
  final Uri? parsedUri;
  final String? upiId;
  final String? payeeName;
  final String? unavailableReason;
}

/// Outcome of attempting to launch an external UPI app via Android/iOS intent.
enum UpiLaunchOutcome {
  launched,
  noCompatibleApp,
  invalidUri,
  launchFailed,
}

/// Validates that the server-provided UPI URI and seller configuration are active,
/// complete, and consistent with the backend-authoritative order amount and UPI ID.
/// Never invents or overrides payee/UPI details on the client.
UpiPaymentResolution validateServerUpiPayment({
  required SellerOrderItem order,
  SellerProfileSummary? seller,
}) {
  if (seller != null && !seller.isActive) {
    return UpiPaymentResolution.unavailable(
      'Seller account is inactive. UPI QR and payment links are disabled.',
    );
  }

  final upi = order.upiInstructions;
  final cleanUpiId = upi.upiId?.trim() ?? '';
  final cleanUri = upi.upiUri?.trim() ?? '';
  final cleanPayee = upi.payeeName.trim();

  if (!upi.isQrActive || cleanUpiId.isEmpty) {
    return UpiPaymentResolution.unavailable(
      'Seller UPI QR is not active or configured for this order. Contact an administrator before collecting payment.',
    );
  }

  if (order.totalAmountPaise <= 0 || upi.amountPaise != order.totalAmountPaise) {
    return UpiPaymentResolution.unavailable(
      'Order payment amount could not be verified from server records.',
    );
  }

  if (cleanUri.isEmpty) {
    return UpiPaymentResolution.unavailable(
      'Server-generated UPI payment link is unavailable for this order.',
    );
  }

  final parsed = Uri.tryParse(cleanUri);
  if (parsed == null ||
      parsed.scheme.toLowerCase() != 'upi' ||
      parsed.host.toLowerCase() != 'pay') {
    return UpiPaymentResolution.unavailable(
      'Invalid UPI payment link format received from server.',
    );
  }

  final pa = (parsed.queryParameters['pa'] ?? '').trim();
  if (pa.isEmpty || pa.toLowerCase() != cleanUpiId.toLowerCase()) {
    return UpiPaymentResolution.unavailable(
      'UPI payment link payee ID does not match the verified seller UPI ID.',
    );
  }

  final amRaw = (parsed.queryParameters['am'] ?? '').trim();
  final amValue = double.tryParse(amRaw);
  final expectedAmount = order.totalAmountInr;
  if (amValue == null || (amValue - expectedAmount).abs() > 0.01) {
    return UpiPaymentResolution.unavailable(
      'UPI payment link amount does not match the authoritative order total.',
    );
  }

  final cu = (parsed.queryParameters['cu'] ?? '').trim().toUpperCase();
  if (cu.isNotEmpty && cu != upi.currency.toUpperCase()) {
    return UpiPaymentResolution.unavailable(
      'UPI payment link currency does not match order currency.',
    );
  }

  return UpiPaymentResolution.valid(
    upiUri: cleanUri,
    parsedUri: parsed,
    upiId: cleanUpiId,
    payeeName: cleanPayee.isNotEmpty ? cleanPayee : 'SSFI Seller',
  );
}

/// Injectable launcher for opening external UPI apps cleanly and testably.
abstract interface class UpiAppLauncher {
  Future<UpiLaunchOutcome> launchUpiUri(Uri uri);
}

/// Launches `upi://pay` directly with [LaunchMode.externalApplication] rather than
/// gating on `canLaunchUrl()`, which frequently produces false negatives on
/// Android 11+/MIUI due to package visibility restrictions.
class UrlLauncherUpiAppLauncher implements UpiAppLauncher {
  const UrlLauncherUpiAppLauncher();

  @override
  Future<UpiLaunchOutcome> launchUpiUri(Uri uri) async {
    if (uri.scheme.toLowerCase() != 'upi' || uri.host.toLowerCase() != 'pay') {
      debugPrint('[SSFI][UpiLauncher] rejected invalid scheme=${uri.scheme}');
      return UpiLaunchOutcome.invalidUri;
    }

    try {
      final opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      debugPrint(
        '[SSFI][UpiLauncher] scheme=${uri.scheme} host=${uri.host} opened=$opened',
      );
      return opened
          ? UpiLaunchOutcome.launched
          : UpiLaunchOutcome.noCompatibleApp;
    } on PlatformException catch (e) {
      debugPrint(
        '[SSFI][UpiLauncher] PlatformException code=${e.code} scheme=${uri.scheme}',
      );
      if (e.code == 'ACTIVITY_NOT_FOUND' || e.code == 'NO_ACTIVITY') {
        return UpiLaunchOutcome.noCompatibleApp;
      }
      return UpiLaunchOutcome.launchFailed;
    } catch (e) {
      debugPrint(
        '[SSFI][UpiLauncher] errorType=${e.runtimeType} scheme=${uri.scheme}',
      );
      return UpiLaunchOutcome.launchFailed;
    }
  }
}

final upiAppLauncherProvider = Provider<UpiAppLauncher>(
  (ref) => const UrlLauncherUpiAppLauncher(),
);
