// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../core/design_system/design_system.dart';
import '../domain/seller_models.dart';
import 'seller_operations_controller.dart';

/// Phase 5A — Seller Payment Settings & Personal UPI QR Management View.
/// Allows an authenticated active SELLER to manage their UPI ID, payee name,
/// payment instructions, private UPI QR image (upload/replace/remove), and
/// active QR status. Existing orders preserve their immutable payment snapshot.
class SellerPaymentSettingsView extends StatefulWidget {
  const SellerPaymentSettingsView({
    super.key,
    required this.opsState,
    required this.opsCtrl,
  });

  final SellerOperationsState opsState;
  final SellerOperationsController opsCtrl;

  @override
  State<SellerPaymentSettingsView> createState() =>
      _SellerPaymentSettingsViewState();
}

class _SellerPaymentSettingsViewState extends State<SellerPaymentSettingsView> {
  final _upiIdCtrl = TextEditingController();
  final _accountNameCtrl = TextEditingController();
  final _instructionsCtrl = TextEditingController();
  bool _isQrActive = false;
  String? _hydratedSellerCode;

  @override
  void initState() {
    super.initState();
    _syncFromSettings(widget.opsState.paymentSettings);
  }

  @override
  void didUpdateWidget(covariant SellerPaymentSettingsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.opsState.paymentSettings;
    if (next != null &&
        (oldWidget.opsState.paymentSettings != next ||
            _hydratedSellerCode != next.sellerCode)) {
      _syncFromSettings(next);
    }
  }

  void _syncFromSettings(SellerPaymentSettings? settings) {
    if (settings == null) return;
    _hydratedSellerCode = settings.sellerCode;
    _upiIdCtrl.text = settings.upiId ?? '';
    _accountNameCtrl.text = settings.accountName ?? '';
    _instructionsCtrl.text = settings.paymentInstructions ?? '';
    _isQrActive = settings.isQrActive;
  }

  @override
  void dispose() {
    _upiIdCtrl.dispose();
    _accountNameCtrl.dispose();
    _instructionsCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final opsState = widget.opsState;
    final opsCtrl = widget.opsCtrl;
    final settings = opsState.paymentSettings;
    final semantic = AppSemanticColors.of(context);

    if (opsState.isLoadingPaymentSettings && settings == null) {
      return const LoadingSkeleton(cardCount: 3, height: 100);
    }

    return Column(
      key: const Key('seller_payment_settings_view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(
          title: 'Personal UPI & QR Payment Settings',
          subtitle:
              'Configure your personal UPI handle and private QR code for new manual sales',
        ),
        const SizedBox(height: AppSpacing.sm),
        const NoticeBanner(
          tone: StatusTone.accent,
          message:
              'Updating your UPI details or QR only affects future orders. Previously created orders retain their immutable payment snapshot.',
        ),
        if (opsState.paymentSettingsError != null) ...[
          const SizedBox(height: AppSpacing.sm),
          NoticeBanner(
            tone: StatusTone.error,
            message: opsState.paymentSettingsError!.message,
          ),
        ],
        const SizedBox(height: AppSpacing.md),

        // Private QR Preview & Upload / Replace / Remove Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Private Seller UPI QR Code',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    StatusBadge(
                      label: (settings?.hasQrImage ?? false)
                          ? ((settings?.isQrActive ?? false)
                              ? 'QR ACTIVE'
                              : 'QR PENDING APPROVAL')
                          : 'NO QR UPLOADED',
                      tone: (settings?.isQrActive ?? false)
                          ? StatusTone.success
                          : StatusTone.warning,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Stored privately in Supabase Storage (JPEG, PNG, or WebP, max 2 MB). Preview uses a short-lived signed URL.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: AppSpacing.md),
                if (opsState.stagedPaymentQr != null) ...[
                  Container(
                    key: const Key('seller_settings_staged_qr_box'),
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    decoration: BoxDecoration(
                      color: semantic.surfaceSubtle,
                      borderRadius: BorderRadius.circular(AppRadii.md),
                      border: Border.all(color: semantic.borderSubtle),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(AppRadii.sm),
                            child: Image.memory(
                              opsState.stagedPaymentQr!.bytes,
                              key: const Key('seller_settings_staged_qr_preview'),
                              height: 180,
                              width: 180,
                              fit: BoxFit.contain,
                              errorBuilder: (_, _, _) => const SizedBox(
                                height: 120,
                                width: 120,
                                child: Center(
                                  child: Icon(Icons.qr_code_2_outlined, size: 48),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'Preview before upload • ${(opsState.stagedPaymentQr!.bytes.length / 1024).toStringAsFixed(0)} KB (${opsState.stagedPaymentQr!.mimeType})',
                          style: Theme.of(context).textTheme.bodySmall,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Wrap(
                          spacing: AppSpacing.xs,
                          runSpacing: AppSpacing.xs,
                          alignment: WrapAlignment.center,
                          children: [
                            FilledButton.icon(
                              key: const Key(
                                'seller_settings_confirm_upload_qr_button',
                              ),
                              onPressed: opsState.isUploadingPaymentQr
                                  ? null
                                  : opsCtrl.confirmUploadStagedPaymentQr,
                              icon: const Icon(Icons.cloud_upload_outlined),
                              label: Text(
                                opsState.isUploadingPaymentQr
                                    ? 'Uploading QR...'
                                    : 'Confirm & Upload QR',
                              ),
                            ),
                            OutlinedButton(
                              onPressed: opsState.isUploadingPaymentQr
                                  ? null
                                  : opsCtrl.pickPaymentQrForPreview,
                              child: const Text('Choose Different'),
                            ),
                            TextButton(
                              onPressed: opsState.isUploadingPaymentQr
                                  ? null
                                  : opsCtrl.clearStagedPaymentQr,
                              child: const Text('Discard'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ] else if (settings?.hasQrImage == true &&
                    settings?.qrPreviewUrl != null)
                  Center(
                    child: Container(
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(AppRadii.md),
                        border: Border.all(color: semantic.borderSubtle),
                      ),
                      child: Image.network(
                        settings!.qrPreviewUrl!,
                        key: const Key('seller_settings_qr_preview'),
                        height: 180,
                        width: 180,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const SizedBox(
                          height: 120,
                          width: 120,
                          child: Center(
                            child: Icon(Icons.qr_code_2_outlined, size: 48),
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    decoration: BoxDecoration(
                      color: semantic.surfaceSubtle,
                      borderRadius: BorderRadius.circular(AppRadii.md),
                      border: Border.all(color: semantic.borderSubtle),
                    ),
                    child: const Column(
                      children: [
                        Icon(Icons.qr_code_2_outlined, size: 44),
                        SizedBox(height: AppSpacing.xs),
                        Text('No UPI QR image uploaded yet.'),
                      ],
                    ),
                  ),
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    FilledButton.tonalIcon(
                      key: const Key('seller_settings_upload_qr_button'),
                      onPressed: opsState.isUploadingPaymentQr
                          ? null
                          : opsCtrl.pickPaymentQrForPreview,
                      icon: const Icon(Icons.upload_outlined),
                      label: Text(
                        opsState.isUploadingPaymentQr
                            ? 'Uploading QR...'
                            : (settings?.hasQrImage == true
                                ? 'Replace UPI QR'
                                : 'Select UPI QR Image'),
                      ),
                    ),
                    if (settings?.hasQrImage == true)
                      OutlinedButton.icon(
                        key: const Key('seller_settings_remove_qr_button'),
                        onPressed: opsState.isUploadingPaymentQr
                            ? null
                            : () async {
                                final ok = await ConfirmationDialog.show(
                                  context,
                                  title: 'Remove Personal UPI QR',
                                  message:
                                      'Remove your uploaded UPI QR image and deactivate QR display for new orders? Existing orders are not affected.',
                                  confirmLabel: 'Remove QR',
                                  isDestructive: true,
                                );
                                if (ok) {
                                  await opsCtrl.removePaymentQr();
                                }
                              },
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Remove QR'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // UPI Metadata Form Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'UPI Account Details',
                  style: Theme.of(context)
                      .textTheme
                      .titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  key: const Key('seller_settings_upi_id_field'),
                  controller: _upiIdCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Personal UPI ID',
                    hintText: 'e.g. seller.name@okaxis',
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  key: const Key('seller_settings_account_name_field'),
                  controller: _accountNameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Payee / Account Holder Name',
                    hintText: 'Name shown to customers on UPI apps',
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  key: const Key('seller_settings_instructions_field'),
                  controller: _instructionsCtrl,
                  maxLines: 3,
                  maxLength: 400,
                  decoration: const InputDecoration(
                    labelText: 'Payment Instructions (optional)',
                    hintText: 'e.g. Pay exact order amount and share screenshot',
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                SwitchListTile(
                  key: const Key('seller_settings_qr_active_switch'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Personal UPI QR Active for New Orders'),
                  subtitle: Text(
                    (settings?.isQrActive ?? false)
                        ? 'Approved by an Administrator. Toggle off to pause using this QR on new orders.'
                        : (settings?.hasQrImage ?? false)
                            ? 'Pending Administrator verification and activation. Once approved by an Admin, you may pause it here.'
                            : 'Upload your QR image and save your UPI ID to request Administrator activation.',
                  ),
                  value: (settings?.isQrActive ?? false) ? _isQrActive : false,
                  onChanged: opsState.isSavingPaymentSettings ||
                          !(settings?.isQrActive ?? false)
                      ? null
                      : (val) => setState(() => _isQrActive = val),
                ),
                const SizedBox(height: AppSpacing.sm),
                AppPrimaryButton(
                  key: const Key('seller_settings_save_button'),
                  isLoading: opsState.isSavingPaymentSettings,
                  label: opsState.isSavingPaymentSettings
                      ? 'Saving Payment Settings...'
                      : 'Save Payment Settings',
                  onPressed: opsState.isSavingPaymentSettings
                      ? null
                      : () async {
                          await opsCtrl.savePaymentSettings(
                            upiId: _upiIdCtrl.text.trim(),
                            accountName: _accountNameCtrl.text.trim(),
                            paymentInstructions: _instructionsCtrl.text.trim(),
                            isQrActive: _isQrActive,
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
}
