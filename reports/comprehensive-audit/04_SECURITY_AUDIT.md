# 04 — Comprehensive Security Audit

**Audit Date:** 2026-11-23  
**Scope:** Authentication, RBAC, Storage, API Security, RLS, Policy A Four-Eyes, Immutability, Audit Logging, and Secret/PII Hygiene.

---

## 1. Security Invariants Verification

| Security Invariant | Status | Evidence |
|---|---|---|
| **Supabase Auth + Authoritative PostgreSQL Roles** | **PASS** | `authenticateMobileRequest` & `requireAnyRole` query `public.profiles.is_active` and `public.has_role` / `public.profile_roles`; client metadata is never trusted. |
| **First Prize Policy A Four-Eyes** | **PASS** | SUPER_ADMIN-only initiation; self-approval strictly forbidden in DB RPC, Web, and Mobile API (`phase3_3MobileOperations.test.ts`). |
| **Immutable Eligibility & Order Payment Snapshots** | **PASS** | `trg_protect_order_payment_snapshot` and `draw_eligibility_snapshots` untouched and verified (`sellerPaymentQrAndReview.test.ts`, `luckyDrawSecurity.test.ts`). |
| **Seller Advisory Recommendation Only** | **PASS** | `POST /api/mobile/v1/seller/orders/[orderId]/recommendation` updates only `seller_review_*`; can never mark `VERIFIED` or invoke `issue_tickets()`. |
| **Strict Seller QR Activation Policy** | **FIXED LOCALLY (DEF-001)** | Mobile `PATCH /seller/payment-settings` and `POST /seller/payment-settings/qr` patched to block Seller self-activation (`403`) and reset `is_qr_active = false` on QR upload/replace, matching Web `sellerPaymentSettings.ts`. |
| **Verified-Payment-Only Ticket Issuance** | **PASS** | `verify_payment_and_issue` and `resendOrderTicketEmail` strictly require `VERIFIED` payment + `TICKETS_ISSUED` order. |
| **Private Storage & Fail-Closed Signed URLs** | **FIXED LOCALLY (DEF-002)** | Both Web `createAdminPaymentScreenshotUrl` and Mobile `getAdminPaymentScreenshotPreview` now enforce `bucketInfo?.public === true` fail-closed and `SAFE_SCREENSHOT_PATH_RE` validation. |
| **SUPER_ADMIN-Only Screenshot Download** | **PASS** | `ADMIN`, `SELLER`, and `CUSTOMER` receive `403 FORBIDDEN` + audit log; `SUPER_ADMIN` receives 60s signed download URL + audit log. |
| **Cross-Customer IDOR & Phase 2B RLS Hardening** | **PASS** | Customer dashboard strictly scopes orders, tickets, and `customer_email_outbox` to `profile_id` / `customer_id`; Disposable PG18 RLS suite (`5/5 PASS`) blocks all direct writes on 10 hardened tables. |
| **No Secrets / PII in Logs or Responses** | **PASS** | Emails masked (`ra***@domain`), WhatsApp phones masked (`91****9999`), error categories sanitized, and live Preview smoke tests confirmed `leak=False` on all 16 endpoints. |
| **Export Download Security Headers** | **FIXED LOCALLY (DEF-003)** | Added `X-Content-Type-Options: nosniff` alongside `Cache-Control: no-store` on `GET /api/admin/export`. |

---

## 2. Live Preview Unauthenticated & Boundary Verification

- `/admin`, `/admin/payments`, `/admin/audit-logs` → Server-side redirect to `/login` (verified with Playwright screenshots).
- `GET /api/admin/export?resource=payments&format=csv` (unauth) → `HTTP 401`.
- All 14 protected `/api/mobile/v1/*` endpoints (unauth & invalid Bearer JWT) → `HTTP 401 UNAUTHORIZED` with zero stack traces, zero DB messages, zero PII.
