import { checkScopedRateLimit } from "../security/rateLimit.ts";
import {
  type ExportFormat,
  type ExportResource,
  type ExportDataset,
  buildDashboardDataset,
  buildPaymentsDataset,
  buildOrdersDataset,
  buildTicketsDataset,
  buildCustomersDataset,
  buildSellersDataset,
  generateCsv,
  generateExcel,
  generatePdf,
  generateJson,
  generateExportFilename,
  formatInr,
  type PaymentExportRow,
  type OrderExportRow,
  type TicketExportRow,
  type CustomerExportRow,
  type SellerExportRow,
  type DashboardMetricRow,
} from "./index.ts";

export const EXPORT_MAX_LIMITS = {
  payments: 5000,
  orders: 5000,
  tickets: 10000,
  customers: 5000,
  sellers: 5000,
} as const;

type AnyDataset =
  | ExportDataset<DashboardMetricRow>
  | ExportDataset<PaymentExportRow>
  | ExportDataset<OrderExportRow>
  | ExportDataset<TicketExportRow>
  | ExportDataset<CustomerExportRow>
  | ExportDataset<SellerExportRow>;

export interface AdminExportHandlerDeps {
  getCurrentUser: () => Promise<{ id: string } | null>;
  isProfileActive: (userId: string) => Promise<boolean>;
  isStaff: (userId: string) => Promise<boolean>;
  isExportFeatureEnabled: () => boolean;
  loadDataset: (resource: ExportResource, statusParam?: string) => Promise<AnyDataset>;
  recordAuditLog: (entry: {
    actorUserId: string;
    resource: ExportResource;
    format: ExportFormat;
    rowCount: number;
    statusFilter?: string;
  }) => Promise<void>;
}

function createDefaultExportDeps(): AdminExportHandlerDeps {
  return {
    async getCurrentUser() {
      const { getCurrentUser } = await import("../auth/server");
      const user = await getCurrentUser();
      return user ? { id: user.id } : null;
    },
    async isProfileActive(userId: string) {
      const { createSupabaseAdminClient } = await import("../supabase/admin");
      const db = createSupabaseAdminClient();
      const { data, error } = await db
        .from("profiles")
        .select("is_active")
        .eq("id", userId)
        .maybeSingle();
      return !error && data?.is_active === true;
    },
    async isStaff(userId: string) {
      const { createSupabaseAdminClient } = await import("../supabase/admin");
      const db = createSupabaseAdminClient();
      const { data, error } = await db.rpc("is_staff", { p_user_id: userId });
      return !error && data === true;
    },
    isExportFeatureEnabled() {
      // Dynamic require-free sync default matches featureFlags.ts
      return process.env.ENABLE_DETAILED_AUDIT_EXPORT !== "false";
    },
    async loadDataset(resource: ExportResource, statusParam?: string): Promise<AnyDataset> {
      const { createSupabaseAdminClient } = await import("../supabase/admin");
      const db = createSupabaseAdminClient();

      if (resource === "dashboard") {
        const [campaignResult, paymentsResult, ordersResult, sellersResult] = await Promise.all([
          db
            .from("campaigns")
            .select("total_ticket_limit, sold_ticket_count, ticket_price_paise, status, name")
            .eq("public_id", "ssfi-fundraising-lucky-draw")
            .maybeSingle(),
          db.from("payments").select("status, amount_paise"),
          db.from("orders").select("id", { count: "exact", head: true }),
          db.from("sellers").select("id", { count: "exact", head: true }).eq("is_active", true),
        ]);

        if (campaignResult.error || paymentsResult.error || ordersResult.error || sellersResult.error) {
          throw (
            campaignResult.error ||
            paymentsResult.error ||
            ordersResult.error ||
            sellersResult.error
          );
        }

        const campaign = campaignResult.data;
        const payments = (paymentsResult.data || []) as { status: string; amount_paise: number }[];
        const verifiedPayments = payments.filter((p) => p.status === "VERIFIED");
        const submittedPayments = payments.filter((p) => p.status === "SUBMITTED");
        const verifiedPaise = verifiedPayments.reduce((acc, p) => acc + p.amount_paise, 0);

        const totalLimit = campaign?.total_ticket_limit ?? 1000;
        const soldCount = campaign?.sold_ticket_count ?? 0;
        const remainingCount = Math.max(0, totalLimit - soldCount);
        const percentageSold = Math.min(100, Math.round((soldCount / totalLimit) * 100));

        const rows: DashboardMetricRow[] = [
          { metric: "Campaign Name", value: campaign?.name || "SSFI Fundraising Lucky Draw 2026", notes: "Official SSFI campaign title" },
          { metric: "Campaign Status", value: campaign?.status || "ACTIVE", notes: "Live fundraising status" },
          { metric: "Ticket Price", value: formatInr(campaign?.ticket_price_paise ?? 50000), notes: "Fixed unit price per ticket" },
          { metric: "Total Ticket Quota", value: totalLimit.toLocaleString("en-IN"), notes: "Maximum authorized ticket allocation" },
          { metric: "Verified Tickets Sold", value: soldCount.toLocaleString("en-IN"), notes: "Allocated to verified customer orders" },
          { metric: "Remaining Available Tickets", value: remainingCount.toLocaleString("en-IN"), notes: "Unsold tickets remaining in pool" },
          { metric: "Quota Fulfillment (%)", value: `${percentageSold}%`, notes: "Percent of campaign capacity issued" },
          { metric: "Total Verified Revenue", value: formatInr(verifiedPaise), notes: "Reconciled bank collections to date" },
          { metric: "Verified Payment Count", value: verifiedPayments.length.toLocaleString("en-IN"), notes: "Approved payments with tickets issued" },
          { metric: "Pending Payment Submissions", value: submittedPayments.length.toLocaleString("en-IN"), notes: "Awaiting staff UTR verification" },
          { metric: "Total Customer Orders", value: (ordersResult.count || 0).toLocaleString("en-IN"), notes: "Customer orders initiated online" },
          { metric: "Active Registered Sellers", value: (sellersResult.count || 0).toLocaleString("en-IN"), notes: "Fundraisers actively generating referrals" },
        ];
        return buildDashboardDataset(rows);
      }

      if (resource === "payments") {
        let query = db
          .from("payments")
          .select(
            "id, status, amount_paise, utr_reference, submitted_at, verified_at, orders(order_number, customers(full_name, whatsapp_number, phone, email), sellers:sellers!orders_snapshot_seller_id_fkey(display_name, seller_code), operational_seller:sellers!orders_seller_id_fkey(display_name, seller_code))"
          )
          .order("submitted_at", { ascending: false })
          .limit(EXPORT_MAX_LIMITS.payments);

        if (statusParam && statusParam !== "ALL") {
          query = query.eq("status", statusParam);
        }

        const { data, error } = await query;
        if (error) throw error;
        const rows = (data || []) as unknown as PaymentExportRow[];
        const ds = buildPaymentsDataset(rows, statusParam);
        if (rows.length >= EXPORT_MAX_LIMITS.payments) {
          ds.metadata = {
            ...ds.metadata,
            isTruncated: true,
            limit: EXPORT_MAX_LIMITS.payments,
            warning: `Export hit maximum safety limit of ${EXPORT_MAX_LIMITS.payments} records.`,
          };
        }
        return ds;
      }

      if (resource === "orders") {
        let query = db
          .from("orders")
          .select(
            "id, order_number, quantity, unit_price_paise, total_amount_paise, status, created_at, customers(full_name, phone, whatsapp_number, email), sellers!orders_seller_id_fkey(display_name, seller_code)"
          )
          .order("created_at", { ascending: false })
          .limit(EXPORT_MAX_LIMITS.orders);

        if (statusParam && statusParam !== "ALL") {
          query = query.eq("status", statusParam);
        }

        const { data, error } = await query;
        if (error) throw error;
        const rows = (data || []) as unknown as OrderExportRow[];
        const ds = buildOrdersDataset(rows);
        if (rows.length >= EXPORT_MAX_LIMITS.orders) {
          ds.metadata = {
            ...ds.metadata,
            isTruncated: true,
            limit: EXPORT_MAX_LIMITS.orders,
            warning: `Export hit maximum safety limit of ${EXPORT_MAX_LIMITS.orders} records.`,
          };
        }
        return ds;
      }

      if (resource === "tickets") {
        const { data, error } = await db
          .from("tickets")
          .select(
            "id, ticket_number, status, issued_at, orders(order_number), customers(full_name, phone, whatsapp_number), sellers(display_name, seller_code)"
          )
          .order("ticket_number", { ascending: true })
          .limit(EXPORT_MAX_LIMITS.tickets);

        if (error) throw error;
        const rows = (data || []) as unknown as TicketExportRow[];
        const ds = buildTicketsDataset(rows);
        if (rows.length >= EXPORT_MAX_LIMITS.tickets) {
          ds.metadata = {
            ...ds.metadata,
            isTruncated: true,
            limit: EXPORT_MAX_LIMITS.tickets,
            warning: `Export hit maximum safety limit of ${EXPORT_MAX_LIMITS.tickets} records.`,
          };
        }
        return ds;
      }

      if (resource === "customers") {
        const { data, error } = await db
          .from("customers")
          .select("id, full_name, phone, whatsapp_number, email, created_at")
          .order("created_at", { ascending: false })
          .limit(EXPORT_MAX_LIMITS.customers);

        if (error) throw error;
        const rows = (data || []) as unknown as CustomerExportRow[];
        const ds = buildCustomersDataset(rows);
        if (rows.length >= EXPORT_MAX_LIMITS.customers) {
          ds.metadata = {
            ...ds.metadata,
            isTruncated: true,
            limit: EXPORT_MAX_LIMITS.customers,
            warning: `Export hit maximum safety limit of ${EXPORT_MAX_LIMITS.customers} records.`,
          };
        }
        return ds;
      }

      const { data, error } = await db
        .from("sellers")
        .select("id, seller_code, display_name, is_active, created_at")
        .order("created_at", { ascending: false })
        .limit(EXPORT_MAX_LIMITS.sellers);

      if (error) throw error;
      const rows = (data || []) as unknown as SellerExportRow[];
      const ds = buildSellersDataset(rows);
      if (rows.length >= EXPORT_MAX_LIMITS.sellers) {
        ds.metadata = {
          ...ds.metadata,
          isTruncated: true,
          limit: EXPORT_MAX_LIMITS.sellers,
          warning: `Export hit maximum safety limit of ${EXPORT_MAX_LIMITS.sellers} records.`,
        };
      }
      return ds;
    },
    async recordAuditLog(entry) {
      const { createSupabaseAdminClient } = await import("../supabase/admin");
      const db = createSupabaseAdminClient();
      await db.from("audit_logs").insert({
        actor_user_id: entry.actorUserId,
        action: "ADMIN_EXPORT_DOWNLOADED",
        entity_type: "export",
        metadata: {
          resource: entry.resource,
          format: entry.format,
          row_count: entry.rowCount,
          status_filter: entry.statusFilter ?? "ALL",
        },
      });
    },
  };
}

/**
 * Authoritative handler for `GET /api/admin/export`.
 * Enforces:
 *   - Authenticated active staff (`SUPER_ADMIN`, `ADMIN`, `FUNDRAISING_MANAGER`)
 *   - Feature policy gate (`ENABLE_DETAILED_AUDIT_EXPORT`)
 *   - `user.id`-keyed scoped rate limiting (fail-closed in production if Upstash unavailable)
 *   - Non-PII `ADMIN_EXPORT_DOWNLOADED` audit trail
 *   - Fully sanitized `500` error responses
 */
export async function handleAdminExportGet(
  request: { url: string },
  customDeps?: Partial<AdminExportHandlerDeps>
): Promise<Response> {
  const defaults = createDefaultExportDeps();
  const deps: AdminExportHandlerDeps = { ...defaults, ...customDeps };

  // 1. Strict Server-Side Authentication & Active Staff Verification
  const user = await deps.getCurrentUser();
  if (!user) {
    return Response.json({ error: "Authentication required" }, { status: 401 });
  }

  const [profileActive, isStaff] = await Promise.all([
    deps.isProfileActive(user.id),
    deps.isStaff(user.id),
  ]);

  if (!profileActive || !isStaff) {
    return Response.json(
      { error: "Forbidden: Administrative role required to export data." },
      { status: 403 }
    );
  }

  if (!deps.isExportFeatureEnabled()) {
    return Response.json(
      { error: "Detailed audit export is currently disabled by system policy." },
      { status: 403 }
    );
  }

  // 1b. Rate limiting keyed strictly on trusted server-side user.id (fail-closed in production)
  const rateLimit = await checkScopedRateLimit({
    scope: "admin_export",
    identifier: user.id,
    maxAttempts: 20,
    windowSeconds: 900,
    failClosedIfUnavailable: true,
  });

  if (!rateLimit.allowed) {
    if (rateLimit.reason === "SERVICE_UNAVAILABLE") {
      return Response.json(
        { error: "Export rate limiting is temporarily unavailable. Please try again shortly." },
        {
          status: 503,
          headers: {
            "Retry-After": String(rateLimit.retryAfterSeconds ?? 60),
            "Cache-Control": "no-store",
          },
        }
      );
    }
    return Response.json(
      { error: "Export rate limit exceeded. Please wait before requesting another export." },
      {
        status: 429,
        headers: {
          "Retry-After": String(rateLimit.retryAfterSeconds ?? 900),
          "Cache-Control": "no-store",
        },
      }
    );
  }

  // 2. Parse Query Parameters
  const { searchParams } = new URL(request.url);
  const resource = searchParams.get("resource") as ExportResource;
  const format = (searchParams.get("format") || "xlsx").toLowerCase() as ExportFormat;
  const statusParam = searchParams.get("status") || undefined;

  const validResources: ExportResource[] = [
    "dashboard",
    "payments",
    "orders",
    "tickets",
    "customers",
    "sellers",
  ];
  const validFormats: ExportFormat[] = ["xlsx", "csv", "pdf", "json"];

  if (!validResources.includes(resource)) {
    return Response.json(
      { error: `Invalid resource. Allowed: ${validResources.join(", ")}` },
      { status: 400 }
    );
  }

  if (!validFormats.includes(format)) {
    return Response.json(
      { error: `Invalid format. Allowed: ${validFormats.join(", ")}` },
      { status: 400 }
    );
  }

  try {
    const dataset = await deps.loadDataset(resource, statusParam);

    const filename = generateExportFilename(resource, format);
    const exportDataset = dataset as unknown as ExportDataset<unknown>;
    let buffer: Uint8Array;
    let contentType: string;

    switch (format) {
      case "xlsx":
        buffer = await generateExcel(exportDataset);
        contentType = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet";
        break;
      case "csv":
        buffer = generateCsv(exportDataset);
        contentType = "text/csv; charset=utf-8";
        break;
      case "pdf":
        buffer = generatePdf(exportDataset);
        contentType = "application/pdf";
        break;
      case "json":
        buffer = generateJson(exportDataset);
        contentType = "application/json; charset=utf-8";
        break;
    }

    // REV-2C-06: Record non-PII export audit log
    try {
      await deps.recordAuditLog({
        actorUserId: user.id,
        resource,
        format,
        rowCount: exportDataset.data.length,
        statusFilter: statusParam,
      });
    } catch {
      console.warn("[Export Route] Non-fatal audit log insert failure.", { resource, format });
    }

    return new Response(buffer as unknown as BodyInit, {
      status: 200,
      headers: {
        "Content-Type": contentType,
        "Content-Disposition": `attachment; filename="${filename}"`,
        "X-Content-Type-Options": "nosniff",
        "Cache-Control": "no-store, no-cache, must-revalidate, proxy-revalidate",
        "Pragma": "no-cache",
        "Expires": "0",
      },
    });
  } catch (err: unknown) {
    const errorObj = err as { code?: string; name?: string } | undefined;
    console.error("[Export Route Error]", {
      resource,
      format,
      code: errorObj?.code ?? errorObj?.name ?? "INTERNAL_ERROR",
    });
    return Response.json(
      {
        error: "Failed to generate export file. Please try again or contact system administration.",
      },
      { status: 500 }
    );
  }
}
