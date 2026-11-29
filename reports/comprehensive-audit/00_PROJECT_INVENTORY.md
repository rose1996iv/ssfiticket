# 00 — SSFI Lucky Draw Complete Project Inventory

**Audit Date:** 2026-11-23  
**Repository:** `F:\PROJECT\Lucky Draw`  
**Active Branch:** `preview/production-mirror`  
**Local HEAD == Remote HEAD:** `63e44860de435c79b5b2a4f1a530ebb9a472a157`  
**Vercel Project:** `rose1996ivs-projects/ssfiticket`  
**Active Preview Deployment:** `dpl_7y2yfk9KiYcm4TbQLap5SwndXoeq` (`● Ready`)  
**Preview URL:** `https://ssfiticket-osbrk0ecw-rose1996ivs-projects.vercel.app`  
**Preview Branch Alias:** `https://ssfiticket-git-preview-production-mirror-rose1996ivs-projects.vercel.app`  
**Preview Supabase Ref:** `jiyuiydzsfydjklosvvq`  
**Production Supabase Ref:** `fohpqheglxhfdecadhzw` (OFF-LIMITS — never accessed)

---

## 1. Architecture Summary

| Layer | Technology | Location |
|---|---|---|
| **Web Portal & API Backend** | Next.js App Router (TypeScript), Supabase Auth/DB/Storage, Tailwind CSS | `src/app/`, `src/components/`, `src/lib/`, `src/server/actions/` |
| **Mobile Android App** | Flutter / Dart, Riverpod, GoRouter, Dio, Supabase Flutter, Hybrid Design System | `mobile/lib/`, `mobile/android/`, `mobile/test/` |
| **Database & RLS** | PostgreSQL 18 / Supabase (`28` SQL migrations) | `supabase/migrations/` |
| **Automated Tests** | Node `node:test` (TypeScript), Disposable PG18 RLS suite, Flutter `flutter_test`, Playwright | `tests/`, `mobile/test/` |

---

## 2. API Route Inventory (`29` Route Handlers)

### Web / Public / System Routes (`4`)
- `GET /api/admin/export` — Staff dataset export (`xlsx`, `csv`, `pdf`, `json`) for `dashboard`, `payments`, `orders`, `tickets`, `customers`, `sellers`
- `GET/POST /api/cron/campaign-schedule` — Scheduled campaign transitions (`CRON_SECRET` protected)
- `GET/POST /api/order-access/exchange` — Signed order recovery token exchange
- `GET /api/tickets/[ticketNumber]/qr` — Public PII-free PNG QR code for ticket verification links

### Mobile API v1 Routes (`25`)
- **Identity:** `GET /api/mobile/v1/me`
- **Seller (`9`):** `dashboard`, `customers`, `orders`, `orders/[orderId]`, `orders/[orderId]/payment`, `orders/[orderId]/screenshot`, `orders/[orderId]/recommendation`, `payment-settings` (`GET`/`PATCH`), `payment-settings/qr` (`POST`/`DELETE`)
- **Admin (`10`):** `summary`, `payments`, `payments/[paymentId]`, `payments/[paymentId]/decision`, `payments/[paymentId]/screenshot-preview`, `lookup`, `audit-logs`, `deliveries`, `deliveries/[deliveryId]/retry`, `orders/[orderId]/resend-email`, `orders/[orderId]/whatsapp`
- **Super Admin (`4`):** `overview`, `first-prize-approval`, `sellers/[sellerId]/status`, `payments/[paymentId]/screenshot`
- **Customer & Verification (`2`):** `customer/dashboard`, `tickets/verify/[ticketNumber]`

---

## 3. Web Portal Pages (`28` App Router Pages)

- **Public (`6`):** `/`, `/terms`, `/buy`, `/buy/order/[orderId]`, `/verify`, `/verify/[ticketNumber]`
- **Auth & Recovery (`3`):** `/login`, `/unauthorized`, `/payment/complete/[token]`
- **Admin & Super Admin (`12`):** `/admin`, `/admin/payments`, `/admin/payments/[paymentId]`, `/admin/orders`, `/admin/orders/[orderId]`, `/admin/tickets`, `/admin/sellers`, `/admin/customers`, `/admin/draw`, `/admin/messages`, `/admin/campaign-settings`, `/admin/audit-logs`
- **Seller (`7`):** `/seller`, `/seller/orders`, `/seller/orders/new`, `/seller/orders/[orderId]`, `/seller/orders/[orderId]/payment`, `/seller/payments`, `/seller/payment-settings`, `/seller/messages`

---

## 4. Server Actions (`18` Modules)

`adminDeliveryTest.ts`, `auth.ts`, `campaign.ts`, `customerManagement.ts`, `emailSettings.ts`, `luckyDraw.ts`, `messages.ts`, `operations.ts`, `orderCollaboration.ts`, `paymentRecovery.ts`, `paymentScreenshot.ts`, `publicOrder.ts`, `seller.ts`, `sellerDirectory.ts`, `sellerPaymentReview.ts`, `sellerPaymentSettings.ts`, `tickets.ts`, `whatsappDelivery.ts`.

---

## 5. Database Migrations & Storage Buckets

- **Migrations:** `28` SQL migrations from `202610270001_phase2_core.sql` through `202611200003_phase_2b5_realtime_publication.sql`.
- **Private Storage Buckets:**
  - `payment-screenshots` — Private (`public = false`), JPEG/PNG/WebP, max 2 MB, short-lived signed URLs only (300s view / 60s SUPER_ADMIN download).
  - `seller-payment-qrs` — Private (`public = false`), JPEG/PNG/WebP, max 2 MB, short-lived signed preview URLs only.
- **Key Hardened Invariants:** Policy A four-eyes First Prize dual authorization (`draw_approvals`), immutable eligibility snapshots (`draw_eligibility_snapshots`), immutable order payment snapshots (`trg_protect_order_payment_snapshot`), Phase 2B direct-write RLS hardening across 10 core tables, and append-only `audit_logs`.

---

## 6. Device & Tooling Availability at Audit Time

- **Playwright:** Available (`PLAYWRIGHT_OK`) — used for live read-only Preview Web Portal visual audit & screenshot capture.
- **Physical Android Device (Redmi Note 9S `ecc57eef`):** Disconnected from USB/ADB at audit time (`adb devices -l` returned empty list). Previous Phase 5 install/launch evidence (`PID=18170`, `org.ssfi.ssfi_lucky_draw_mobile`) is preserved, and Flutter widget/layout/workflow tests cover all 4 roles locally.
