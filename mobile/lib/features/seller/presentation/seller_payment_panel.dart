// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/design_system/design_system.dart';
import '../domain/seller_models.dart';
import '../domain/upi_payment_validator.dart';
import 'seller_operations_controller.dart';

/// Dedicated Seller Payment Panel displayed after creating or selecting an order.
/// Renders the server-verified UPI QR code, Open UPI App action, copyable UPI ID
/// and payment link, screenshot preview upload, and screenshot-only proof submission.
class SellerPaymentPanel extends ConsumerStatefulWidget {
  const SellerPaymentPanel({
    super.key,
    required this.order,
    required this.opsState,
    required this.opsCtrl,
    required this.payerNameCtrl,
    required this.paymentNoteCtrl,
    this.seller,
  });

  final SellerOrderItem order;
  final SellerProfileSummary? seller;
  final SellerOperationsState opsState;
  final SellerOperationsController opsCtrl;
  final TextEditingController payerNameCtrl;
  final TextEditingController paymentNoteCtrl;

  @override
  ConsumerState<SellerPaymentPanel> createState() => _SellerPaymentPanelState();
}

class _SellerPaymentPanelState extends ConsumerState<SellerPaymentPanel> {
  String? _upiLaunchNotice;
  StatusTone _upiLaunchTone = StatusTone.accent;
  final _recommendationNoteCtrl = TextEditingController();
  String _selectedRecommendation = 'RECOMMENDED_APPROVAL';

  @override
  void dispose() {
    _recommendationNoteCtrl.dispose();
    super.dispose();
  }

  Future<void> _copyToClipboard(String text, String label) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label copied to clipboard.'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _openUpiApp(Uri uri) async {
    final launcher = ref.read(upiAppLauncherProvider);
    final outcome = await launcher.launchUpiUri(uri);
    if (!mounted) return;
    setState(() {
      switch (outcome) {
        case UpiLaunchOutcome.launched:
          _upiLaunchTone = StatusTone.accent;
          _upiLaunchNotice =
              'UPI app opened. Once the customer completes payment, upload the payment confirmation screenshot below.';
        case UpiLaunchOutcome.noCompatibleApp:
          _upiLaunchTone = StatusTone.warning;
          _upiLaunchNotice =
              'No compatible UPI app was found on this device. Scan the QR code from another phone or copy the UPI ID / payment link.';
        case UpiLaunchOutcome.invalidUri:
          _upiLaunchTone = StatusTone.error;
          _upiLaunchNotice =
              'Invalid UPI payment link format. Use the QR code or contact an administrator.';
        case UpiLaunchOutcome.launchFailed:
          _upiLaunchTone = StatusTone.warning;
          _upiLaunchNotice =
              'Could not open the UPI app automatically. Scan the QR code or copy the UPI ID / payment link instead.';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final upi = order.upiInstructions;
    final opsState = widget.opsState;
    final opsCtrl = widget.opsCtrl;
    final semantic = AppSemanticColors.of(context);
    final resolution = validateServerUpiPayment(
      order: order,
      seller: widget.seller,
    );
    final staged = opsState.stagedScreenshot;
    final stagedFormat =
        staged != null ? inspectImageMagicBytes(staged.bytes) : null;
    final hasAnyScreenshot = staged != null || order.payment.hasScreenshot;

    return Card(
      key: const Key('seller_payment_panel'),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header row: Order number + status + close
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Order ${order.orderNumber}',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${order.customerFullName} • ${order.quantity} ticket(s)',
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
                IconButton(
                  tooltip: 'Close order detail',
                  onPressed: () => opsCtrl.selectOrder(null),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),

            // Authoritative amount & payment status bar
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: AppSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: semantic.surfaceSubtle,
                borderRadius: BorderRadius.circular(AppRadii.md),
                border: Border.all(color: semantic.borderSubtle),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Amount Due',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                        Text(
                          '₹${order.totalAmountInr.toStringAsFixed(2)} ${upi.currency}',
                          key: const Key('seller_payment_amount_text'),
                          style: AppTypography.kpiValue(context),
                        ),
                      ],
                    ),
                  ),
                  StatusBadge(
                    label: 'Payment: ${order.payment.status}',
                    tone: switch (order.payment.status) {
                      'VERIFIED' => StatusTone.success,
                      'SUBMITTED' => StatusTone.accent,
                      'FAILED' || 'REJECTED' => StatusTone.error,
                      _ => StatusTone.warning,
                    },
                  ),
                ],
              ),
            ),

            // UPI QR & Payment Link section (shown BEFORE proof upload)
            if (order.isAwaitingPayment) ...[
              const SizedBox(height: AppSpacing.sm),
              if (resolution.isValid)
                _buildUpiQrSection(context, resolution, upi)
              else
                NoticeBanner(
                  key: const Key('seller_upi_unavailable_banner'),
                  tone: StatusTone.warning,
                  message: resolution.unavailableReason ??
                      'Seller UPI QR is unavailable.',
                ),
            ],

            if (_upiLaunchNotice != null) ...[
              const SizedBox(height: AppSpacing.xs),
              NoticeBanner(
                key: const Key('seller_upi_launch_notice'),
                tone: _upiLaunchTone,
                message: _upiLaunchNotice!,
              ),
            ],

            if (order.payment.rejectionReason != null) ...[
              const SizedBox(height: AppSpacing.xs),
              NoticeBanner(
                tone: StatusTone.error,
                message: 'Rejection Note: ${order.payment.rejectionReason}',
              ),
            ],

            if (order.isPaymentSubmitted) ...[
              const SizedBox(height: AppSpacing.xs),
              const NoticeBanner(
                tone: StatusTone.accent,
                message:
                    'Payment proof submitted. Awaiting manual admin verification before tickets are issued.',
              ),
              const SizedBox(height: AppSpacing.sm),
              Container(
                key: const Key('seller_recommendation_section'),
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: semantic.surfaceSubtle,
                  borderRadius: BorderRadius.circular(AppRadii.md),
                  border: Border.all(color: semantic.borderSubtle),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Seller Advisory Recommendation',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        const StatusBadge(
                          label: 'Advisory Only',
                          tone: StatusTone.neutral,
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      'Help the reviewing Admin confirm whether payment reached your UPI account. Sellers cannot approve payments or issue tickets.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        ChoiceChip(
                          key: const Key('seller_rec_approval_chip'),
                          label: const Text('Recommend Approval'),
                          selected:
                              _selectedRecommendation == 'RECOMMENDED_APPROVAL',
                          onSelected: (_) => setState(
                            () => _selectedRecommendation =
                                'RECOMMENDED_APPROVAL',
                          ),
                        ),
                        ChoiceChip(
                          key: const Key('seller_rec_discrepancy_chip'),
                          label: const Text('Flag Discrepancy'),
                          selected:
                              _selectedRecommendation == 'FLAGGED_DISCREPANCY',
                          onSelected: (_) => setState(
                            () =>
                                _selectedRecommendation = 'FLAGGED_DISCREPANCY',
                          ),
                        ),
                        ChoiceChip(
                          key: const Key('seller_rec_rejection_chip'),
                          label: const Text('Recommend Rejection'),
                          selected: _selectedRecommendation ==
                              'RECOMMENDED_REJECTION',
                          onSelected: (_) => setState(
                            () => _selectedRecommendation =
                                'RECOMMENDED_REJECTION',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    TextField(
                      key: const Key('seller_recommendation_note_field'),
                      controller: _recommendationNoteCtrl,
                      maxLines: 2,
                      maxLength: 300,
                      decoration: const InputDecoration(
                        labelText: 'Advisory Note for Admin (optional)',
                        hintText: 'e.g. Confirmed ₹500 credit in bank SMS',
                        isDense: true,
                        counterText: '',
                      ),
                    ),
                    if (opsState.recommendationError != null) ...[
                      const SizedBox(height: AppSpacing.xs),
                      NoticeBanner(
                        tone: StatusTone.error,
                        message: opsState.recommendationError!.message,
                      ),
                    ],
                    const SizedBox(height: AppSpacing.xs),
                    FilledButton.tonalIcon(
                      key: const Key('seller_submit_recommendation_button'),
                      onPressed: opsState.isSubmittingRecommendation
                          ? null
                          : () async {
                              await opsCtrl.submitOrderRecommendation(
                                orderId: order.id,
                                recommendation: _selectedRecommendation,
                                note: _recommendationNoteCtrl.text,
                              );
                            },
                      icon: const Icon(Icons.rate_review_outlined),
                      label: Text(
                        opsState.isSubmittingRecommendation
                            ? 'Submitting Advisory...'
                            : 'Submit Advisory Recommendation',
                      ),
                    ),
                  ],
                ),
              ),
            ],

            if (order.tickets.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Issued Tickets (${order.tickets.length}): '
                '${order.tickets.map((t) => t.ticketNumber).join(', ')}',
                style: TextStyle(
                  color: semantic.success,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],

            // Screenshot upload & proof submission (UTR omitted)
            if (order.isAwaitingPayment) ...[
              const Divider(height: AppSpacing.lg),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Payment Confirmation Screenshot',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  const StatusBadge(
                    label: 'Required',
                    tone: StatusTone.accent,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xxs),
              Text(
                order.payment.hasScreenshot && staged == null
                    ? 'Screenshot already uploaded securely to private storage. You may replace it or submit proof below.'
                    : 'Upload a JPEG, PNG, or WebP payment confirmation screenshot (max 2 MB) after customer pays.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.xs),
              if (opsState.screenshotUploadError != null) ...[
                NoticeBanner(
                  tone: StatusTone.error,
                  message: opsState.screenshotUploadError!.message,
                ),
                const SizedBox(height: AppSpacing.xs),
              ],
              if (staged != null) ...[
                Container(
                  padding: const EdgeInsets.all(AppSpacing.xs),
                  decoration: BoxDecoration(
                    color: semantic.surfaceSubtle,
                    borderRadius: BorderRadius.circular(AppRadii.md),
                    border: Border.all(color: semantic.borderSubtle),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadii.sm),
                        child: Image.memory(
                          staged.bytes,
                          key: const Key('seller_screenshot_preview_image'),
                          height: 150,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => const SizedBox(
                            height: 64,
                            child: Center(
                              child: Icon(Icons.image_outlined, size: 32),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Row(
                        children: [
                          StatusBadge(
                            label:
                                '${stagedFormat?.displayLabel ?? 'IMAGE'} • ${(staged.bytes.length / 1024).toStringAsFixed(0)} KB',
                            tone: StatusTone.success,
                          ),
                          const Spacer(),
                          TextButton(
                            key: const Key('seller_replace_staged_button'),
                            onPressed: (opsState.isUploadingScreenshot ||
                                    opsState.isSubmittingUpi)
                                ? null
                                : opsCtrl.pickScreenshotForPreview,
                            child: const Text('Replace'),
                          ),
                          TextButton(
                            key: const Key('seller_remove_staged_button'),
                            onPressed: (opsState.isUploadingScreenshot ||
                                    opsState.isSubmittingUpi)
                                ? null
                                : opsCtrl.clearStagedScreenshot,
                            child: const Text('Remove'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ] else
                OutlinedButton.icon(
                  key: const Key('seller_upload_screenshot_button'),
                  onPressed: (opsState.isUploadingScreenshot ||
                          opsState.isSubmittingUpi)
                      ? null
                      : opsCtrl.pickScreenshotForPreview,
                  icon: Icon(
                    order.payment.hasScreenshot
                        ? Icons.check_circle_outline
                        : Icons.upload_file_outlined,
                  ),
                  label: Text(
                    opsState.isUploadingScreenshot
                        ? 'Uploading Screenshot...'
                        : (order.payment.hasScreenshot
                            ? 'Replace Payment Screenshot'
                            : 'Select Payment Screenshot (Required)'),
                  ),
                ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Optional Payment Details',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: AppSpacing.xs),
              TextField(
                key: const Key('seller_upi_payer_field'),
                controller: widget.payerNameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Payer Account Holder Name (optional)',
                  isDense: true,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              TextField(
                key: const Key('seller_payment_note_field'),
                controller: widget.paymentNoteCtrl,
                maxLines: 2,
                maxLength: 300,
                decoration: const InputDecoration(
                  labelText: 'Payment Note (optional)',
                  hintText: 'Any helpful note for admin verification',
                  isDense: true,
                  counterText: '',
                ),
              ),
              if (opsState.upiSubmissionError != null) ...[
                const SizedBox(height: AppSpacing.xs),
                NoticeBanner(
                  tone: StatusTone.error,
                  message: opsState.upiSubmissionError!.message,
                ),
              ],
              const SizedBox(height: AppSpacing.sm),
              AppPrimaryButton(
                key: const Key('seller_submit_upi_button'),
                isLoading:
                    opsState.isSubmittingUpi || opsState.isUploadingScreenshot,
                label: opsState.isUploadingScreenshot
                    ? 'Uploading Screenshot...'
                    : (opsState.isSubmittingUpi
                        ? 'Submitting Payment Proof...'
                        : 'Submit Payment Proof for Verification'),
                onPressed: (opsState.isSubmittingUpi ||
                        opsState.isUploadingScreenshot)
                    ? null
                    : () async {
                        await opsCtrl.submitPaymentProof(
                          orderId: order.id,
                          payerName: widget.payerNameCtrl.text,
                          paymentNote: widget.paymentNoteCtrl.text,
                        );
                      },
              ),
              if (!hasAnyScreenshot) ...[
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  'Admin manually verifies your screenshot before tickets are issued.',
                  style: Theme.of(context).textTheme.labelSmall,
                  textAlign: TextAlign.center,
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildUpiQrSection(
    BuildContext context,
    UpiPaymentResolution resolution,
    SellerUpiInstructions upi,
  ) {
    final semantic = AppSemanticColors.of(context);

    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: semantic.surfaceSubtle,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: semantic.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Scan & Pay via UPI',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              const StatusBadge(
                label: 'Verified Seller QR',
                tone: StatusTone.success,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Center(
            child: Semantics(
              label:
                  'UPI QR code for ${resolution.payeeName}, UPI ID ${resolution.upiId}',
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(AppRadii.md),
                  border: Border.all(color: semantic.borderSubtle),
                ),
                child: QrImageView(
                  key: const Key('seller_upi_qr_view'),
                  data: resolution.upiUri!,
                  version: QrVersions.auto,
                  size: 184,
                  backgroundColor: Colors.white,
                  eyeStyle: const QrEyeStyle(
                    eyeShape: QrEyeShape.square,
                    color: Color(0xFF0A1628),
                  ),
                  dataModuleStyle: const QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.square,
                    color: Color(0xFF0A1628),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Payee: ${resolution.payeeName}',
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(fontWeight: FontWeight.w700),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 2),
          Text(
            'UPI ID: ${resolution.upiId}',
            key: const Key('seller_upi_id_text'),
            style: Theme.of(context).textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
          if (upi.paymentInstructions != null &&
              upi.paymentInstructions!.trim().isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              upi.paymentInstructions!.trim(),
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          FilledButton.tonalIcon(
            key: const Key('seller_open_upi_app_button'),
            onPressed: () => _openUpiApp(resolution.parsedUri!),
            icon: const Icon(Icons.open_in_new),
            label: const Text('Open UPI App'),
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            alignment: WrapAlignment.center,
            children: [
              OutlinedButton.icon(
                key: const Key('seller_copy_upi_id_button'),
                onPressed: () => _copyToClipboard(resolution.upiId!, 'UPI ID'),
                icon: const Icon(Icons.copy, size: AppIconSizes.sm),
                label: const Text('Copy UPI ID'),
              ),
              OutlinedButton.icon(
                key: const Key('seller_copy_upi_uri_button'),
                onPressed: () =>
                    _copyToClipboard(resolution.upiUri!, 'UPI payment link'),
                icon: const Icon(Icons.link, size: AppIconSizes.sm),
                label: const Text('Copy Payment Link'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
