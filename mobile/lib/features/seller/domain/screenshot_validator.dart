import 'dart:typed_data';

import '../../../core/errors/app_failure.dart';
import 'seller_models.dart';

const int kMaxPaymentScreenshotBytes = 2 * 1024 * 1024;

/// Verified image format derived strictly from binary magic-byte inspection.
class VerifiedImageFormat {
  const VerifiedImageFormat({
    required this.mimeType,
    required this.canonicalExtension,
    required this.canonicalFileName,
    required this.displayLabel,
  });

  final String mimeType;
  final String canonicalExtension;
  final String canonicalFileName;
  final String displayLabel;
}

/// Detects ISO BMFF HEIC/HEIF container headers (`....ftypheic`, `ftypheix`, `ftypmif1`).
bool isHeicOrHeifBytes(Uint8List bytes) {
  if (bytes.length < 12) return false;
  // "ftyp" at offset 4..7
  if (bytes[4] != 0x66 ||
      bytes[5] != 0x74 ||
      bytes[6] != 0x79 ||
      bytes[7] != 0x70) {
    return false;
  }
  final brand = String.fromCharCodes(bytes.sublist(8, 12)).toLowerCase();
  return brand == 'heic' ||
      brand == 'heix' ||
      brand == 'hevc' ||
      brand == 'hevx' ||
      brand == 'mif1' ||
      brand == 'msf1';
}

/// Inspects binary magic bytes to determine the true image format.
/// Never trusts client-provided filename extensions or picker MIME strings alone.
VerifiedImageFormat? inspectImageMagicBytes(Uint8List bytes) {
  // JPEG: FF D8 FF
  if (bytes.length >= 3 &&
      bytes[0] == 0xFF &&
      bytes[1] == 0xD8 &&
      bytes[2] == 0xFF) {
    return const VerifiedImageFormat(
      mimeType: 'image/jpeg',
      canonicalExtension: 'jpg',
      canonicalFileName: 'payment-proof.jpg',
      displayLabel: 'JPEG',
    );
  }

  // PNG: 89 50 4E 47 0D 0A 1A 0A
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47 &&
      bytes[4] == 0x0D &&
      bytes[5] == 0x0A &&
      bytes[6] == 0x1A &&
      bytes[7] == 0x0A) {
    return const VerifiedImageFormat(
      mimeType: 'image/png',
      canonicalExtension: 'png',
      canonicalFileName: 'payment-proof.png',
      displayLabel: 'PNG',
    );
  }

  // WebP: "RIFF" .... "WEBP"
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return const VerifiedImageFormat(
      mimeType: 'image/webp',
      canonicalExtension: 'webp',
      canonicalFileName: 'payment-proof.webp',
      displayLabel: 'WebP',
    );
  }

  return null;
}

/// Validates screenshot size and binary magic bytes, returning a normalized
/// [SelectedScreenshotFile] whose extension and MIME type are guaranteed to match
/// the verified image content without exposing local device paths.
SelectedScreenshotFile validateAndNormalizeScreenshot(
  Uint8List bytes, {
  String? claimedMimeType,
}) {
  if (bytes.isEmpty) {
    throw const ValidationFailure(
      'Selected screenshot file is empty. Please choose a valid image.',
    );
  }
  if (bytes.length > kMaxPaymentScreenshotBytes) {
    throw const ValidationFailure(
      'The payment screenshot must be 2 MB or smaller.',
    );
  }

  if (isHeicOrHeifBytes(bytes)) {
    throw const ValidationFailure(
      'HEIC/HEIF images are not supported. Please select a JPEG, PNG, or WebP screenshot.',
    );
  }

  final verified = inspectImageMagicBytes(bytes);
  if (verified == null) {
    throw const ValidationFailure(
      'Unsupported or corrupted image file. Please select a valid JPEG, PNG, or WebP screenshot.',
    );
  }

  // Reject explicit non-image claimed MIME types (e.g. image/svg+xml, text/html)
  if (claimedMimeType != null && claimedMimeType.trim().isNotEmpty) {
    final normalizedClaim = claimedMimeType.trim().toLowerCase();
    const allowedClaims = {'image/jpeg', 'image/jpg', 'image/png', 'image/webp'};
    if (!allowedClaims.contains(normalizedClaim)) {
      throw const ValidationFailure(
        'Upload a JPEG, PNG, or WebP payment screenshot.',
      );
    }
  }

  return SelectedScreenshotFile(
    bytes: bytes,
    fileName: verified.canonicalFileName,
    mimeType: verified.mimeType,
  );
}
