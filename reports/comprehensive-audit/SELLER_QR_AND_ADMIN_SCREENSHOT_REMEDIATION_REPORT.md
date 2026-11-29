# SSFI Lucky Draw — Seller-Owned Payment QR Implementation & Admin Screenshot Preview Remediation Report

**Date:** 2026-11-23  
**Repository:** `F:\PROJECT\Lucky Draw` (`preview/production-mirror`)  
**Target Environment:** Local + Disposable PostgreSQL 18 (Preview Supabase `jiyuiydzsfydjklosvvq` inspected read-only; Production `fohpqheglxhfdecadhzw` strictly untouched)

---

## 1. Root-Cause Report — Admin Payment Screenshot Preview Failure

### Observed Symptom on Redmi Note 9S
Tapping **View Payment Screenshot (Audited)** in the Admin Flutter app returned:
> `Service is temporarily unavailable. Please try again shortly.`

### Verified Root Cause (Read-Only Preview Diagnostic)
1. **Preview Storage Inspection (`jiyuiydzsfydjklosvvq`):**
   - Both private buckets exist and are properly private (`payment-screenshots: public=false`, `seller-payment-qrs: public=false`).
   - Freshly uploaded payment screenshots (e.g., `21b279c5-f94d-4d1a-842b-1e0bdc625a4b`, `d7011de7-e966-4ffc-9035-08afafaf5a59`, `8807ce58-16f7-4dea-ab07-93bcab6c9b80`) signed cleanly (`signOk: true`).
   - However, 10 historical/cloned `public.payment_screenshots` metadata rows — including the pending `SUBMITTED` payment `3f7109a8-ea8e-4876-b2c4-2c22baffab9b` — reference storage objects that do **not** exist in Preview's `payment-screenshots` bucket (`createSignedUrl` returned `signErr: "Object not found"`).
2. **Backend Error Mapping Defect (`src/lib/mobile/phase5Operations.ts`):**
   - `getAdminPaymentScreenshotPreview` threw generic `new Error("PREVIEW_SIGN_FAILED")` when `createSignedUrl` returned `"Object not found"`.
   - `handleMobileAdminPaymentScreenshotPreviewGet` fell through to **HTTP `500 INTERNAL_ERROR`**.
3. **Flutter Error Mapping (`mobile/lib/core/network/dio_client.dart`):**
   - `mapDioException` maps any HTTP `>= 500` to `const ServiceUnavailableFailure()`, whose default message is `"Service is temporarily unavailable. Please try again shortly."`.

### Remediation Applied (Local)
- **Backend (`src/lib/mobile/phase5Operations.ts`):**
  - `getAdminPaymentScreenshotPreview` detects missing storage objects (`not found`, `404`, `no such key`), records a non-PII `PAYMENT_SCREENSHOT_VIEW_FAILED` audit event (`failure_category: "STORAGE_OBJECT_MISSING"`), and throws `STORAGE_OBJECT_MISSING`.
  - `handleMobileAdminPaymentScreenshotPreviewGet` maps `STORAGE_OBJECT_MISSING` to **HTTP `404 NOT_FOUND`** with the clear, actionable message:
    `"The payment screenshot file is missing from private storage. Ask the seller or customer to re-upload the payment confirmation screenshot."`
  - Expanded authorized view roles to `["SUPER_ADMIN", "ADMIN", "FUNDRAISING_MANAGER"]` (matching Web `canRoleViewAdminPaymentScreenshot`) while strictly preserving `SUPER_ADMIN`-only download on `GET /api/mobile/v1/super-admin/payments/[paymentId]/screenshot`.
- **Flutter (`mobile/lib/features/admin/presentation/admin_dashboard_screen.dart`):**
  - Added **Refresh Signed Preview** inside `admin_screenshot_preview_box` and **Retry Preview** alongside `screenshotPreviewError`.

---

## 2. Seller-Owned Payment QR Implementation

- **Backend (`src/lib/mobile/phase5Operations.ts`):**
  - `GET/PATCH /api/mobile/v1/seller/payment-settings`: Enforces active canonical seller ownership (`sellers.profile_id`), validates UPI ID regex, requires BOTH valid UPI ID and uploaded QR image before enabling (`400 BAD_REQUEST` if missing), permits enabling/disabling `isQrActive`, and logs non-PII audit events (`SELLER_PAYMENT_SETTINGS_UPDATED`).
  - `POST/DELETE /api/mobile/v1/seller/payment-settings/qr`: Enforces JPEG/PNG/WebP magic-byte signature validation, ≤2 MB size limit, safe filename validation, private bucket fail-closed (`503`), orphan cleanup on replace/delete, and short-lived signed preview URLs (`60s`).
- **Flutter (`seller_operations_controller.dart` + `seller_payment_settings_view.dart`):**
  - Added **Preview Before Saving** staging (`stagedPaymentQr` + `pickPaymentQrForPreview()` + `confirmUploadStagedPaymentQr()` + `clearStagedPaymentQr()`).
  - Sellers can pick from Gallery/Photo Picker/Files, inspect the local `Image.memory` preview with verified format & KB badge, then tap **Confirm & Upload QR**, **Choose Different**, or **Discard**, as well as **Replace UPI QR**, **Remove QR** (with confirmation), toggle **Enable/Disable Payment QR**, and update UPI ID, Account Holder Name, and Payment Instructions.

---

## 3. Customer Payment Integration Verification

- **Backend (`src/lib/mobile/operations.ts` — `getCustomerDashboardByProfileId`):**
  - Resolves the immutable order snapshot (`snapshot_upi_id`, `snapshot_account_name`, `snapshot_seller_display_name`, `snapshot_payment_instructions`, `snapshot_qr_storage_path`) strictly scoped to `orders.customer_id = customer.id`.
  - For `PENDING_PAYMENT` orders with a captured snapshot QR, generates a 300-second signed URL from `seller-payment-qrs` (`paymentSnapshot.qrPreviewUrl`) — never exposing raw storage paths and never falling back to a different seller's QR.
- **Flutter (`customer_models.dart` + `customer_dashboard_screen.dart`):**
  - Displays the assigned Seller's QR on `PENDING_PAYMENT` orders with **Tap to Enlarge** modal dialog, Payee / Account Holder Name, **Copy UPI ID** button, and Seller Payment Instructions.
  - When QR is missing or disabled, displays an explicit unavailable warning banner (`customer_seller_qr_unavailable_*`).
  - Historical orders preserve their immutable payment snapshot even if the seller later updates or removes their QR.

---

## 4. Verification & APK Results

| Suite | Result |
|---|---|
| `npm run typecheck` | **PASS** (0 errors) |
| `npm test` | **433 / 433 PASS** |
| `tests/phase3_3MobileOperations.test.ts` + `tests/phase5MobileWorkflows.test.ts` | **42 / 42 PASS** |
| `tests/phase2bPostgresRLSAndRealtime.test.ts` (Disposable PG18) | **5 / 5 PASS** |
| `flutter analyze` | **PASS** (`No issues found!`) |
| `flutter test` | **58 / 58 PASS** |
| Fresh Preview Debug APK | **BUILT** (`mobile/build/app/outputs/flutter-apk/app-debug.apk`, `211,455,766` bytes) |
| Redmi Note 9S (`ecc57eef`) Update | **INSTALLED & LAUNCHED** (`adb install -r -t` Success, `PID=8301`) |

---

## 5. Remaining Steps Requiring Separate Authorization

1. **Preview Release:** Authorize selective Git commit/push to `preview/production-mirror` and Vercel Preview deployment (`ssfiticket`) so the Admin `404 STORAGE_OBJECT_MISSING` fix, Seller QR enable/disable update, and Customer `paymentSnapshot` QR field go live on Preview.
2. **Live Device Authenticated Screenshots:** Sign in interactively on Redmi Note 9S (`ecc57eef`) as Seller and Customer so live Android screenshots of Seller QR Upload and Customer Seller-QR Display can be captured via ADB.
