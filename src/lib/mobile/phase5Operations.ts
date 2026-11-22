import { z } from "zod";
import {
  authenticateMobileRequest,
  type MobileRbacRole,
} from "../auth/mobile.ts";
import {
  checkScopedRateLimit,
  getClientIpFromHeaders,
} from "../security/rateLimit.ts";
import {
  SELLER_PAYMENT_QR_BUCKET,
  validateSellerPaymentQr,
  type SellerPaymentQrType,
} from "../payment/sellerQr.ts";
import { PAYMENT_SCREENSHOT_BUCKET } from "../payment/screenshot.ts";
import { PAYMENT_SCREENSHOT_VIEW_TTL_SECONDS } from "../payment/screenshotDownload.ts";
import { buildWhatsAppClickToChatUrl } from "../delivery/whatsappUrl.ts";
import { validateMobileScreenshotFilename } from "./operations.ts";

const UUID_RE =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

const UPI_ID_RE = /^[a-zA-Z0-9._-]{2,64}@[a-zA-Z0-9.-]{2,64}$/;
const SAFE_SCREENSHOT_PATH_RE = /^[0-9a-f-]{36}\.(jpg|jpeg|png|webp)$/i;

export const SELLER_RECOMMENDATION_VALUES = [
  "RECOMMENDED_APPROVAL",
  "RECOMMENDED_REJECTION",
  "FLAGGED_DISCREPANCY",
] as const;

export type SellerRecommendationStatus =
  (typeof SELLER_RECOMMENDATION_VALUES)[number];

const patchSellerPaymentSettingsSchema = z.object({
  upiId: z
    .string()
    .trim()
    .max(128, "UPI ID cannot exceed 128 characters.")
    .optional(),
  accountName: z
    .string()
    .trim()
    .max(120, "Account / payee name cannot exceed 120 characters.")
    .optional(),
  paymentInstructions: z
    .string()
    .trim()
    .max(400, "Payment instructions cannot exceed 400 characters.")
    .optional(),
  isQrActive: z.boolean().optional(),
});

const sellerRecommendationSchema = z.object({
  recommendation: z.enum(SELLER_RECOMMENDATION_VALUES),
  note: z
    .string()
    .trim()
    .max(300, "Recommendation note cannot exceed 300 characters.")
    .optional()
    .default(""),
});

function mobileOk<T>(data: T, status = 200): Response {
  return Response.json(
    { apiVersion: "v1", data },
    { status, headers: { "Cache-Control": "no-store" } }
  );
}

function mobileError(
  status: number,
  code: string,
  message: string,
  extraHeaders?: Record<string, string>
): Response {
  return Response.json(
    { apiVersion: "v1", error: { code, message } },
    {
      status,
      headers: {
        "Cache-Control": "no-store",
        ...(extraHeaders ?? {}),
      },
    }
  );
}

export function maskRecipientEmail(email: string | null | undefined): string {
  const clean = (email ?? "").trim();
  const at = clean.indexOf("@");
  if (at <= 1) return "***";
  const local = clean.slice(0, at);
  const domain = clean.slice(at + 1);
  return `${local.slice(0, 2)}***@${domain}`;
}

export function sanitizeDeliveryErrorCategory(
  rawError: string | null | undefined
): string | null {
  const clean = (rawError ?? "").trim();
  if (!clean) return null;
  const lower = clean.toLowerCase();
  if (lower.includes("timeout") || lower.includes("timed out")) {
    return "PROVIDER_TIMEOUT";
  }
  if (lower.includes("rate") || lower.includes("429") || lower.includes("quota")) {
    return "PROVIDER_RATE_LIMITED";
  }
  if (lower.includes("auth") || lower.includes("401") || lower.includes("403")) {
    return "PROVIDER_AUTH_ERROR";
  }
  if (
    lower.includes("recipient") ||
    lower.includes("bounce") ||
    lower.includes("invalid email") ||
    lower.includes("invalid address")
  ) {
    return "RECIPIENT_DELIVERY_REJECTED";
  }
  return "DELIVERY_FAILED";
}

export interface MobileSellerPaymentSettingsView {
  sellerCode: string;
  displayName: string;
  upiId: string | null;
  accountName: string | null;
  paymentInstructions: string | null;
  isQrActive: boolean;
  hasQrImage: boolean;
  qrContentType: string | null;
  qrPreviewUrl: string | null;
  qrPreviewExpiresInSeconds: number | null;
}

export interface MobileDeliveryMetrics {
  totalQueued: number;
  totalSent: number;
  totalFailed: number;
  totalRetrying: number;
  totalSimulated: number;
}

export interface MobileDeliveryItem {
  id: string;
  orderNumber: string | null;
  eventType: string;
  recipientMasked: string;
  status: string;
  attemptCount: number;
  maxAttempts: number;
  provider: string;
  providerMessageId: string | null;
  errorCategory: string | null;
  createdAt: string;
  lastAttemptAt: string | null;
  sentAt: string | null;
  canRetry: boolean;
}

export interface Phase5Dependencies {
  authenticate: typeof authenticateMobileRequest;
  rateLimit: typeof checkScopedRateLimit;
  getSellerByProfileId: (profileId: string) => Promise<{
    id: string;
    seller_code: string;
    display_name: string;
    is_active: boolean;
    is_qr_active: boolean;
    qr_storage_path: string | null;
    qr_content_type: string | null;
    upi_id: string | null;
    account_name: string | null;
    payment_instructions: string | null;
  } | null>;
  createSignedQrPreviewUrl: (
    storagePath: string
  ) => Promise<{ url: string; expiresInSeconds: number } | null>;
  updateSellerPaymentSettings: (input: {
    sellerId: string;
    profileId: string;
    upiId: string | null;
    accountName: string | null;
    paymentInstructions: string | null;
    isQrActive: boolean;
  }) => Promise<void>;
  uploadSellerQrImage: (input: {
    sellerId: string;
    profileId: string;
    bytes: Uint8Array;
    contentType: SellerPaymentQrType;
    extension: string;
    existingPath: string | null;
  }) => Promise<{ storagePath: string; contentType: string; replaced: boolean }>;
  removeSellerQrImage: (input: {
    sellerId: string;
    profileId: string;
    existingPath: string | null;
  }) => Promise<void>;
  submitSellerOrderRecommendation: (input: {
    sellerId: string;
    actorUserId: string;
    orderId: string;
    recommendation: SellerRecommendationStatus;
    note: string | null;
  }) => Promise<{
    paymentId: string;
    orderId: string;
    orderNumber: string;
    paymentStatus: string;
    orderStatus: string;
    recommendation: SellerRecommendationStatus;
    note: string | null;
    reviewedAt: string;
  }>;
  listAdminDeliveries: (input: {
    status: string;
    limit: number;
  }) => Promise<{
    metrics: MobileDeliveryMetrics;
    deliveries: MobileDeliveryItem[];
  }>;
  retryAdminDelivery: (input: {
    deliveryId: string;
    actorUserId: string;
  }) => Promise<{
    id: string;
    status: string;
    attemptCount: number;
    maxAttempts: number;
  }>;
  getAdminPaymentScreenshotPreview: (input: {
    paymentId: string;
    actorUserId: string;
    actorRole: string;
  }) => Promise<{
    url: string;
    contentType: string | null;
    fileSizeBytes: number;
    expiresInSeconds: number;
  }>;
  resendOrderTicketEmail: (input: {
    orderId: string;
    actorUserId: string;
    actorRole: string;
  }) => Promise<{
    id: string;
    orderId: string;
    orderNumber: string;
    recipientMasked: string;
    status: string;
  }>;
  prepareOrderWhatsAppDelivery: (input: {
    orderId: string;
    actorUserId: string;
    actorRoles: readonly MobileRbacRole[];
  }) => Promise<{
    orderId: string;
    orderNumber: string;
    url: string;
    recipientMasked: string;
    ticketNumbers: string[];
    messageText: string;
  }>;
}

function defaultPhase5Deps(): Phase5Dependencies {
  return {
    authenticate: authenticateMobileRequest,
    rateLimit: checkScopedRateLimit,

    async getSellerByProfileId(profileId) {
      const { createSupabaseAdminClient } = await import("../supabase/admin.ts");
      const db = createSupabaseAdminClient();
      const { data, error } = await db
        .from("sellers")
        .select(
          "id, seller_code, display_name, is_active, is_qr_active, qr_storage_path, qr_content_type, upi_id, account_name, payment_instructions"
        )
        .eq("profile_id", profileId)
        .maybeSingle();
      if (error || !data) return null;
      return data as {
        id: string;
        seller_code: string;
        display_name: string;
        is_active: boolean;
        is_qr_active: boolean;
        qr_storage_path: string | null;
        qr_content_type: string | null;
        upi_id: string | null;
        account_name: string | null;
        payment_instructions: string | null;
      };
    },

    async createSignedQrPreviewUrl(storagePath) {
      const { createSupabaseAdminClient } = await import("../supabase/admin.ts");
      const db = createSupabaseAdminClient();
      const { data, error } = await db.storage
        .from(SELLER_PAYMENT_QR_BUCKET)
        .createSignedUrl(storagePath, 60);
      if (error || !data?.signedUrl) return null;
      return { url: data.signedUrl, expiresInSeconds: 60 };
    },

    async updateSellerPaymentSettings({
      sellerId,
      profileId,
      upiId,
      accountName,
      paymentInstructions,
      isQrActive,
    }) {
      const { createSupabaseAdminClient } = await import("../supabase/admin.ts");
      const db = createSupabaseAdminClient();
      const { error } = await db
        .from("sellers")
        .update({
          upi_id: upiId,
          account_name: accountName,
          payment_instructions: paymentInstructions,
          is_qr_active: isQrActive,
          updated_at: new Date().toISOString(),
        })
        .eq("id", sellerId)
        .eq("profile_id", profileId);
      if (error) throw new Error("SETTINGS_UPDATE_FAILED");

      await db.from("audit_logs").insert({
        actor_user_id: profileId,
        action: "SELLER_PAYMENT_SETTINGS_UPDATED",
        entity_type: "seller",
        entity_id: sellerId,
        metadata: {
          is_qr_active: isQrActive,
          has_upi_id: Boolean(upiId),
          source: "mobile_api_v1",
        },
      });
    },

    async uploadSellerQrImage({
      sellerId,
      profileId,
      bytes,
      contentType,
      extension,
      existingPath,
    }) {
      const { createSupabaseAdminClient } = await import("../supabase/admin.ts");
      const db = createSupabaseAdminClient();

      // Fail closed if private bucket is misconfigured as public
      const { data: bucketInfo, error: bucketErr } = await db.storage.getBucket(
        SELLER_PAYMENT_QR_BUCKET
      );
      if (bucketErr || !bucketInfo || bucketInfo.public === true) {
        throw new Error("STORAGE_NOT_PRIVATE");
      }

      const uniqueName = `${Date.now()}-${crypto.randomUUID()}.${extension}`;
      const storagePath = `${sellerId}/${uniqueName}`;

      const { error: uploadErr } = await db.storage
        .from(SELLER_PAYMENT_QR_BUCKET)
        .upload(storagePath, bytes, {
          contentType,
          upsert: false,
        });
      if (uploadErr) throw new Error("QR_UPLOAD_FAILED");

      const { error: updateErr } = await db
        .from("sellers")
        .update({
          qr_storage_path: storagePath,
          qr_content_type: contentType,
          updated_at: new Date().toISOString(),
        })
        .eq("id", sellerId)
        .eq("profile_id", profileId);

      if (updateErr) {
        await db.storage.from(SELLER_PAYMENT_QR_BUCKET).remove([storagePath]);
        throw new Error("QR_RECORD_UPDATE_FAILED");
      }

      if (existingPath && existingPath !== storagePath) {
        await db.storage.from(SELLER_PAYMENT_QR_BUCKET).remove([existingPath]);
      }

      await db.from("audit_logs").insert({
        actor_user_id: profileId,
        action: "SELLER_PAYMENT_QR_UPLOADED",
        entity_type: "seller",
        entity_id: sellerId,
        metadata: {
          content_type: contentType,
          file_size_bytes: bytes.byteLength,
          replaced: Boolean(existingPath),
          source: "mobile_api_v1",
        },
      });

      return {
        storagePath,
        contentType,
        replaced: Boolean(existingPath),
      };
    },

    async removeSellerQrImage({ sellerId, profileId, existingPath }) {
      const { createSupabaseAdminClient } = await import("../supabase/admin.ts");
      const db = createSupabaseAdminClient();

      const { error: updateErr } = await db
        .from("sellers")
        .update({
          qr_storage_path: null,
          qr_content_type: null,
          is_qr_active: false,
          updated_at: new Date().toISOString(),
        })
        .eq("id", sellerId)
        .eq("profile_id", profileId);
      if (updateErr) throw new Error("QR_REMOVE_FAILED");

      if (existingPath) {
        await db.storage.from(SELLER_PAYMENT_QR_BUCKET).remove([existingPath]);
      }

      await db.from("audit_logs").insert({
        actor_user_id: profileId,
        action: "SELLER_PAYMENT_QR_REMOVED",
        entity_type: "seller",
        entity_id: sellerId,
        metadata: { source: "mobile_api_v1" },
      });
    },

    async submitSellerOrderRecommendation({
      sellerId,
      actorUserId,
      orderId,
      recommendation,
      note,
    }) {
      const { createSupabaseAdminClient } = await import("../supabase/admin.ts");
      const db = createSupabaseAdminClient();

      const { data: order, error: orderErr } = await db
        .from("orders")
        .select("id, order_number, status, seller_id")
        .eq("id", orderId)
        .eq("seller_id", sellerId)
        .maybeSingle();

      if (orderErr || !order) {
        throw new Error("OWNERSHIP_DENIED");
      }

      if (String(order.status) !== "PAYMENT_SUBMITTED") {
        throw new Error("ORDER_NOT_ELIGIBLE");
      }

      const { data: payment, error: payErr } = await db
        .from("payments")
        .select("id, status, seller_review_status")
        .eq("order_id", orderId)
        .maybeSingle();

      if (payErr || !payment) {
        throw new Error("PAYMENT_NOT_FOUND");
      }

      if (String(payment.status) !== "SUBMITTED") {
        throw new Error("PAYMENT_NOT_SUBMITTED");
      }

      const reviewedAt = new Date().toISOString();
      const { error: updErr } = await db
        .from("payments")
        .update({
          seller_review_status: recommendation,
          seller_review_note: note,
          seller_reviewed_by: actorUserId,
          seller_reviewed_at: reviewedAt,
        })
        .eq("id", payment.id)
        .eq("status", "SUBMITTED");

      if (updErr) throw new Error("RECOMMENDATION_UPDATE_FAILED");

      await db.from("payment_events").insert({
        payment_id: payment.id,
        event_type: "SELLER_RECOMMENDATION",
        actor_user_id: actorUserId,
        metadata: {
          previous_recommendation: payment.seller_review_status ?? null,
          recommendation,
          has_note: Boolean(note),
          source: "mobile_api_v1",
        },
      });

      await db.from("audit_logs").insert({
        actor_user_id: actorUserId,
        action: "SELLER_PAYMENT_RECOMMENDATION_SUBMITTED",
        entity_type: "payment",
        entity_id: payment.id,
        metadata: {
          order_id: orderId,
          recommendation,
          previous_recommendation: payment.seller_review_status ?? null,
          source: "mobile_api_v1",
        },
      });

      return {
        paymentId: String(payment.id),
        orderId: String(order.id),
        orderNumber: String(order.order_number ?? ""),
        paymentStatus: "SUBMITTED",
        orderStatus: "PAYMENT_SUBMITTED",
        recommendation,
        note,
        reviewedAt,
      };
    },

    async listAdminDeliveries({ status, limit }) {
      const { createSupabaseAdminClient } = await import("../supabase/admin.ts");
      const db = createSupabaseAdminClient();

      const { data: allStatuses } = await db
        .from("customer_email_outbox")
        .select("status")
        .limit(2000);

      const metrics: MobileDeliveryMetrics = {
        totalQueued: 0,
        totalSent: 0,
        totalFailed: 0,
        totalRetrying: 0,
        totalSimulated: 0,
      };
      for (const row of allStatuses ?? []) {
        const s = String((row as { status?: string }).status ?? "");
        if (s === "QUEUED" || s === "SENDING") metrics.totalQueued += 1;
        else if (s === "SENT") metrics.totalSent += 1;
        else if (s === "FAILED") metrics.totalFailed += 1;
        else if (s === "RETRY") metrics.totalRetrying += 1;
        else if (s === "SIMULATED") metrics.totalSimulated += 1;
      }

      let q = db
        .from("customer_email_outbox")
        .select(
          "id, event_type, recipient, status, attempt_count, max_attempts, provider, provider_message_id, error_message, created_at, last_attempt_at, sent_at, orders(order_number)"
        )
        .order("created_at", { ascending: false })
        .limit(limit);

      if (status && status !== "ALL") {
        q = q.eq("status", status);
      }

      const { data: rows, error } = await q;
      if (error) throw new Error("DELIVERIES_QUERY_FAILED");

      const deliveries: MobileDeliveryItem[] = (rows ?? []).map((raw) => {
        const r = raw as Record<string, unknown>;
        const orderRel = Array.isArray(r.orders) ? r.orders[0] : r.orders;
        const orderNum =
          orderRel && typeof orderRel === "object"
            ? ((orderRel as { order_number?: string }).order_number ?? null)
            : null;
        const st = String(r.status ?? "QUEUED");
        return {
          id: String(r.id ?? ""),
          orderNumber: orderNum,
          eventType: String(r.event_type ?? "TICKETS_ISSUED"),
          recipientMasked: maskRecipientEmail(r.recipient as string | null),
          status: st,
          attemptCount: Number(r.attempt_count ?? 0),
          maxAttempts: Number(r.max_attempts ?? 3),
          provider: String(r.provider ?? "gmail_api"),
          providerMessageId: r.provider_message_id
            ? String(r.provider_message_id)
            : null,
          errorCategory: sanitizeDeliveryErrorCategory(
            r.error_message as string | null
          ),
          createdAt: String(r.created_at ?? ""),
          lastAttemptAt: r.last_attempt_at ? String(r.last_attempt_at) : null,
          sentAt: r.sent_at ? String(r.sent_at) : null,
          canRetry: st === "FAILED" || st === "RETRY",
        };
      });

      return { metrics, deliveries };
    },

    async retryAdminDelivery({ deliveryId, actorUserId }) {
      const { createSupabaseAdminClient } = await import("../supabase/admin.ts");
      const db = createSupabaseAdminClient();

      const { data: job, error: fetchErr } = await db
        .from("customer_email_outbox")
        .select("id, status, attempt_count, max_attempts, order_id")
        .eq("id", deliveryId)
        .maybeSingle();

      if (fetchErr || !job) throw new Error("NOT_FOUND");
      const currentStatus = String(job.status ?? "");
      if (currentStatus !== "FAILED" && currentStatus !== "RETRY") {
        throw new Error("NOT_RETRYABLE");
      }

      const attempts = Number(job.attempt_count ?? 0);
      const maxAttempts = Number(job.max_attempts ?? 3);
      const nextMax = attempts >= maxAttempts ? attempts + 1 : maxAttempts;

      const { data: updated, error: updErr } = await db
        .from("customer_email_outbox")
        .update({
          status: "QUEUED",
          next_attempt_at: new Date().toISOString(),
          max_attempts: nextMax,
          error_message: null,
        })
        .eq("id", deliveryId)
        .in("status", ["FAILED", "RETRY"])
        .select("id, status, attempt_count, max_attempts")
        .maybeSingle();

      if (updErr || !updated) throw new Error("NOT_RETRYABLE");

      await db.from("audit_logs").insert({
        actor_user_id: actorUserId,
        action: "EMAIL_DELIVERY_RETRY_QUEUED",
        entity_type: "customer_email_outbox",
        entity_id: deliveryId,
        metadata: {
          order_id: job.order_id ?? null,
          previous_status: currentStatus,
          source: "mobile_api_v1",
        },
      });

      return {
        id: String(updated.id),
        status: String(updated.status),
        attemptCount: Number(updated.attempt_count ?? 0),
        maxAttempts: Number(updated.max_attempts ?? nextMax),
      };
    },

    async getAdminPaymentScreenshotPreview({ paymentId, actorUserId, actorRole }) {
      const { createSupabaseAdminClient } = await import("../supabase/admin.ts");
      const db = createSupabaseAdminClient();

      const [{ data: payment }, { data: screenshot }, { data: bucketInfo }] =
        await Promise.all([
          db
            .from("payments")
            .select("id, order_id")
            .eq("id", paymentId)
            .maybeSingle(),
          db
            .from("payment_screenshots")
            .select("id, storage_path, content_type, file_size_bytes")
            .eq("payment_id", paymentId)
            .maybeSingle(),
          db.storage.getBucket(PAYMENT_SCREENSHOT_BUCKET),
        ]);

      if (!payment) throw new Error("PAYMENT_NOT_FOUND");
      if (!screenshot?.storage_path) throw new Error("SCREENSHOT_NOT_FOUND");
      if (bucketInfo?.public === true) throw new Error("STORAGE_NOT_PRIVATE");
      if (!SAFE_SCREENSHOT_PATH_RE.test(String(screenshot.storage_path))) {
        throw new Error("INVALID_STORAGE_PATH");
      }

      const ttl = PAYMENT_SCREENSHOT_VIEW_TTL_SECONDS;
      const { data: signed, error: signErr } = await db.storage
        .from(PAYMENT_SCREENSHOT_BUCKET)
        .createSignedUrl(String(screenshot.storage_path), ttl);

      if (signErr || !signed?.signedUrl) {
        const errMsg = String(signErr?.message ?? "").toLowerCase();
        const isMissing =
          errMsg.includes("not found") ||
          errMsg.includes("404") ||
          errMsg.includes("no such key");
        await db.from("audit_logs").insert({
          actor_user_id: actorUserId,
          action: "PAYMENT_SCREENSHOT_VIEW_FAILED",
          entity_type: "payment",
          entity_id: paymentId,
          metadata: {
            actor_role: actorRole,
            order_id: payment.order_id ?? null,
            failure_category: isMissing
              ? "STORAGE_OBJECT_MISSING"
              : "PREVIEW_SIGN_FAILED",
            source: "mobile_api_v1",
          },
        });
        throw new Error(
          isMissing ? "STORAGE_OBJECT_MISSING" : "PREVIEW_SIGN_FAILED"
        );
      }

      await db.from("audit_logs").insert({
        actor_user_id: actorUserId,
        action: "PAYMENT_SCREENSHOT_VIEWED",
        entity_type: "payment",
        entity_id: paymentId,
        metadata: {
          actor_role: actorRole,
          order_id: payment.order_id ?? null,
          ttl_seconds: ttl,
          source: "mobile_api_v1",
        },
      });

      return {
        url: signed.signedUrl,
        contentType: screenshot.content_type
          ? String(screenshot.content_type)
          : null,
        fileSizeBytes: Number(screenshot.file_size_bytes ?? 0),
        expiresInSeconds: ttl,
      };
    },

    async resendOrderTicketEmail({ orderId, actorUserId, actorRole }) {
      const { createSupabaseAdminClient } = await import("../supabase/admin.ts");
      const db = createSupabaseAdminClient();

      const { data: order, error: ordErr } = await db
        .from("orders")
        .select(
          "id, order_number, status, customer_id, customers(email), payments(status), tickets(ticket_number, status)"
        )
        .eq("id", orderId)
        .maybeSingle();

      if (ordErr || !order) throw new Error("ORDER_NOT_FOUND");
      const pay = Array.isArray(order.payments)
        ? order.payments[0]
        : order.payments;
      const cust = Array.isArray(order.customers)
        ? order.customers[0]
        : order.customers;
      const rawTickets = Array.isArray(order.tickets) ? order.tickets : [];
      const issuedTickets = rawTickets.filter(
        (t) =>
          String((t as { status?: string }).status ?? "") === "ISSUED" ||
          String((t as { status?: string }).status ?? "") === "ACTIVE"
      );

      if (
        String(order.status) !== "TICKETS_ISSUED" ||
        String((pay as { status?: string } | null)?.status ?? "") !== "VERIFIED" ||
        issuedTickets.length === 0
      ) {
        throw new Error("ORDER_NOT_ISSUED");
      }

      const recipient = String(
        (cust as { email?: string } | null)?.email ?? ""
      ).trim();
      if (!recipient) throw new Error("NO_CUSTOMER_EMAIL");

      // Prevent duplicate active deliveries
      const { data: activeJobs } = await db
        .from("customer_email_outbox")
        .select("id, status")
        .eq("order_id", orderId)
        .in("status", ["QUEUED", "SENDING"])
        .limit(1);

      if (activeJobs && activeJobs.length > 0) {
        throw new Error("DELIVERY_ALREADY_IN_PROGRESS");
      }

      const { data: inserted, error: insErr } = await db
        .from("customer_email_outbox")
        .insert({
          order_id: orderId,
          customer_id: order.customer_id,
          event_type: "TICKETS_ISSUED",
          recipient,
          status: "QUEUED",
          attempt_count: 0,
          max_attempts: 3,
          next_attempt_at: new Date().toISOString(),
          provider: "gmail_api",
        })
        .select("id, status")
        .maybeSingle();

      if (insErr || !inserted) throw new Error("RESEND_QUEUE_FAILED");

      await db.from("audit_logs").insert({
        actor_user_id: actorUserId,
        action: "EMAIL_DELIVERY_RESEND_QUEUED",
        entity_type: "customer_email_outbox",
        entity_id: String(inserted.id),
        metadata: {
          actor_role: actorRole,
          order_id: orderId,
          ticket_count: issuedTickets.length,
          source: "mobile_api_v1",
        },
      });

      return {
        id: String(inserted.id),
        orderId,
        orderNumber: String(order.order_number ?? ""),
        recipientMasked: maskRecipientEmail(recipient),
        status: String(inserted.status ?? "QUEUED"),
      };
    },

    async prepareOrderWhatsAppDelivery({ orderId, actorUserId, actorRoles }) {
      const { createSupabaseAdminClient } = await import("../supabase/admin.ts");
      const db = createSupabaseAdminClient();

      const { data: order, error: ordErr } = await db
        .from("orders")
        .select(
          "id, order_number, status, seller_id, total_amount_paise, campaigns(name), customers(full_name, phone, whatsapp_number, email), sellers:sellers!orders_seller_id_fkey(display_name, seller_code, profile_id), payments(status, verified_at, amount_paise), tickets(ticket_number, status, issued_at)"
        )
        .eq("id", orderId)
        .maybeSingle();

      if (ordErr || !order) throw new Error("ORDER_NOT_FOUND");

      const isStaff =
        actorRoles.includes("SUPER_ADMIN") || actorRoles.includes("ADMIN");
      const sellerObj = Array.isArray(order.sellers)
        ? order.sellers[0]
        : order.sellers;
      const sellerProfileId = (sellerObj as { profile_id?: string } | null)
        ?.profile_id;
      if (!isStaff && sellerProfileId !== actorUserId) {
        throw new Error("OWNERSHIP_DENIED");
      }

      const rawTickets = Array.isArray(order.tickets) ? order.tickets : [];
      const activeTickets = rawTickets.filter(
        (t) =>
          String((t as { status?: string }).status ?? "") === "ISSUED" ||
          String((t as { status?: string }).status ?? "") === "ACTIVE"
      );
      if (String(order.status) !== "TICKETS_ISSUED" || activeTickets.length === 0) {
        throw new Error("ORDER_NOT_ISSUED");
      }

      const cust = Array.isArray(order.customers)
        ? order.customers[0]
        : order.customers;
      const pay = Array.isArray(order.payments)
        ? order.payments[0]
        : order.payments;
      const camp = Array.isArray(order.campaigns)
        ? order.campaigns[0]
        : order.campaigns;

      const rawWhatsapp = String(
        (cust as { whatsapp_number?: string; phone?: string } | null)
          ?.whatsapp_number ||
          (cust as { phone?: string } | null)?.phone ||
          ""
      );
      const ticketNumbers = activeTickets.map((t) =>
        String((t as { ticket_number?: string }).ticket_number ?? "")
      );
      const baseOrigin =
        process.env.NEXT_PUBLIC_APP_URL ||
        "https://ssfiticket-git-preview-production-mirror-rose1996ivs-projects.vercel.app";

      const { url, recipientPhone, messageText } = buildWhatsAppClickToChatUrl({
        orderId,
        orderNumber: String(order.order_number ?? ""),
        customerName: String(
          (cust as { full_name?: string } | null)?.full_name ??
            "Valued Supporter"
        ),
        whatsappNumber: rawWhatsapp,
        email: (cust as { email?: string } | null)?.email ?? null,
        ticketNumbers,
        amountInr:
          Number(
            (pay as { amount_paise?: number } | null)?.amount_paise ??
              order.total_amount_paise ??
              0
          ) / 100,
        campaignName: String(
          (camp as { name?: string } | null)?.name ??
            "SSFI Fundraising Lucky Draw"
        ),
        issuedAtIst: String(
          (pay as { verified_at?: string } | null)?.verified_at ??
            new Date().toISOString()
        ),
        ticketAccessUrl: `${baseOrigin.replace(/\/$/, "")}/buy/order/${orderId}`,
        sellerAttribution: sellerObj
          ? `${String((sellerObj as { display_name?: string }).display_name ?? "")} (${String((sellerObj as { seller_code?: string }).seller_code ?? "")})`
          : null,
        supportEmail:
          process.env.NEXT_PUBLIC_SUPPORT_EMAIL || "Senthangstudents@gmail.com",
        isSimulated: process.env.VERCEL_ENV !== "production",
      });

      const maskedPhone =
        recipientPhone.length >= 6
          ? `${recipientPhone.slice(0, 2)}****${recipientPhone.slice(-4)}`
          : "***";

      await db.from("audit_logs").insert({
        actor_user_id: actorUserId,
        action: "TICKET_DELIVERY_PREPARED",
        entity_type: "order",
        entity_id: orderId,
        metadata: {
          channel: "WHATSAPP",
          provider: "wa.me_free",
          actor_role: actorRoles[0] ?? "ADMIN",
          ticket_count: ticketNumbers.length,
          source: "mobile_api_v1",
        },
      });

      return {
        orderId,
        orderNumber: String(order.order_number ?? ""),
        url,
        recipientMasked: maskedPhone,
        ticketNumbers,
        messageText,
      };
    },
  };
}

async function authenticateWithRoles(
  headers: Headers,
  requiredRoles: readonly MobileRbacRole[],
  deps: Phase5Dependencies
) {
  const auth = await deps.authenticate(headers);
  if (!auth.ok) {
    return {
      ok: false as const,
      response: mobileError(auth.status, auth.code, auth.message),
    };
  }
  if (
    requiredRoles.length > 0 &&
    !requiredRoles.some((role) => auth.user.roles.includes(role))
  ) {
    return {
      ok: false as const,
      response: mobileError(
        403,
        "FORBIDDEN",
        "You do not have permission to perform this action."
      ),
    };
  }
  return { ok: true as const, user: auth.user };
}

async function resolveActiveSeller(
  userId: string,
  deps: Phase5Dependencies
) {
  const seller = await deps.getSellerByProfileId(userId);
  if (!seller) {
    return {
      ok: false as const,
      response: mobileError(
        403,
        "FORBIDDEN",
        "No canonical seller profile is linked to this account."
      ),
    };
  }
  if (!seller.is_active) {
    return {
      ok: false as const,
      response: mobileError(
        403,
        "FORBIDDEN",
        "Your seller account is inactive."
      ),
    };
  }
  return { ok: true as const, seller };
}

export async function handleMobileSellerPaymentSettingsGet(
  request: { headers: Headers },
  deps?: Partial<Phase5Dependencies>
): Promise<Response> {
  const d = { ...defaultPhase5Deps(), ...deps };
  const ip = getClientIpFromHeaders(request.headers);
  const ipLimit = await d.rateLimit({
    scope: "mobile_seller_settings_get",
    identifier: ip,
    maxAttempts: 60,
    windowSeconds: 60,
  });
  if (!ipLimit.allowed) {
    return mobileError(429, "RATE_LIMITED", "Too many requests.");
  }

  const auth = await authenticateWithRoles(request.headers, ["SELLER"], d);
  if (!auth.ok) return auth.response;

  const sellerRes = await resolveActiveSeller(auth.user.id, d);
  if (!sellerRes.ok) return sellerRes.response;

  const s = sellerRes.seller;
  const preview = s.qr_storage_path
    ? await d.createSignedQrPreviewUrl(s.qr_storage_path)
    : null;

  const view: MobileSellerPaymentSettingsView = {
    sellerCode: s.seller_code,
    displayName: s.display_name,
    upiId: s.upi_id,
    accountName: s.account_name,
    paymentInstructions: s.payment_instructions,
    isQrActive: Boolean(s.is_qr_active && s.qr_storage_path && s.upi_id),
    hasQrImage: Boolean(s.qr_storage_path),
    qrContentType: s.qr_content_type,
    qrPreviewUrl: preview?.url ?? null,
    qrPreviewExpiresInSeconds: preview?.expiresInSeconds ?? null,
  };

  return mobileOk({ settings: view });
}

export async function handleMobileSellerPaymentSettingsPatch(
  request: { headers: Headers; json: () => Promise<unknown> },
  deps?: Partial<Phase5Dependencies>
): Promise<Response> {
  const d = { ...defaultPhase5Deps(), ...deps };
  const auth = await authenticateWithRoles(request.headers, ["SELLER"], d);
  if (!auth.ok) return auth.response;

  const userLimit = await d.rateLimit({
    scope: "mobile_seller_settings_patch",
    identifier: auth.user.id,
    maxAttempts: 20,
    windowSeconds: 60,
  });
  if (!userLimit.allowed) {
    return mobileError(429, "RATE_LIMITED", "Too many settings updates. Please wait.");
  }

  const sellerRes = await resolveActiveSeller(auth.user.id, d);
  if (!sellerRes.ok) return sellerRes.response;
  const s = sellerRes.seller;

  let body: unknown;
  try {
    body = await request.json();
  } catch {
    return mobileError(400, "BAD_REQUEST", "Invalid JSON request body.");
  }

  const parsed = patchSellerPaymentSettingsSchema.safeParse(body ?? {});
  if (!parsed.success) {
    return mobileError(
      400,
      "BAD_REQUEST",
      parsed.error.issues?.[0]?.message ?? "Invalid payment settings payload."
    );
  }

  const nextUpiId =
    parsed.data.upiId !== undefined
      ? parsed.data.upiId.trim() || null
      : s.upi_id;
  if (nextUpiId && !UPI_ID_RE.test(nextUpiId)) {
    return mobileError(
      400,
      "BAD_REQUEST",
      "Enter a valid UPI ID (e.g. name@bank)."
    );
  }

  const nextAccountName =
    parsed.data.accountName !== undefined
      ? parsed.data.accountName.trim() || null
      : s.account_name;
  const nextInstructions =
    parsed.data.paymentInstructions !== undefined
      ? parsed.data.paymentInstructions.trim() || null
      : s.payment_instructions;
  const requestedActive =
    parsed.data.isQrActive !== undefined
      ? parsed.data.isQrActive
      : s.is_qr_active;

  if (requestedActive && (!nextUpiId || !s.qr_storage_path)) {
    return mobileError(
      400,
      "BAD_REQUEST",
      "Both a valid UPI ID and an uploaded QR image are required before enabling your payment QR."
    );
  }

  try {
    await d.updateSellerPaymentSettings({
      sellerId: s.id,
      profileId: auth.user.id,
      upiId: nextUpiId,
      accountName: nextAccountName,
      paymentInstructions: nextInstructions,
      isQrActive: requestedActive,
    });
  } catch {
    return mobileError(500, "INTERNAL_ERROR", "Unable to save payment settings.");
  }

  const preview = s.qr_storage_path
    ? await d.createSignedQrPreviewUrl(s.qr_storage_path)
    : null;

  return mobileOk({
    settings: {
      sellerCode: s.seller_code,
      displayName: s.display_name,
      upiId: nextUpiId,
      accountName: nextAccountName,
      paymentInstructions: nextInstructions,
      isQrActive: requestedActive,
      hasQrImage: Boolean(s.qr_storage_path),
      qrContentType: s.qr_content_type,
      qrPreviewUrl: preview?.url ?? null,
      qrPreviewExpiresInSeconds: preview?.expiresInSeconds ?? null,
    } satisfies MobileSellerPaymentSettingsView,
  });
}

export async function handleMobileSellerPaymentQrPost(
  request: { headers: Headers; formData: () => Promise<FormData> },
  deps?: Partial<Phase5Dependencies>
): Promise<Response> {
  const d = { ...defaultPhase5Deps(), ...deps };
  const auth = await authenticateWithRoles(request.headers, ["SELLER"], d);
  if (!auth.ok) return auth.response;

  const userLimit = await d.rateLimit({
    scope: "mobile_seller_qr_upload",
    identifier: auth.user.id,
    maxAttempts: 15,
    windowSeconds: 60,
  });
  if (!userLimit.allowed) {
    return mobileError(429, "RATE_LIMITED", "Too many QR upload attempts. Please wait.");
  }

  const sellerRes = await resolveActiveSeller(auth.user.id, d);
  if (!sellerRes.ok) return sellerRes.response;
  const s = sellerRes.seller;

  let formData: FormData;
  try {
    formData = await request.formData();
  } catch {
    return mobileError(400, "BAD_REQUEST", "Invalid multipart form data.");
  }

  const fileEntry = formData.get("qr") ?? formData.get("file");
  if (!fileEntry || typeof fileEntry === "string") {
    return mobileError(400, "BAD_REQUEST", "Please attach a UPI QR image file.");
  }

  const fileObj = fileEntry as File;
  let bytes: Uint8Array;
  let validated: { contentType: SellerPaymentQrType; extension: string };
  try {
    bytes = new Uint8Array(await fileObj.arrayBuffer());
    validated = validateSellerPaymentQr(fileObj, bytes);
    validateMobileScreenshotFilename(fileObj.name, validated.contentType);
  } catch (err) {
    const msg =
      err instanceof Error ? err.message : "Invalid QR code image file.";
    return mobileError(400, "BAD_REQUEST", msg);
  }

  try {
    const uploaded = await d.uploadSellerQrImage({
      sellerId: s.id,
      profileId: auth.user.id,
      bytes,
      contentType: validated.contentType,
      extension: validated.extension,
      existingPath: s.qr_storage_path,
    });
    const preview = await d.createSignedQrPreviewUrl(uploaded.storagePath);
    return mobileOk(
      {
        replaced: uploaded.replaced,
        contentType: uploaded.contentType,
        qrPreviewUrl: preview?.url ?? null,
        qrPreviewExpiresInSeconds: preview?.expiresInSeconds ?? null,
      },
      uploaded.replaced ? 200 : 201
    );
  } catch (err) {
    const code = err instanceof Error ? err.message : "";
    if (code === "STORAGE_NOT_PRIVATE") {
      return mobileError(
        503,
        "SERVICE_UNAVAILABLE",
        "Private QR storage is temporarily unavailable."
      );
    }
    return mobileError(500, "INTERNAL_ERROR", "Unable to store UPI QR image.");
  }
}

export async function handleMobileSellerPaymentQrDelete(
  request: { headers: Headers },
  deps?: Partial<Phase5Dependencies>
): Promise<Response> {
  const d = { ...defaultPhase5Deps(), ...deps };
  const auth = await authenticateWithRoles(request.headers, ["SELLER"], d);
  if (!auth.ok) return auth.response;

  const userLimit = await d.rateLimit({
    scope: "mobile_seller_qr_delete",
    identifier: auth.user.id,
    maxAttempts: 15,
    windowSeconds: 60,
  });
  if (!userLimit.allowed) {
    return mobileError(429, "RATE_LIMITED", "Too many requests.");
  }

  const sellerRes = await resolveActiveSeller(auth.user.id, d);
  if (!sellerRes.ok) return sellerRes.response;
  const s = sellerRes.seller;

  try {
    await d.removeSellerQrImage({
      sellerId: s.id,
      profileId: auth.user.id,
      existingPath: s.qr_storage_path,
    });
    return mobileOk({ removed: true, isQrActive: false });
  } catch {
    return mobileError(500, "INTERNAL_ERROR", "Unable to remove UPI QR image.");
  }
}

export async function handleMobileSellerOrderRecommendationPost(
  request: { headers: Headers; json: () => Promise<unknown> },
  orderId: string,
  deps?: Partial<Phase5Dependencies>
): Promise<Response> {
  const d = { ...defaultPhase5Deps(), ...deps };
  const auth = await authenticateWithRoles(request.headers, ["SELLER"], d);
  if (!auth.ok) return auth.response;

  const userLimit = await d.rateLimit({
    scope: "mobile_seller_recommendation",
    identifier: auth.user.id,
    maxAttempts: 30,
    windowSeconds: 60,
  });
  if (!userLimit.allowed) {
    return mobileError(429, "RATE_LIMITED", "Too many recommendation requests.");
  }

  if (!UUID_RE.test(orderId)) {
    return mobileError(400, "BAD_REQUEST", "Invalid order ID format.");
  }

  let body: unknown;
  try {
    body = await request.json();
  } catch {
    return mobileError(400, "BAD_REQUEST", "Invalid JSON request body.");
  }

  const parsed = sellerRecommendationSchema.safeParse(body ?? {});
  if (!parsed.success) {
    return mobileError(
      400,
      "BAD_REQUEST",
      parsed.error.issues?.[0]?.message ?? "Invalid seller recommendation."
    );
  }

  const sellerRes = await resolveActiveSeller(auth.user.id, d);
  if (!sellerRes.ok) return sellerRes.response;

  try {
    const result = await d.submitSellerOrderRecommendation({
      sellerId: sellerRes.seller.id,
      actorUserId: auth.user.id,
      orderId,
      recommendation: parsed.data.recommendation,
      note: parsed.data.note ? parsed.data.note.trim() : null,
    });
    return mobileOk({ recommendation: result });
  } catch (err) {
    const code = err instanceof Error ? err.message : "";
    if (code === "OWNERSHIP_DENIED") {
      return mobileError(
        403,
        "FORBIDDEN",
        "This order does not belong to your seller account."
      );
    }
    if (code === "ORDER_NOT_ELIGIBLE" || code === "PAYMENT_NOT_SUBMITTED") {
      return mobileError(
        400,
        "BAD_REQUEST",
        "Seller recommendations can only be submitted on orders with a SUBMITTED payment awaiting admin review."
      );
    }
    if (code === "PAYMENT_NOT_FOUND") {
      return mobileError(404, "NOT_FOUND", "Payment record not found.");
    }
    return mobileError(
      500,
      "INTERNAL_ERROR",
      "Unable to record seller recommendation."
    );
  }
}

export async function handleMobileAdminDeliveriesGet(
  request: { headers: Headers; url: string },
  deps?: Partial<Phase5Dependencies>
): Promise<Response> {
  const d = { ...defaultPhase5Deps(), ...deps };
  const auth = await authenticateWithRoles(
    request.headers,
    ["SUPER_ADMIN", "ADMIN", "FUNDRAISING_MANAGER"],
    d
  );
  if (!auth.ok) return auth.response;

  const userLimit = await d.rateLimit({
    scope: "mobile_admin_deliveries_get",
    identifier: auth.user.id,
    maxAttempts: 60,
    windowSeconds: 60,
  });
  if (!userLimit.allowed) {
    return mobileError(429, "RATE_LIMITED", "Too many requests.");
  }

  const parsedUrl = new URL(request.url, "http://localhost");
  const rawStatus = (parsedUrl.searchParams.get("status") ?? "ALL").trim().toUpperCase();
  const allowedStatuses = new Set([
    "ALL",
    "QUEUED",
    "SENDING",
    "SENT",
    "FAILED",
    "RETRY",
    "SIMULATED",
  ]);
  const status = allowedStatuses.has(rawStatus) ? rawStatus : "ALL";
  const rawLimit = Number(parsedUrl.searchParams.get("limit") ?? 40);
  const limit = Number.isFinite(rawLimit) ? Math.min(Math.max(rawLimit, 1), 100) : 40;

  try {
    const data = await d.listAdminDeliveries({ status, limit });
    return mobileOk(data);
  } catch {
    return mobileError(500, "INTERNAL_ERROR", "Unable to load ticket delivery logs.");
  }
}

export async function handleMobileAdminDeliveryRetryPost(
  request: { headers: Headers },
  deliveryId: string,
  deps?: Partial<Phase5Dependencies>
): Promise<Response> {
  const d = { ...defaultPhase5Deps(), ...deps };
  const auth = await authenticateWithRoles(
    request.headers,
    ["SUPER_ADMIN", "ADMIN", "FUNDRAISING_MANAGER"],
    d
  );
  if (!auth.ok) return auth.response;

  const userLimit = await d.rateLimit({
    scope: "mobile_admin_delivery_retry",
    identifier: auth.user.id,
    maxAttempts: 20,
    windowSeconds: 60,
  });
  if (!userLimit.allowed) {
    return mobileError(429, "RATE_LIMITED", "Too many retry attempts.");
  }

  if (!UUID_RE.test(deliveryId)) {
    return mobileError(400, "BAD_REQUEST", "Invalid delivery job ID.");
  }

  try {
    const updated = await d.retryAdminDelivery({
      deliveryId,
      actorUserId: auth.user.id,
    });
    return mobileOk({ delivery: updated });
  } catch (err) {
    const code = err instanceof Error ? err.message : "";
    if (code === "NOT_FOUND") {
      return mobileError(404, "NOT_FOUND", "Delivery job not found.");
    }
    if (code === "NOT_RETRYABLE") {
      return mobileError(
        409,
        "CONFLICT",
        "Only FAILED or RETRY delivery jobs can be re-queued. Sent or already queued jobs cannot be duplicated."
      );
    }
    return mobileError(500, "INTERNAL_ERROR", "Unable to re-queue delivery job.");
  }
}

export async function handleMobileAdminPaymentScreenshotPreviewGet(
  request: { headers: Headers },
  paymentId: string,
  deps?: Partial<Phase5Dependencies>
): Promise<Response> {
  const d = { ...defaultPhase5Deps(), ...deps };
  const auth = await authenticateWithRoles(
    request.headers,
    ["SUPER_ADMIN", "ADMIN", "FUNDRAISING_MANAGER"],
    d
  );
  if (!auth.ok) return auth.response;

  const userLimit = await d.rateLimit({
    scope: "mobile_admin_screenshot_preview",
    identifier: auth.user.id,
    maxAttempts: 60,
    windowSeconds: 60,
  });
  if (!userLimit.allowed) {
    return mobileError(429, "RATE_LIMITED", "Too many screenshot preview requests.");
  }

  if (!UUID_RE.test(paymentId)) {
    return mobileError(400, "BAD_REQUEST", "Invalid payment ID.");
  }

  try {
    const preview = await d.getAdminPaymentScreenshotPreview({
      paymentId,
      actorUserId: auth.user.id,
      actorRole: auth.user.primaryRole ?? "ADMIN",
    });
    return mobileOk({ preview });
  } catch (err) {
    const code = err instanceof Error ? err.message : "";
    if (code === "PAYMENT_NOT_FOUND" || code === "SCREENSHOT_NOT_FOUND") {
      return mobileError(404, "NOT_FOUND", "Payment screenshot not found.");
    }
    if (code === "STORAGE_OBJECT_MISSING") {
      return mobileError(
        404,
        "NOT_FOUND",
        "The payment screenshot file is missing from private storage. Ask the seller or customer to re-upload the payment confirmation screenshot."
      );
    }
    if (code === "STORAGE_NOT_PRIVATE") {
      return mobileError(
        503,
        "SERVICE_UNAVAILABLE",
        "Private screenshot storage is unavailable."
      );
    }
    if (code === "INVALID_STORAGE_PATH") {
      return mobileError(
        400,
        "BAD_REQUEST",
        "Invalid screenshot storage reference."
      );
    }
    return mobileError(
      500,
      "INTERNAL_ERROR",
      "Unable to generate screenshot preview."
    );
  }
}

export async function handleMobileAdminOrderResendEmailPost(
  request: { headers: Headers },
  orderId: string,
  deps?: Partial<Phase5Dependencies>
): Promise<Response> {
  const d = { ...defaultPhase5Deps(), ...deps };
  const auth = await authenticateWithRoles(
    request.headers,
    ["SUPER_ADMIN", "ADMIN", "FUNDRAISING_MANAGER"],
    d
  );
  if (!auth.ok) return auth.response;

  const userLimit = await d.rateLimit({
    scope: "mobile_admin_order_resend_email",
    identifier: auth.user.id,
    maxAttempts: 15,
    windowSeconds: 60,
  });
  if (!userLimit.allowed) {
    return mobileError(429, "RATE_LIMITED", "Too many email resend requests.");
  }

  if (!UUID_RE.test(orderId)) {
    return mobileError(400, "BAD_REQUEST", "Invalid order ID.");
  }

  try {
    const delivery = await d.resendOrderTicketEmail({
      orderId,
      actorUserId: auth.user.id,
      actorRole: auth.user.primaryRole ?? "ADMIN",
    });
    return mobileOk({ delivery }, 201);
  } catch (err) {
    const code = err instanceof Error ? err.message : "";
    if (code === "ORDER_NOT_FOUND") {
      return mobileError(404, "NOT_FOUND", "Order not found.");
    }
    if (code === "ORDER_NOT_ISSUED") {
      return mobileError(
        400,
        "BAD_REQUEST",
        "Ticket email can only be resent for verified orders with issued tickets."
      );
    }
    if (code === "NO_CUSTOMER_EMAIL") {
      return mobileError(
        400,
        "BAD_REQUEST",
        "No customer email address is recorded for this order."
      );
    }
    if (code === "DELIVERY_ALREADY_IN_PROGRESS") {
      return mobileError(
        409,
        "CONFLICT",
        "A ticket email delivery is already queued or in progress for this order."
      );
    }
    return mobileError(
      500,
      "INTERNAL_ERROR",
      "Unable to queue ticket email resend."
    );
  }
}

export async function handleMobileAdminOrderWhatsAppGet(
  request: { headers: Headers },
  orderId: string,
  deps?: Partial<Phase5Dependencies>
): Promise<Response> {
  const d = { ...defaultPhase5Deps(), ...deps };
  const auth = await authenticateWithRoles(
    request.headers,
    ["SUPER_ADMIN", "ADMIN", "SELLER"],
    d
  );
  if (!auth.ok) return auth.response;

  const userLimit = await d.rateLimit({
    scope: "mobile_order_whatsapp_prepare",
    identifier: auth.user.id,
    maxAttempts: 30,
    windowSeconds: 60,
  });
  if (!userLimit.allowed) {
    return mobileError(429, "RATE_LIMITED", "Too many WhatsApp delivery requests.");
  }

  if (!UUID_RE.test(orderId)) {
    return mobileError(400, "BAD_REQUEST", "Invalid order ID.");
  }

  try {
    const whatsapp = await d.prepareOrderWhatsAppDelivery({
      orderId,
      actorUserId: auth.user.id,
      actorRoles: auth.user.roles,
    });
    return mobileOk({ whatsapp });
  } catch (err) {
    const code = err instanceof Error ? err.message : "";
    if (code === "ORDER_NOT_FOUND") {
      return mobileError(404, "NOT_FOUND", "Order not found.");
    }
    if (code === "OWNERSHIP_DENIED") {
      return mobileError(
        403,
        "FORBIDDEN",
        "You are not authorized to prepare delivery for this order."
      );
    }
    if (code === "ORDER_NOT_ISSUED") {
      return mobileError(
        400,
        "BAD_REQUEST",
        "WhatsApp delivery is only available after tickets are issued."
      );
    }
    return mobileError(
      500,
      "INTERNAL_ERROR",
      "Unable to prepare WhatsApp ticket delivery."
    );
  }
}
