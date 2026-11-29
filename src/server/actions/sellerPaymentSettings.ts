"use server";

import { revalidatePath } from "next/cache";
import { requireRole } from "@/lib/auth/server";
import { createSupabaseAdminClient } from "@/lib/supabase/admin";
import {
  resolveSellerPaymentSettingsPatch,
  SELLER_PAYMENT_QR_BUCKET,
  validateSellerPaymentQr,
} from "@/lib/payment/sellerQr";

async function getAuthenticatedSeller() {
  const user = await requireRole("SELLER");
  const admin = createSupabaseAdminClient();
  const { data: seller, error } = await admin
    .from("sellers")
    .select("id, profile_id, display_name, seller_code, is_active, qr_storage_path, qr_content_type, upi_id, account_name, payment_instructions, is_qr_active")
    .eq("profile_id", user.id)
    .maybeSingle();

  if (error || !seller) {
    throw new Error("Unable to identify seller profile.");
  }

  if (!seller.is_active) {
    throw new Error("Your seller account is currently deactivated.");
  }

  return { admin, seller, user };
}

/**
 * Uploads or replaces the seller's payment QR code.
 * New or replaced QR images always set `is_qr_active: false` and require
 * Administrator verification (`adminActivateSellerPaymentQr`) before activation.
 */
export async function uploadSellerPaymentQr(
  formData: FormData
): Promise<{ success: boolean; error?: string; storagePath?: string }> {
  try {
    const { admin, seller, user } = await getAuthenticatedSeller();
    const file = formData.get("qrFile");

    if (!(file instanceof File)) {
      return { success: false, error: "Please choose a QR image file to upload." };
    }

    const { data: bucketInfo, error: bucketErr } = await admin.storage.getBucket(
      SELLER_PAYMENT_QR_BUCKET
    );
    if (bucketErr || !bucketInfo || bucketInfo.public === true) {
      return { success: false, error: "Private QR storage security check failed." };
    }

    const bytes = new Uint8Array(await file.arrayBuffer());
    const { contentType, extension } = validateSellerPaymentQr(file, bytes);

    const oldPath = seller.qr_storage_path;
    const newPath = `seller-${seller.id}/${crypto.randomUUID()}.${extension}`;

    // Upload to private seller-payment-qrs bucket
    const { error: uploadError } = await admin.storage
      .from(SELLER_PAYMENT_QR_BUCKET)
      .upload(newPath, bytes, { contentType, upsert: true });

    if (uploadError) {
      throw new Error("Unable to store QR image. Please try again.");
    }

    // Update seller record — new or replacement QR requires Administrator activation
    const { error: dbError } = await admin
      .from("sellers")
      .update({
        qr_storage_path: newPath,
        qr_content_type: contentType,
        qr_updated_at: new Date().toISOString(),
        is_qr_active: false, // Uploaded/replaced QR requires Admin activation before accepting orders
      })
      .eq("id", seller.id);

    if (dbError) {
      // Cleanup uploaded file on DB update failure
      await admin.storage.from(SELLER_PAYMENT_QR_BUCKET).remove([newPath]);
      throw new Error("Unable to save QR details to your profile.");
    }

    // Remove old QR image if replacing
    if (oldPath && oldPath !== newPath) {
      await admin.storage.from(SELLER_PAYMENT_QR_BUCKET).remove([oldPath]);
    }

    await admin.from("audit_logs").insert({
      actor_user_id: user.id,
      action: "SELLER_PAYMENT_QR_UPLOADED",
      entity_type: "seller",
      entity_id: seller.id,
      metadata: {
        actor_role: "SELLER",
        seller_id: seller.id,
        seller_code: seller.seller_code,
        reason: oldPath
          ? "Seller replaced personal payment QR image (awaiting Admin activation)"
          : "Seller uploaded personal payment QR image (awaiting Admin activation)",
        old_value: {
          qr_storage_key: oldPath || null,
          is_qr_active: seller.is_qr_active,
        },
        new_value: {
          qr_storage_key: newPath,
          qr_content_type: contentType,
          is_qr_active: false,
        },
      },
    });

    revalidatePath("/seller/payment-settings");
    revalidatePath("/seller");
    revalidatePath("/admin/sellers");
    revalidatePath("/admin/audit-logs");

    return { success: true, storagePath: newPath };
  } catch (err) {
    return {
      success: false,
      error: err instanceof Error ? err.message : "QR upload failed. Please try again.",
    };
  }
}

/**
 * Removes the authenticated seller's personal payment QR code and disables QR acceptance.
 */
export async function removeSellerPaymentQr(): Promise<{
  success: boolean;
  error?: string;
}> {
  try {
    const { admin, seller, user } = await getAuthenticatedSeller();
    const existingPath = seller.qr_storage_path;

    const { error: dbError } = await admin
      .from("sellers")
      .update({
        qr_storage_path: null,
        qr_content_type: null,
        is_qr_active: false,
        updated_at: new Date().toISOString(),
      })
      .eq("id", seller.id);

    if (dbError) {
      throw new Error("Unable to remove QR details from your profile.");
    }

    if (existingPath) {
      await admin.storage.from(SELLER_PAYMENT_QR_BUCKET).remove([existingPath]);
    }

    await admin.from("audit_logs").insert({
      actor_user_id: user.id,
      action: "SELLER_PAYMENT_QR_REMOVED",
      entity_type: "seller",
      entity_id: seller.id,
      metadata: {
        actor_role: "SELLER",
        seller_id: seller.id,
        seller_code: seller.seller_code,
        reason: "Seller removed personal payment QR image",
        old_value: {
          qr_storage_key: existingPath || null,
          is_qr_active: seller.is_qr_active,
        },
        new_value: {
          qr_storage_key: null,
          is_qr_active: false,
        },
      },
    });

    revalidatePath("/seller/payment-settings");
    revalidatePath("/seller");
    revalidatePath("/admin/sellers");
    revalidatePath("/admin/audit-logs");

    return { success: true };
  } catch (err) {
    return {
      success: false,
      error: err instanceof Error ? err.message : "Failed to remove payment QR.",
    };
  }
}

/**
 * Updates text-based payment details and activation toggle using the shared
 * Seller QR policy (`resolveSellerPaymentSettingsPatch`).
 * Sellers can voluntarily pause/deactivate their QR, but activating/approving
 * a QR requires Administrator verification.
 */
export async function updateSellerPaymentDetails(
  formData: FormData
): Promise<{ success: boolean; error?: string }> {
  try {
    const { admin, seller, user } = await getAuthenticatedSeller();

    const rawUpiId = formData.get("upiId");
    const rawAccountName = formData.get("accountName");
    const rawInstructions = formData.get("paymentInstructions");
    const rawIsQrActive = formData.get("isQrActive");

    const resolved = resolveSellerPaymentSettingsPatch(
      {
        upiId: seller.upi_id ?? null,
        accountName: seller.account_name ?? null,
        paymentInstructions: seller.payment_instructions ?? null,
        qrStoragePath: seller.qr_storage_path ?? null,
        isQrActive: Boolean(seller.is_qr_active),
      },
      {
        upiId: typeof rawUpiId === "string" ? rawUpiId : "",
        accountName: typeof rawAccountName === "string" ? rawAccountName : "",
        paymentInstructions: typeof rawInstructions === "string" ? rawInstructions : "",
        isQrActive: rawIsQrActive === "true" || rawIsQrActive === "on",
      }
    );

    if (!resolved.ok) {
      return { success: false, error: resolved.error };
    }

    const { error } = await admin
      .from("sellers")
      .update({
        upi_id: resolved.upiId,
        account_name: resolved.accountName,
        payment_instructions: resolved.paymentInstructions,
        is_qr_active: resolved.isQrActive,
        updated_at: new Date().toISOString(),
      })
      .eq("id", seller.id);

    if (error) {
      throw new Error("Failed to update payment settings.");
    }

    await admin.from("audit_logs").insert({
      actor_user_id: user.id,
      action: "SELLER_PAYMENT_DETAILS_UPDATED",
      entity_type: "seller",
      entity_id: seller.id,
      metadata: {
        actor_role: "SELLER",
        seller_id: seller.id,
        seller_code: seller.seller_code,
        reason: "Seller updated personal payment UPI / account details",
        old_value: {
          upi_id: seller.upi_id ?? null,
          account_name: seller.account_name ?? null,
          payment_instructions: seller.payment_instructions ?? null,
          is_qr_active: seller.is_qr_active,
        },
        new_value: {
          upi_id: resolved.upiId,
          account_name: resolved.accountName,
          payment_instructions: resolved.paymentInstructions,
          is_qr_active: resolved.isQrActive,
        },
      },
    });

    revalidatePath("/seller/payment-settings");
    revalidatePath("/seller");
    revalidatePath("/admin/sellers");
    revalidatePath("/admin/audit-logs");

    return { success: true };
  } catch (err) {
    return {
      success: false,
      error: err instanceof Error ? err.message : "Failed to update payment settings.",
    };
  }
}

/**
 * Creates a short-lived (5-minute) signed URL for the authenticated seller to preview their own QR code.
 */
export async function createSellerOwnQrSignedUrl(): Promise<{
  success: boolean;
  url?: string;
  error?: string;
}> {
  try {
    const { admin, seller } = await getAuthenticatedSeller();
    if (!seller.qr_storage_path) {
      return { success: false, error: "No QR code has been uploaded yet." };
    }

    const { data: bucketInfo, error: bucketErr } = await admin.storage.getBucket(
      SELLER_PAYMENT_QR_BUCKET
    );
    if (bucketErr || !bucketInfo || bucketInfo.public === true) {
      return { success: false, error: "Private QR storage security check failed." };
    }

    const { data, error } = await admin.storage
      .from(SELLER_PAYMENT_QR_BUCKET)
      .createSignedUrl(seller.qr_storage_path, 300);

    if (error || !data?.signedUrl) {
      return { success: false, error: "Unable to prepare QR preview." };
    }

    return { success: true, url: data.signedUrl };
  } catch (err) {
    return {
      success: false,
      error: err instanceof Error ? err.message : "Failed to generate preview URL.",
    };
  }
}
