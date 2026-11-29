export const SELLER_PAYMENT_QR_BUCKET = "seller-payment-qrs";
export const MAX_SELLER_PAYMENT_QR_BYTES = 2 * 1024 * 1024; // 2 MiB
export const SELLER_UPI_ID_REGEX = /^[a-zA-Z0-9._-]{2,64}@[a-zA-Z0-9.-]{2,64}$/;
export const SELLER_UPI_ID_MAX_LENGTH = 128;
export const SELLER_ACCOUNT_NAME_MAX_LENGTH = 120;
export const SELLER_PAYMENT_INSTRUCTIONS_MAX_LENGTH = 400;

export const SELLER_QR_MISSING_PREREQS_ERROR =
  "Both a valid UPI ID and an uploaded QR image are required before your payment QR can be active.";
export const SELLER_QR_ADMIN_ACTIVATION_ERROR =
  "Seller QR activation requires Administrator verification. Please upload your QR and UPI details; an SSFI Administrator will activate your account.";

const signatures = {
  "image/jpeg": [[0xff, 0xd8, 0xff]],
  "image/png": [[0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]],
  "image/webp": [[0x52, 0x49, 0x46, 0x46]],
} as const;

export type SellerPaymentQrType = keyof typeof signatures;

export function validateSellerPaymentQr(
  file: File,
  bytes: Uint8Array
): { contentType: SellerPaymentQrType; extension: string } {
  if (!Object.hasOwn(signatures, file.type)) {
    throw new Error("Please upload a valid JPEG, PNG, or WebP image.");
  }

  if (file.size < 1 || file.size > MAX_SELLER_PAYMENT_QR_BYTES) {
    throw new Error("The QR code image must be 2 MB or smaller.");
  }

  const contentType = file.type as SellerPaymentQrType;
  const valid = signatures[contentType].some((signature) =>
    signature.every((value, index) => bytes[index] === value)
  );

  if (!valid || (contentType === "image/webp" && String.fromCharCode(...bytes.slice(8, 12)) !== "WEBP")) {
    throw new Error("The uploaded file content does not match its image format.");
  }

  return {
    contentType,
    extension: contentType === "image/jpeg" ? "jpg" : contentType.split("/")[1],
  };
}

export interface CurrentSellerQrSettings {
  upiId: string | null;
  accountName: string | null;
  paymentInstructions: string | null;
  qrStoragePath: string | null;
  isQrActive: boolean;
}

export interface SellerPaymentSettingsPatchInput {
  upiId?: string;
  accountName?: string;
  paymentInstructions?: string;
  isQrActive?: boolean;
}

export type SellerPaymentSettingsResolution =
  | {
      ok: true;
      upiId: string | null;
      accountName: string | null;
      paymentInstructions: string | null;
      isQrActive: boolean;
    }
  | {
      ok: false;
      status: 400 | 403;
      code: "BAD_REQUEST" | "FORBIDDEN";
      error: string;
    };

/**
 * Shared Seller QR & UPI settings policy enforced identically by Web Server Actions
 * and Mobile API routes:
 *  - Validates UPI ID format, payee name length, and instruction length.
 *  - Allows active sellers to pause/disable their personal QR at any time.
 *  - Requires both a valid UPI ID and an uploaded QR image to keep or activate a QR.
 *  - Blocks seller self-activation (`isQrActive: false -> true`); Administrator
 *    verification via `adminActivateSellerPaymentQr` is required.
 */
export function resolveSellerPaymentSettingsPatch(
  current: CurrentSellerQrSettings,
  patch: SellerPaymentSettingsPatchInput
): SellerPaymentSettingsResolution {
  let nextUpiId = current.upiId;
  if (patch.upiId !== undefined) {
    const trimmed = patch.upiId.trim();
    if (!trimmed) {
      nextUpiId = null;
    } else {
      if (trimmed.length > SELLER_UPI_ID_MAX_LENGTH) {
        return {
          ok: false,
          status: 400,
          code: "BAD_REQUEST",
          error: `UPI ID cannot exceed ${SELLER_UPI_ID_MAX_LENGTH} characters.`,
        };
      }
      if (!SELLER_UPI_ID_REGEX.test(trimmed)) {
        return {
          ok: false,
          status: 400,
          code: "BAD_REQUEST",
          error: "Enter a valid UPI ID format (e.g. name@bank).",
        };
      }
      nextUpiId = trimmed;
    }
  }

  let nextAccountName = current.accountName;
  if (patch.accountName !== undefined) {
    const trimmed = patch.accountName.trim();
    if (trimmed.length > SELLER_ACCOUNT_NAME_MAX_LENGTH) {
      return {
        ok: false,
        status: 400,
        code: "BAD_REQUEST",
        error: `Account holder name cannot exceed ${SELLER_ACCOUNT_NAME_MAX_LENGTH} characters.`,
      };
    }
    nextAccountName = trimmed || null;
  }

  let nextInstructions = current.paymentInstructions;
  if (patch.paymentInstructions !== undefined) {
    const trimmed = patch.paymentInstructions.trim();
    if (trimmed.length > SELLER_PAYMENT_INSTRUCTIONS_MAX_LENGTH) {
      return {
        ok: false,
        status: 400,
        code: "BAD_REQUEST",
        error: `Payment instructions cannot exceed ${SELLER_PAYMENT_INSTRUCTIONS_MAX_LENGTH} characters.`,
      };
    }
    nextInstructions = trimmed || null;
  }

  const hasQrImage = Boolean(current.qrStoragePath);
  const requestedIsQrActive =
    patch.isQrActive !== undefined ? patch.isQrActive : current.isQrActive;

  let targetIsQrActive = current.isQrActive;
  if (patch.isQrActive === false) {
    targetIsQrActive = false;
  } else if (requestedIsQrActive === true) {
    if (!nextUpiId || !hasQrImage) {
      return {
        ok: false,
        status: 400,
        code: "BAD_REQUEST",
        error: SELLER_QR_MISSING_PREREQS_ERROR,
      };
    }
    if (!current.isQrActive) {
      return {
        ok: false,
        status: 403,
        code: "FORBIDDEN",
        error: SELLER_QR_ADMIN_ACTIVATION_ERROR,
      };
    }
    targetIsQrActive = true;
  }

  return {
    ok: true,
    upiId: nextUpiId,
    accountName: nextAccountName,
    paymentInstructions: nextInstructions,
    isQrActive: targetIsQrActive,
  };
}
