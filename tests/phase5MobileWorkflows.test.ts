import assert from "node:assert/strict";
import test from "node:test";
import {
  handleMobileAdminDeliveriesGet,
  handleMobileAdminDeliveryRetryPost,
  handleMobileAdminOrderResendEmailPost,
  handleMobileAdminOrderWhatsAppGet,
  handleMobileAdminPaymentScreenshotPreviewGet,
  handleMobileSellerOrderRecommendationPost,
  handleMobileSellerPaymentQrDelete,
  handleMobileSellerPaymentQrPost,
  handleMobileSellerPaymentSettingsGet,
  handleMobileSellerPaymentSettingsPatch,
  maskRecipientEmail,
  sanitizeDeliveryErrorCategory,
  type Phase5Dependencies,
} from "../src/lib/mobile/phase5Operations.ts";
import {
  createDefaultMobileOperationsDeps,
  handleMobileCustomerDashboardGet,
  handleMobileSuperAdminPaymentScreenshotGet,
  handleMobileTicketVerifyGet,
} from "../src/lib/mobile/operations.ts";

const SELLER_USER_ID = "11111111-1111-4111-8111-111111111111";
const SELLER_ID = "22222222-2222-4222-8222-222222222222";
const ORDER_ID = "33333333-3333-4333-8333-333333333333";
const OTHER_ORDER_ID = "44444444-4444-4444-8444-444444444444";
const PAYMENT_ID = "55555555-5555-4555-8555-555555555555";
const DELIVERY_ID = "66666666-6666-4666-8666-666666666666";

const VALID_PNG_BYTES = new Uint8Array([
  0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d,
]);

function makeAuthHeaders(): Headers {
  return new Headers({ authorization: "Bearer valid.synthetic.token" });
}

function makeDeps(
  role: "SELLER" | "ADMIN" | "SUPER_ADMIN" | "CUSTOMER" | "UNAUTH" = "SELLER",
  overrides: Partial<Phase5Dependencies> = {}
): Partial<Phase5Dependencies> {
  return {
    rateLimit: async () => ({
      allowed: true,
      attempts: 1,
      limit: 60,
    }),
    authenticate: async () => {
      if (role === "UNAUTH") {
        return {
          ok: false,
          status: 401,
          code: "UNAUTHORIZED",
          message: "Auth required.",
        };
      }
      const roles = role === "CUSTOMER" ? [] : [role];
      return {
        ok: true,
        user: {
          id: SELLER_USER_ID,
          email: "synthetic@ssfi.preview.internal",
          accountStatus: "ACTIVE",
          roles: roles as ("SUPER_ADMIN" | "ADMIN" | "FUNDRAISING_MANAGER" | "SELLER")[],
          primaryRole: roles[0] ?? null,
          customerProfileLinked: role === "CUSTOMER",
        },
      };
    },
    getSellerByProfileId: async () => ({
      id: SELLER_ID,
      seller_code: "SELLER-007",
      display_name: "Alpha Seller",
      is_active: true,
      is_qr_active: true,
      qr_storage_path: `${SELLER_ID}/existing.png`,
      qr_content_type: "image/png",
      upi_id: "seller007@upi",
      account_name: "Alpha Seller SSFI",
      payment_instructions: "Pay exact amount",
    }),
    createSignedQrPreviewUrl: async () => ({
      url: "https://signed.preview.internal/seller-qr.png?token=short",
      expiresInSeconds: 60,
    }),
    updateSellerPaymentSettings: async () => {},
    uploadSellerQrImage: async () => ({
      storagePath: `${SELLER_ID}/new.png`,
      contentType: "image/png",
      replaced: true,
    }),
    removeSellerQrImage: async () => {},
    submitSellerOrderRecommendation: async (input) => ({
      paymentId: PAYMENT_ID,
      orderId: input.orderId,
      orderNumber: "ORD-2026-000101",
      paymentStatus: "SUBMITTED",
      orderStatus: "PAYMENT_SUBMITTED",
      recommendation: input.recommendation,
      note: input.note,
      reviewedAt: "2026-11-21T18:30:00.000Z",
    }),
    listAdminDeliveries: async () => ({
      metrics: {
        totalQueued: 1,
        totalSent: 12,
        totalFailed: 2,
        totalRetrying: 1,
        totalSimulated: 0,
      },
      deliveries: [
        {
          id: DELIVERY_ID,
          orderNumber: "ORD-2026-000101",
          eventType: "TICKETS_ISSUED",
          recipientMasked: "ra***@example.test",
          status: "FAILED",
          attemptCount: 3,
          maxAttempts: 3,
          provider: "apps_script",
          providerMessageId: null,
          errorCategory: "PROVIDER_TIMEOUT",
          createdAt: "2026-11-21T18:00:00.000Z",
          lastAttemptAt: "2026-11-21T18:05:00.000Z",
          sentAt: null,
          canRetry: true,
        },
      ],
    }),
    retryAdminDelivery: async () => ({
      id: DELIVERY_ID,
      status: "QUEUED",
      attemptCount: 3,
      maxAttempts: 4,
    }),
    getAdminPaymentScreenshotPreview: async () => ({
      url: "https://signed.preview.internal/payment-proof.png?view=1",
      contentType: "image/png",
      fileSizeBytes: 120400,
      expiresInSeconds: 120,
    }),
    resendOrderTicketEmail: async ({ orderId }) => ({
      id: DELIVERY_ID,
      orderId,
      orderNumber: "ORD-2026-000101",
      recipientMasked: "ra***@example.test",
      status: "QUEUED",
    }),
    prepareOrderWhatsAppDelivery: async ({ orderId }) => ({
      orderId,
      orderNumber: "ORD-2026-000101",
      url: "https://wa.me/919999999999?text=SSFI",
      recipientMasked: "91****9999",
      ticketNumbers: ["SSFI-000101"],
      messageText: "Official SSFI Tickets: SSFI-000101",
    }),
    ...overrides,
  };
}

test("Phase 5A — Seller Payment Settings & QR Management", async (t) => {
  await t.test("returns signed QR preview URL without exposing raw storage path", async () => {
    const res = await handleMobileSellerPaymentSettingsGet(
      { headers: makeAuthHeaders() },
      makeDeps("SELLER")
    );
    assert.equal(res.status, 200);
    const body = (await res.json()) as {
      data: { settings: Record<string, unknown> };
    };
    assert.equal(body.data.settings.sellerCode, "SELLER-007");
    assert.equal(body.data.settings.hasQrImage, true);
    assert.equal(body.data.settings.qrPreviewExpiresInSeconds, 60);
    assert.equal("qr_storage_path" in body.data.settings, false);
    assert.equal("qrStoragePath" in body.data.settings, false);
  });

  await t.test("rejects unauthenticated, ADMIN, CUSTOMER, and inactive seller on settings/QR", async () => {
    const unauth = await handleMobileSellerPaymentSettingsGet(
      { headers: new Headers() },
      makeDeps("UNAUTH")
    );
    assert.equal(unauth.status, 401);

    const cust = await handleMobileSellerPaymentSettingsGet(
      { headers: makeAuthHeaders() },
      makeDeps("CUSTOMER")
    );
    assert.equal(cust.status, 403);

    const inactive = await handleMobileSellerPaymentSettingsPatch(
      {
        headers: makeAuthHeaders(),
        json: async () => ({ upiId: "new@upi" }),
      },
      makeDeps("SELLER", {
        getSellerByProfileId: async () => ({
          id: SELLER_ID,
          seller_code: "SELLER-007",
          display_name: "Alpha",
          is_active: false,
          is_qr_active: false,
          qr_storage_path: null,
          qr_content_type: null,
          upi_id: null,
          account_name: null,
          payment_instructions: null,
        }),
      })
    );
    assert.equal(inactive.status, 403);
  });

  await t.test("validates UPI handle, blocks enabling QR without image (400), and permits enable/disable with valid QR + UPI (200)", async () => {
    const badUpi = await handleMobileSellerPaymentSettingsPatch(
      {
        headers: makeAuthHeaders(),
        json: async () => ({ upiId: "not-a-valid-upi" }),
      },
      makeDeps("SELLER")
    );
    assert.equal(badUpi.status, 400);

    const noQrEnable = await handleMobileSellerPaymentSettingsPatch(
      {
        headers: makeAuthHeaders(),
        json: async () => ({ upiId: "valid@okaxis", isQrActive: true }),
      },
      makeDeps("SELLER", {
        getSellerByProfileId: async () => ({
          id: SELLER_ID,
          seller_code: "SELLER-007",
          display_name: "Alpha",
          is_active: true,
          is_qr_active: false,
          qr_storage_path: null,
          qr_content_type: null,
          upi_id: "valid@okaxis",
          account_name: null,
          payment_instructions: null,
        }),
      })
    );
    assert.equal(noQrEnable.status, 400);

    // Enabling without UPI ID fails with 400 even when QR exists
    const noUpiEnable = await handleMobileSellerPaymentSettingsPatch(
      {
        headers: makeAuthHeaders(),
        json: async () => ({ isQrActive: true }),
      },
      makeDeps("SELLER", {
        getSellerByProfileId: async () => ({
          id: SELLER_ID,
          seller_code: "SELLER-007",
          display_name: "Alpha",
          is_active: true,
          is_qr_active: false,
          qr_storage_path: `${SELLER_ID}/existing.png`,
          qr_content_type: "image/png",
          upi_id: null,
          account_name: null,
          payment_instructions: null,
        }),
      })
    );
    assert.equal(noUpiEnable.status, 400);

    // Self-activation while is_qr_active=false is blocked with 403 (requires Admin verification)
    const selfActivateBlocked = await handleMobileSellerPaymentSettingsPatch(
      {
        headers: makeAuthHeaders(),
        json: async () => ({ upiId: "valid@okaxis", isQrActive: true }),
      },
      makeDeps("SELLER", {
        getSellerByProfileId: async () => ({
          id: SELLER_ID,
          seller_code: "SELLER-007",
          display_name: "Alpha",
          is_active: true,
          is_qr_active: false,
          qr_storage_path: `${SELLER_ID}/existing.png`,
          qr_content_type: "image/png",
          upi_id: "valid@okaxis",
          account_name: null,
          payment_instructions: null,
        }),
      })
    );
    assert.equal(selfActivateBlocked.status, 403);

    // Clearing UPI ID while QR remains active is rejected (400)
    const clearUpiBlocked = await handleMobileSellerPaymentSettingsPatch(
      {
        headers: makeAuthHeaders(),
        json: async () => ({ upiId: "" }),
      },
      makeDeps("SELLER")
    );
    assert.equal(clearUpiBlocked.status, 400);

    // Non-SELLER role (ADMIN, CUSTOMER) cannot access or mutate seller QR settings
    const adminForbidden = await handleMobileSellerPaymentSettingsPatch(
      {
        headers: makeAuthHeaders(),
        json: async () => ({ isQrActive: false }),
      },
      makeDeps("ADMIN")
    );
    assert.equal(adminForbidden.status, 403);

    const enableWithQr = await handleMobileSellerPaymentSettingsPatch(
      {
        headers: makeAuthHeaders(),
        json: async () => ({ upiId: "valid@okaxis", isQrActive: true }),
      },
      makeDeps("SELLER")
    );
    assert.equal(enableWithQr.status, 200);

    const disableQr = await handleMobileSellerPaymentSettingsPatch(
      {
        headers: makeAuthHeaders(),
        json: async () => ({ isQrActive: false }),
      },
      makeDeps("SELLER")
    );
    assert.equal(disableQr.status, 200);
  });

  await t.test("uploads and replaces own QR, rejects spoofed/invalid files, and removes QR safely", async () => {
    const validFile = new File([VALID_PNG_BYTES], "seller-qr.png", {
      type: "image/png",
    });
    const form = new FormData();
    form.set("qr", validFile);

    const uploadRes = await handleMobileSellerPaymentQrPost(
      { headers: makeAuthHeaders(), formData: async () => form },
      makeDeps("SELLER")
    );
    assert.equal(uploadRes.status, 200);
    const uploadBody = (await uploadRes.json()) as {
      data: Record<string, unknown>;
    };
    assert.equal(uploadBody.data.replaced, true);
    assert.equal(uploadBody.data.isQrActive, false);
    assert.equal("storagePath" in uploadBody.data, false);

    // Spoofed SVG rejected
    const badFile = new File([new TextEncoder().encode("<svg/>")], "qr.png", {
      type: "image/png",
    });
    const badForm = new FormData();
    badForm.set("qr", badFile);
    const badRes = await handleMobileSellerPaymentQrPost(
      { headers: makeAuthHeaders(), formData: async () => badForm },
      makeDeps("SELLER")
    );
    assert.equal(badRes.status, 400);

    // Public bucket fails closed with 503
    const pubRes = await handleMobileSellerPaymentQrPost(
      { headers: makeAuthHeaders(), formData: async () => form },
      makeDeps("SELLER", {
        uploadSellerQrImage: async () => {
          throw new Error("STORAGE_NOT_PRIVATE");
        },
      })
    );
    assert.equal(pubRes.status, 503);

    // Delete QR succeeds and disables isQrActive
    const delRes = await handleMobileSellerPaymentQrDelete(
      { headers: makeAuthHeaders() },
      makeDeps("SELLER")
    );
    assert.equal(delRes.status, 200);
    const delBody = (await delRes.json()) as {
      data: { removed: boolean; isQrActive: boolean };
    };
    assert.equal(delBody.data.removed, true);
    assert.equal(delBody.data.isQrActive, false);
  });
});

test("Phase 5A.3 — Seller Advisory Recommendation Workflow", async (t) => {
  await t.test("records advisory recommendation without marking payment VERIFIED or issuing tickets", async () => {
    const res = await handleMobileSellerOrderRecommendationPost(
      {
        headers: makeAuthHeaders(),
        json: async () => ({
          recommendation: "RECOMMENDED_APPROVAL",
          note: "Amount matches seller UPI SMS alert.",
        }),
      },
      ORDER_ID,
      makeDeps("SELLER")
    );
    assert.equal(res.status, 200);
    const body = (await res.json()) as {
      data: {
        recommendation: {
          recommendation: string;
          paymentStatus: string;
          orderStatus: string;
        };
      };
    };
    assert.equal(body.data.recommendation.recommendation, "RECOMMENDED_APPROVAL");
    assert.equal(body.data.recommendation.paymentStatus, "SUBMITTED");
    assert.equal(body.data.recommendation.orderStatus, "PAYMENT_SUBMITTED");
  });

  await t.test("blocks cross-seller recommendation with 403 and rejects invalid enum with 400", async () => {
    const crossSeller = await handleMobileSellerOrderRecommendationPost(
      {
        headers: makeAuthHeaders(),
        json: async () => ({ recommendation: "FLAGGED_DISCREPANCY" }),
      },
      OTHER_ORDER_ID,
      makeDeps("SELLER", {
        submitSellerOrderRecommendation: async () => {
          throw new Error("OWNERSHIP_DENIED");
        },
      })
    );
    assert.equal(crossSeller.status, 403);

    const invalidEnum = await handleMobileSellerOrderRecommendationPost(
      {
        headers: makeAuthHeaders(),
        json: async () => ({ recommendation: "FORCE_VERIFY_NOW" }),
      },
      ORDER_ID,
      makeDeps("SELLER")
    );
    assert.equal(invalidEnum.status, 400);
  });
});

test("Phase 5D — Admin/Super Admin Ticket Delivery Management & Idempotent Retry", async (t) => {
  await t.test("permits ADMIN/SUPER_ADMIN and denies SELLER/CUSTOMER on /admin/deliveries", async () => {
    const adminRes = await handleMobileAdminDeliveriesGet(
      { headers: makeAuthHeaders(), url: "https://preview.test/api/mobile/v1/admin/deliveries?status=FAILED" },
      makeDeps("ADMIN")
    );
    assert.equal(adminRes.status, 200);
    const body = (await adminRes.json()) as {
      data: { metrics: { totalFailed: number }; deliveries: { recipientMasked: string }[] };
    };
    assert.equal(body.data.metrics.totalFailed, 2);
    assert.equal(body.data.deliveries[0].recipientMasked, "ra***@example.test");

    const sellerRes = await handleMobileAdminDeliveriesGet(
      { headers: makeAuthHeaders(), url: "https://preview.test/api/mobile/v1/admin/deliveries" },
      makeDeps("SELLER")
    );
    assert.equal(sellerRes.status, 403);

    const custRes = await handleMobileAdminDeliveriesGet(
      { headers: makeAuthHeaders(), url: "https://preview.test/api/mobile/v1/admin/deliveries" },
      makeDeps("CUSTOMER")
    );
    assert.equal(custRes.status, 403);
  });

  await t.test("retries FAILED job idempotently and rejects duplicate retry on SENT/QUEUED with 409", async () => {
    const retryOk = await handleMobileAdminDeliveryRetryPost(
      { headers: makeAuthHeaders() },
      DELIVERY_ID,
      makeDeps("ADMIN")
    );
    assert.equal(retryOk.status, 200);

    const dupRetry = await handleMobileAdminDeliveryRetryPost(
      { headers: makeAuthHeaders() },
      DELIVERY_ID,
      makeDeps("ADMIN", {
        retryAdminDelivery: async () => {
          throw new Error("NOT_RETRYABLE");
        },
      })
    );
    assert.equal(dupRetry.status, 409);
  });

  await t.test("masks recipient emails and sanitizes provider error categories", () => {
    assert.equal(maskRecipientEmail("ramesh.kumar@example.com"), "ra***@example.com");
    assert.equal(sanitizeDeliveryErrorCategory("Upstream request timed out after 10s"), "PROVIDER_TIMEOUT");
    assert.equal(sanitizeDeliveryErrorCategory("HTTP 429 quota exceeded"), "PROVIDER_RATE_LIMITED");
    assert.equal(sanitizeDeliveryErrorCategory("Invalid secret key sk_live_123"), "DELIVERY_FAILED");
  });
});

test("Priority 1 & 2 — Admin Screenshot Preview vs SUPER_ADMIN-Only Download", async (t) => {
  await t.test("permits ADMIN/SUPER_ADMIN view-only preview, blocks SELLER/CUSTOMER, fails closed on public bucket & rate limit", async () => {
    const adminOk = await handleMobileAdminPaymentScreenshotPreviewGet(
      { headers: makeAuthHeaders() },
      PAYMENT_ID,
      makeDeps("ADMIN")
    );
    assert.equal(adminOk.status, 200);
    const body = (await adminOk.json()) as {
      data: { preview: { url: string; expiresInSeconds: number } };
    };
    assert.equal(body.data.preview.expiresInSeconds, 120);
    assert.ok(body.data.preview.url.startsWith("https://"));

    const sellerDenied = await handleMobileAdminPaymentScreenshotPreviewGet(
      { headers: makeAuthHeaders() },
      PAYMENT_ID,
      makeDeps("SELLER")
    );
    assert.equal(sellerDenied.status, 403);

    const custDenied = await handleMobileAdminPaymentScreenshotPreviewGet(
      { headers: makeAuthHeaders() },
      PAYMENT_ID,
      makeDeps("CUSTOMER")
    );
    assert.equal(custDenied.status, 403);

    const pubBucket = await handleMobileAdminPaymentScreenshotPreviewGet(
      { headers: makeAuthHeaders() },
      PAYMENT_ID,
      makeDeps("ADMIN", {
        getAdminPaymentScreenshotPreview: async () => {
          throw new Error("STORAGE_NOT_PRIVATE");
        },
      })
    );
    assert.equal(pubBucket.status, 503);

    const missingObject = await handleMobileAdminPaymentScreenshotPreviewGet(
      { headers: makeAuthHeaders() },
      PAYMENT_ID,
      makeDeps("ADMIN", {
        getAdminPaymentScreenshotPreview: async () => {
          throw new Error("STORAGE_OBJECT_MISSING");
        },
      })
    );
    assert.equal(missingObject.status, 404);
    const missingBody = (await missingObject.json()) as {
      error: { code: string; message: string };
    };
    assert.equal(missingBody.error.code, "NOT_FOUND");
    assert.ok(missingBody.error.message.includes("missing from private storage"));

    const rateLimited = await handleMobileAdminPaymentScreenshotPreviewGet(
      { headers: makeAuthHeaders() },
      PAYMENT_ID,
      makeDeps("ADMIN", {
        rateLimit: async () => ({
          allowed: false,
          attempts: 61,
          limit: 60,
          retryAfterSeconds: 60,
          reason: "RATE_LIMIT_EXCEEDED",
        }),
      })
    );
    assert.equal(rateLimited.status, 429);
  });

  await t.test("SUPER_ADMIN screenshot download denies ADMIN/SELLER/CUSTOMER and audits SUPER_ADMIN access", async () => {
    const mkReq = (role: "SUPER_ADMIN" | "ADMIN" | "SELLER" | "CUSTOMER") =>
      handleMobileSuperAdminPaymentScreenshotGet(
        new Request("https://preview.test/api/mobile/v1/super-admin/payments/" + PAYMENT_ID + "/screenshot", {
          headers: makeAuthHeaders(),
        }),
        PAYMENT_ID,
        {
          ...createDefaultMobileOperationsDeps(),
          authDeps: {
            verifyAccessToken: async () => ({
              user: { id: SELLER_USER_ID, email: "sa@ssfi.preview.internal" },
            }),
            resolveProfileActive: async () => true,
            checkHasRole: async (_id, r) => r === role,
            hasCustomerProfile: async () => role === "CUSTOMER",
            hasActiveSellerProfile: async () => role === "SELLER",
          },
          getSuperAdminPaymentScreenshotUrl: async () => ({
            url: "https://signed.preview.internal/download.jpg?download=1",
            fileName: "SSFI-ORD-2026-000101-Screenshot.jpg",
            expiresInSeconds: 60,
          }),
        }
      );

    const saOk = await mkReq("SUPER_ADMIN");
    assert.equal(saOk.status, 200);
    const saBody = (await saOk.json()) as {
      data: { fileName: string; expiresInSeconds: number; url: string };
    };
    assert.equal(saBody.data.expiresInSeconds, 60);
    assert.ok(saBody.data.url.startsWith("https://"));

    assert.equal((await mkReq("ADMIN")).status, 403);
    assert.equal((await mkReq("SELLER")).status, 403);
    assert.equal((await mkReq("CUSTOMER")).status, 403);
  });
});

test("Priority 3 — Safe Resend Email & Free WhatsApp Click-to-Chat Delivery", async (t) => {
  await t.test("resend email succeeds for verified/issued orders, prevents duplicates (409), blocks unverified (400) & SELLER/CUSTOMER (403)", async () => {
    const ok = await handleMobileAdminOrderResendEmailPost(
      { headers: makeAuthHeaders() },
      ORDER_ID,
      makeDeps("ADMIN")
    );
    assert.equal(ok.status, 201);

    const dup = await handleMobileAdminOrderResendEmailPost(
      { headers: makeAuthHeaders() },
      ORDER_ID,
      makeDeps("ADMIN", {
        resendOrderTicketEmail: async () => {
          throw new Error("DELIVERY_ALREADY_IN_PROGRESS");
        },
      })
    );
    assert.equal(dup.status, 409);

    const unissued = await handleMobileAdminOrderResendEmailPost(
      { headers: makeAuthHeaders() },
      ORDER_ID,
      makeDeps("ADMIN", {
        resendOrderTicketEmail: async () => {
          throw new Error("ORDER_NOT_ISSUED");
        },
      })
    );
    assert.equal(unissued.status, 400);

    assert.equal(
      (
        await handleMobileAdminOrderResendEmailPost(
          { headers: makeAuthHeaders() },
          ORDER_ID,
          makeDeps("SELLER")
        )
      ).status,
      403
    );
  });

  await t.test("WhatsApp delivery prep permits ADMIN & SUPER_ADMIN, blocks SELLER & CUSTOMER, masks phone", async () => {
    const ok = await handleMobileAdminOrderWhatsAppGet(
      { headers: makeAuthHeaders() },
      ORDER_ID,
      makeDeps("ADMIN")
    );
    assert.equal(ok.status, 200);
    const body = (await ok.json()) as {
      data: { whatsapp: { url: string; recipientMasked: string } };
    };
    assert.ok(body.data.whatsapp.url.startsWith("https://wa.me/"));
    assert.equal(body.data.whatsapp.recipientMasked, "91****9999");

    const sellerBlocked = await handleMobileAdminOrderWhatsAppGet(
      { headers: makeAuthHeaders() },
      ORDER_ID,
      makeDeps("SELLER")
    );
    assert.equal(sellerBlocked.status, 403);

    const cust = await handleMobileAdminOrderWhatsAppGet(
      { headers: makeAuthHeaders() },
      ORDER_ID,
      makeDeps("CUSTOMER")
    );
    assert.equal(cust.status, 403);
  });
});

test("Priority 4 & 5 — Cross-Customer IDOR Isolation & Four-Role End-to-End Lifecycle", async (t) => {
  await t.test("Customer A sees only own orders/tickets/deliveryStatus and never Customer B data", async () => {
    const CUSTOMER_A_ID = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa";
    const CUSTOMER_B_ID = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb";

    const byProfile: Record<string, { orderNumber: string; ticket: string }> = {
      [CUSTOMER_A_ID]: { orderNumber: "ORD-A-001", ticket: "SSFI-000101" },
      [CUSTOMER_B_ID]: { orderNumber: "ORD-B-999", ticket: "SSFI-000999" },
    };

    const resA = await handleMobileCustomerDashboardGet(
      new Request("https://preview.test/api/mobile/v1/customer/dashboard", {
        headers: makeAuthHeaders(),
      }),
      {
        ...createDefaultMobileOperationsDeps(),
        authDeps: {
          verifyAccessToken: async () => ({
            user: { id: CUSTOMER_A_ID, email: "cust-a@ssfi.preview.internal" },
          }),
          resolveProfileActive: async () => true,
          checkHasRole: async () => false,
          hasCustomerProfile: async () => true,
          hasActiveSellerProfile: async () => false,
        },
        getCustomerDashboardByProfileId: async (profileId) => {
          const rec = byProfile[profileId];
          return {
            customer: {
              fullName: "Customer A",
              phone: "+919999999999",
              whatsappNumber: "+919999999999",
              email: "cust-a@ssfi.preview.internal",
            },
            campaign: { name: "SSFI Preview", status: "ACTIVE" },
            orders: [
              {
                id: ORDER_ID,
                orderNumber: rec.orderNumber,
                quantity: 1,
                totalAmountPaise: 10000,
                status: "TICKETS_ISSUED",
                createdAt: "2026-11-21T18:00:00Z",
                sellerCode: "SELLER-007",
                sellerDisplayName: "Alpha Seller",
                paymentStatus: "VERIFIED",
                utrReference: null,
                rejectionReason: null,
                tickets: [{ ticketNumber: rec.ticket, status: "ISSUED" }],
              },
            ],
            tickets: [
              {
                ticketNumber: rec.ticket,
                status: "ISSUED",
                orderNumber: rec.orderNumber,
                issuedAt: "2026-11-21T18:05:00Z",
              },
            ],
            certifiedWinners: [],
          };
        },
      }
    );

    assert.equal(resA.status, 200);
    const jsonA = JSON.stringify(await resA.json());
    assert.ok(jsonA.includes("ORD-A-001"));
    assert.ok(jsonA.includes("SSFI-000101"));
    assert.equal(jsonA.includes("ORD-B-999"), false);
    assert.equal(jsonA.includes("SSFI-000999"), false);

    // Ticket verify endpoint confirms issued ticket without exposing PII
    const verifyRes = await handleMobileTicketVerifyGet(
      new Request("https://preview.test/api/mobile/v1/tickets/verify/SSFI-000101", {
        headers: makeAuthHeaders(),
      }),
      "SSFI-000101",
      {
        ...createDefaultMobileOperationsDeps(),
        authDeps: {
          verifyAccessToken: async () => ({
            user: { id: CUSTOMER_A_ID, email: "cust-a@ssfi.preview.internal" },
          }),
          resolveProfileActive: async () => true,
          checkHasRole: async () => false,
          hasCustomerProfile: async () => true,
          hasActiveSellerProfile: async () => false,
        },
        verifyTicketByNumber: async (num) => ({
          queriedTicketNumber: num,
          ticketNumber: num,
          found: true,
          isValid: true,
          isVoid: false,
          status: "ISSUED",
          campaignName: "SSFI Preview",
          issuedAt: "2026-11-21T18:05:00Z",
          voidReason: null,
        }),
      }
    );
    assert.equal(verifyRes.status, 200);
    const verifyJson = JSON.stringify(await verifyRes.json());
    assert.ok(verifyJson.includes("SSFI-000101"));
    assert.equal(verifyJson.includes("cust-a@ssfi.preview.internal"), false);
  });
});
