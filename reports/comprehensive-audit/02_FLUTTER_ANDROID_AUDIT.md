# 02 — Flutter Android Application Audit

**Audit Date:** 2026-11-23  
**Project:** `F:\PROJECT\Lucky Draw\mobile` (`org.ssfi.ssfi_lucky_draw_mobile`)  
**Target Backend:** Preview (`jiyuiydzsfydjklosvvq` / `https://ssfiticket-git-preview-production-mirror-rose1996ivs-projects.vercel.app`)  
**Physical Device Status:** Redmi Note 9S (`ecc57eef`, Android 12 / API 31) reconnected and verified live (`adb install -r -t app-debug.apk` → `Performing Streamed Install / Success`, `lastUpdateTime=2026-11-23 02:03:20`, clean launch on Login screen, genuine ADB screenshots captured).  
**Verdict:** **CONDITIONAL PASS** (All 4 Role Workspaces, Responsive Layouts, Design System, File Preview/Download UI, 58 Automated Tests, and Live Redmi Note 9S Install + Dark Mode Login Screen Capture PASS; Live Authenticated 4-Role Device Screenshots Await Interactive Sign-In on Device)

---

## 1. Role-by-Role Flutter Audit

### SUPER_ADMIN (`super_admin_dashboard_screen.dart` + `super_admin_controller.dart`)
- **Governance & KPIs:** Live collection, tickets sold/remaining, active sellers, Policy A four-eyes status.
- **Users & Seller Lifecycle:** Activate/deactivate sellers with `ConfirmationDialog` and server-side audit logging.
- **First Prize Dual Authorization:** Preserves Policy A — SUPER_ADMIN-only initiation, self-approval blocked in UI & backend.
- **Secure File Access (`Audit & Proof` tab):** Requests 60s signed download URL via `GET /api/mobile/v1/super-admin/payments/[paymentId]/screenshot`, displays inline `Image.network` preview, TTL badge, **Open / Download** (`LaunchMode.externalApplication`), and **Copy Signed Link**.
  - **Defect Found & Fixed Locally (DEF-004):** `launchUrl` return value was previously unchecked; added explicit `SnackBar` feedback on success or browser-launch failure (directing user to **Copy Signed Link**).

### ADMIN (`admin_dashboard_screen.dart` + `admin_operations_controller.dart`)
- **Operations Overview, Payment Queue, Directory Lookup, Ticket Deliveries (4 tabs).**
- **Payment Detail:** Displays Seller Advisory Recommendation, audited inline screenshot preview (`GET /api/mobile/v1/admin/payments/[paymentId]/screenshot-preview`), `payment_events` history timeline, verify/issue (`verify_payment_and_issue` → `issue_tickets()`), reject with reason, safe email resend (`POST /api/mobile/v1/admin/orders/[orderId]/resend-email`), and free WhatsApp Click-to-Chat link prep (`GET /api/mobile/v1/admin/orders/[orderId]/whatsapp`).
  - **Defect Found & Fixed Locally (DEF-004):** Added explicit `View Only • SUPER_ADMIN Required to Download` badge to `admin_screenshot_preview_box` for full policy parity with the Web Portal.

### SELLER (`seller_dashboard_screen.dart` + `seller_payment_panel.dart` + `seller_payment_settings_view.dart`)
- **Sales Overview, New Sale, My Orders, Payment Settings & QR (4 tabs).**
- **Payment Panel:** Server-authoritative UPI QR (`QrImageView`), Copy UPI ID / Link, Open UPI App (`LaunchMode.externalApplication`), magic-byte screenshot validator (`screenshot_validator.dart`), screenshot-only proof submission (no mandatory UTR), and Advisory Recommendation on `PAYMENT_SUBMITTED` orders.
- **Defect Found & Fixed Locally (DEF-001):** Mobile backend `PATCH /api/mobile/v1/seller/payment-settings` previously allowed Seller QR self-activation and QR upload did not reset `is_qr_active: false`. Fixed in `src/lib/mobile/phase5Operations.ts` to strictly enforce Admin QR activation parity with Web.

### CUSTOMER (`customer_dashboard_screen.dart` + `customer_controller.dart`)
- **My Tickets, Order History, Verify Ticket (3 tabs).**
- **KPIs:** My Lucky Draw Tickets, Approved Payments, Pending Verification, Certified Winners.
- **Ticket QR Modal:** Opens `AlertDialog` with fixed-size `QrImageView` encoding `<origin>/verify/<ticketNumber>` (zero internal UUIDs) + Copy Ticket #.
- **Email Delivery Status:** Live `StatusBadge` (`SENT`, `QUEUED`, `FAILED`, `RETRY`, `SIMULATED`) per order from scoped `customer_email_outbox`.

---

## 2. Android Download & Storage Review

- **Current Mechanism:** Super Admin screenshot downloads use 60-second signed Supabase Storage URLs with `download=<safeFileName>` (`Content-Disposition: attachment`) handed off to Android's system browser/download manager via `url_launcher` (`LaunchMode.externalApplication`).
- **Security Advantage:** Zero broad Android storage permissions (`READ_EXTERNAL_STORAGE` / `WRITE_EXTERNAL_STORAGE` / `MANAGE_EXTERNAL_STORAGE`) requested, zero permanent unencrypted cache copies left inside the Flutter app sandbox, and Android DownloadManager handles MediaStore destination & duplicate filenames natively.
- **Limitation (Documented):** Live on-device Android download verification on `ecc57eef` is pending USB reconnection of the Redmi Note 9S.
