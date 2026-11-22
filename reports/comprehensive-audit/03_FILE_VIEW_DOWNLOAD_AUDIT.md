# 03 — Admin & Super Admin File View / Download Audit (Priority A)

**Audit Date:** 2026-11-23  
**Scope:** Complete inventory and verification of all file & document resources across Next.js Web Portal and Flutter Android App.

---

## 1. Complete File & Document Resource Matrix

| Resource | Storage | Owner | API / Action | Web UI | Flutter UI | Authorized Roles | View | Download | Audit | Security |
|---|---|---|---|---|---|---|---|---|---|---|
| **Payment Screenshots** (JPEG/PNG/WebP, ≤2 MB) | Private bucket `payment-screenshots` | Customer / Seller (Order) | Web: `createAdminPaymentScreenshotUrl`, `downloadPaymentScreenshot`<br>Mobile: `GET /api/mobile/v1/admin/payments/[id]/screenshot-preview` (View), `GET /api/mobile/v1/super-admin/payments/[id]/screenshot` (Download) | `AdminPaymentScreenshot` (`/admin/payments/[id]`), `AdminPaymentScreenshotDownloadButton` (`/admin/payments`) | Admin Payment Detail (`View Payment Screenshot`), Super Admin `Audit & Proof` tab (`Open / Download` + `Copy Signed Link`) | **View:** `SUPER_ADMIN`, `ADMIN`, `FUNDRAISING_MANAGER` (+ owning `SELLER` on Web)<br>**Download:** `SUPER_ADMIN` ONLY | **Supported** (300s Web / 300s Mobile signed URL, no `download` header) | **Supported** (60s signed URL with `Content-Disposition: attachment`, `SUPER_ADMIN` only) | `PAYMENT_SCREENSHOT_VIEWED`, `PAYMENT_SCREENSHOT_DOWNLOAD_SUCCEEDED/DENIED/FAILED` | **Verified** (DEF-002 fixed locally) |
| **Seller UPI QR Images** (JPEG/PNG/WebP, ≤2 MB) | Private bucket `seller-payment-qrs` | Seller (`sellers.profile_id`) | Web: `uploadSellerPaymentQr`, `createSellerOwnQrSignedUrl`<br>Mobile: `GET/PATCH /api/mobile/v1/seller/payment-settings`, `POST/DELETE /api/mobile/v1/seller/payment-settings/qr` | `/seller/payment-settings`, `/buy/order/[id]` | Seller `Payment Settings & QR` tab (`SellerPaymentSettingsView`) | Owning active `SELLER` (manage/preview); Admin activates QR | **Supported** (60s–300s signed URL) | N/A (view-only by design) | `SELLER_PAYMENT_QR_UPLOADED`, `SELLER_PAYMENT_QR_REMOVED` | **Verified** (DEF-001 fixed locally) |
| **Ticket Verification QR PNG** | Dynamic PII-free PNG (`qrcode` lib) | System | `GET /api/tickets/[ticketNumber]/qr` | Transactional ticket email / `/verify/[ticketNumber]` | Customer Ticket QR modal (`QrImageView`) | Public (PII-free) | **Supported** | **Supported** (`image/png`, `220x220`) | N/A (public) | **Verified Live** (SHA-256 verified) |
| **Staff Dataset Exports** (`xlsx`, `csv`, `pdf`, `json`) | Dynamically generated in memory | System (Admin reports) | `GET /api/admin/export?resource=&format=` | Admin Portal export controls | Web-only (not exposed in Flutter) | Active Staff (`SUPER_ADMIN`, `ADMIN`, `FUNDRAISING_MANAGER`) | N/A | **Supported** (`attachment; filename=...`, `nosniff`, `no-store`) | `ADMIN_EXPORT_DOWNLOADED` | **Verified** (DEF-003 fixed locally) |
| **Ticket PDFs / Customer KYC / Seller KYC** | **Does not exist** | — | — | — | — | — | Not implemented by design | Not implemented by design | — | N/A |

---

## 2. View vs Download Separation Verification

- **View (`ADMIN`, `SUPER_ADMIN`, `FUNDRAISING_MANAGER`):**
  - Short-lived signed URL without `download` disposition (`PAYMENT_SCREENSHOT_VIEW_TTL_SECONDS = 300s`).
  - Rendered inline (`<img>` on Web, `Image.network` on Flutter).
  - Never exposes raw `storage_path`, bucket names, or permanent public URLs.
  - Fails closed (`503`) if bucket is misconfigured as public, and rejects malformed storage paths (`SAFE_SCREENSHOT_PATH_RE`).
  - Explicitly displays `View Only • SUPER_ADMIN Required to Download` for non-`SUPER_ADMIN` staff on both Web and Flutter.
- **Download (`SUPER_ADMIN` ONLY):**
  - Independently verifies authoritative `public.profile_roles` for `SUPER_ADMIN` (`ADMIN`, `SELLER`, `CUSTOMER` receive `403 FORBIDDEN` + `PAYMENT_SCREENSHOT_DOWNLOAD_DENIED` audit entry).
  - Verifies object exists in private storage (`payment-screenshots`) before generating a **60-second** signed download URL.
  - Enforces PII-free safe filename `{ORDER_NUMBER}.{ext}` (RFC 6266 `Content-Disposition: attachment`).

---

## 3. File Integrity Verification Evidence

- **Live Ticket QR PNG (`GET https://ssfiticket-git-preview-production-mirror-rose1996ivs-projects.vercel.app/api/tickets/SSFI-000001/qr`):**
  - HTTP Status: `200`
  - `Content-Type`: `image/png`
  - Size: `3,056` bytes
  - PNG Magic Bytes (`89 50 4E 47 0D 0A 1A 0A`): **VALID**
  - Decoded Dimensions: **`220x220`**
  - SHA-256: `fada866142cb7d38318327608b8e1527efe50efb71a7bceee04a8d13aec02286`
  - Artifact: `reports/comprehensive-audit/screenshots/downloads/ticket_qr_SSFI-000001.png`
- **Export Integrity (`xlsx`, `csv`, `pdf`, `json`):** Verified by `tests/export.test.ts` and `tests/exportReliability.test.ts` (included in `npm test` `433/433 PASS`).
- **Screenshot Magic-Byte & Download Integrity:** Verified by `tests/paymentScreenshot.test.ts`, `tests/phase3_3MobileOperations.test.ts`, `tests/phase5MobileWorkflows.test.ts`, and Flutter `screenshot_validator.dart` tests.
