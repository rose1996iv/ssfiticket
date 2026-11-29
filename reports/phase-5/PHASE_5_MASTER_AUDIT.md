# SSFI Lucky Draw — Phase 5 Master Repository Audit & Implementation Plan

- **Date:** 2026-11-21
- **Repository:** `F:\PROJECT\Lucky Draw`
- **Branch / HEAD:** `preview/production-mirror` @ `14b516be86abc2f88a625e7531af182b56ddcfed`
- **Preview Supabase Ref:** `jiyuiydzsfydjklosvvq` (Canonical campaign: `0f719dad-4547-4660-aed9-f5c6c7b8ed80` / `ssfi-fundraising-lucky-draw`)
- **Production Supabase Ref:** `fohpqheglxhfdecadhzw` (**STRICTLY OFF-LIMITS**)

---

## 1. Consolidated Four-Role Feature Status Matrix (Pre-Phase 5 Audit)

| Feature | Backend | API | Flutter UI | Security | Tests | Pre-Phase 5 Status |
|---|---|---|---|---|---|---|
| **Auth, Session Restore, `/api/mobile/v1/me` & 4-Role GoRouter Guards** | Exists | Exists | Exists | Bearer JWT + `public.has_role` + SecureStorage | Passing (`52` Flutter + `22` API) | **PASS** |
| **5A.1 Seller Payment Settings (UPI QR Upload/Preview/Replace/Remove, UPI ID, Payee, Instructions, Toggle)** | Schema & `seller-payment-qrs` bucket + `validateSellerPaymentQr` exist | **MISSING** (`/seller/payment-settings` + `/qr`) | **MISSING** (No Payment Settings screen/tab) | Needs `sellers.profile_id = auth.uid()` + `is_active` + magic-byte + signed URL | Missing | **NOT IMPLEMENTED** |
| **5A.3 Seller Advisory Recommendation (`RECOMMENDED_APPROVAL`, `RECOMMENDED_REJECTION`, `FLAGGED_DISCREPANCY`)** | `payments.seller_review_*` columns & CHECK constraint exist | **MISSING** (`POST /seller/orders/[orderId]/recommendation`) | **MISSING** (No Seller recommendation control) | Needs seller ownership + audit log; never verifies payment or issues tickets | Missing | **NOT IMPLEMENTED** |
| **5A.4 Immutable Order Payment Snapshot** | `trg_protect_order_payment_snapshot` trigger exists | Snapshot written at order create | Displays snapshot UPI | DB trigger enforced | Needs explicit Phase 5 regression test | **CONDITIONAL PASS** |
| **5A/4G/4H Seller Manual Sale, Screenshot-Only Proof & UPI QR Panel** | Exists | Exists (`POST /orders`, `/screenshot`, `/payment`) | Exists (`SellerPaymentPanel`) | Ownership + magic-byte + 2MB + private bucket | Passing (`52` Flutter + `22` API) | **PASS** (UPI app launch limited on SIM-less test device) |
| **5B.1–5B.3 Admin Payment Queue, Seller Recommendation Review, Verify & Issue Tickets, Reject, Directory Lookup** | Exists (`verify_payment_and_issue` -> `issue_tickets()`) | Exists (`/admin/summary`, `/payments`, `/decision`, `/lookup`) | Exists (`AdminDashboardScreen`) | ADMIN/SUPER_ADMIN RBAC; SUPER_ADMIN-only screenshot download preserved | Passing | **PASS** |
| **5C Super Admin Governance, Seller Lifecycle, 1st Prize Policy A Dual Auth, Audit Logs, Privileged Screenshot Download** | Exists | Exists (`/super-admin/*`) | Exists (`SuperAdminDashboardScreen`) | Policy A four-eyes, no self-approval, 60s signed URL + audit | Passing | **PASS** (Audit search/filter + delivery monitoring to be added) |
| **5D.1–5D.2 Ticket Delivery Management (Outbox Metrics, Logs, Safe Idempotent Retry)** | `customer_email_outbox` + `src/lib/delivery/outbox.ts` exist | **MISSING** (`GET /admin/deliveries`, `POST /admin/deliveries/[deliveryId]/retry`) | **MISSING** (Placeholder card in Admin & absent in Super Admin) | Needs ADMIN/SUPER_ADMIN RBAC, masked recipients, sanitized errors, idempotent retry | Missing | **NOT IMPLEMENTED** |
| **5D.3 & 5E Customer Complete Experience (KPIs, My Orders, My Tickets + Ticket QR, Email Delivery Status, Draw Results, Help)** | `customer_email_outbox` + `getTicketVerificationUrl` exist | Partial (`GET /customer/dashboard` lacks delivery status summary) | Partial (Lacks Ticket QR dialog/card, delivery status, pending/approved KPIs) | Customer-only isolation (`owns_customer`) | Partial | **CONDITIONAL PASS** |

---

## 2. Schema & Migration Assessment

**Zero new database migrations are required.** All required tables, columns, CHECK constraints, triggers, RLS policies, and private storage buckets already exist in Preview (`jiyuiydzsfydjklosvvq`):
- `public.sellers` (`qr_storage_path`, `qr_content_type`, `upi_id`, `account_name`, `payment_instructions`, `is_qr_active`, `is_active`, `profile_id`)
- Private Storage bucket `seller-payment-qrs` (`public = false`, 2 MB limit, `image/jpeg`, `image/png`, `image/webp`)
- `public.orders` immutable snapshot trigger `trg_protect_order_payment_snapshot`
- `public.payments` (`seller_review_status`, `seller_reviewed_at`, `seller_reviewed_by`, `seller_review_note`)
- `public.customer_email_outbox` (`idempotency_key`, `status`, `attempt_count`, `max_attempts`, `last_attempt_at`, `sent_at`, `provider`, `provider_message_id`, `error_message`)

---

## 3. Prioritized Phase 5 Implementation Checklist

1. **Backend (`/api/mobile/v1/`):**
   - `GET` & `PATCH /api/mobile/v1/seller/payment-settings` — Own seller QR/UPI settings with short-lived (60s) signed preview URL (never exposes raw `qr_storage_path` or public URLs), rate limiting, and audit logs.
   - `POST` & `DELETE /api/mobile/v1/seller/payment-settings/qr` — Own seller UPI QR upload/replace/remove with `validateSellerPaymentQr` magic-byte validation, private `seller-payment-qrs` bucket fail-closed check, orphan cleanup, and audit logs.
   - `POST /api/mobile/v1/seller/orders/[orderId]/recommendation` — Own seller advisory recommendation (`RECOMMENDED_APPROVAL`, `RECOMMENDED_REJECTION`, `FLAGGED_DISCREPANCY`) + optional note; preserves `payments.status = 'SUBMITTED'` (never verifies payment or issues tickets); writes `payment_events` + `audit_logs`.
   - `GET /api/mobile/v1/admin/deliveries` & `POST /api/mobile/v1/admin/deliveries/[deliveryId]/retry` — ADMIN/SUPER_ADMIN outbox metrics (`queued`, `sent`, `failed`, `retrying`, `simulated`), masked-recipient logs, sanitized error categories, and safe idempotent retry (requeues `FAILED`/`RETRY` jobs only, never sends directly from client or duplicates `SENT`/`SENDING` jobs).
   - Enhance `GET /api/mobile/v1/customer/dashboard` to return own-order email delivery status (`deliveries` per order, masked/non-PII, zero internal UUIDs or cross-customer data) and canonical ticket verification URL.
2. **Flutter Mobile (`mobile/`):**
   - **Seller:** Add dedicated **Payment Settings** tab (`SellerPaymentSettingsView`) with QR image preview (from signed URL), upload/replace/remove QR, UPI ID, payee name, payment instructions, active toggle, and save button; add **Seller Advisory Recommendation** controls on `PAYMENT_SUBMITTED` orders in `SellerPaymentPanel`.
   - **Admin:** Add **Deliveries** tab (`AdminDeliveriesView`) with delivery metrics KPIs, status filters, sanitized error display, and safe idempotent Retry button.
   - **Super Admin:** Add audit log search/filter and Ticket Delivery Monitoring summary in `SuperAdminDashboardScreen`.
   - **Customer:** Add Pending/Approved payment KPIs, interactive **Show Ticket QR** modal/sheet (`QrImageView` encoding the canonical verification URL) for each issued ticket, and **Ticket Email Delivery Status** indicators on orders/tickets.
3. **Tests & Verification:**
   - Expand `tests/phase3_3MobileOperations.test.ts` (or add `tests/phase5MobileWorkflows.test.ts`) covering every new endpoint, ownership/IDOR check, RBAC check, immutable snapshot invariant, and idempotent delivery retry.
   - Run `npm run typecheck`, `npm test`, disposable PG18 `tests/phase2bPostgresRLSAndRealtime.test.ts`.
   - Add Flutter tests for Seller Payment Settings, Seller Recommendation, Admin Deliveries, and Customer Ticket QR/Delivery views.
   - Run `flutter pub get`, `flutter analyze`, `flutter test`, build Preview debug APK, and update Redmi Note 9S (`ecc57eef`) if connected.
