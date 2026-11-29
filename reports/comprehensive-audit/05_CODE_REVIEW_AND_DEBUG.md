# 05 — Code Review, Defects Found & Local Fixes

**Audit Date:** 2026-11-23  
**Scope:** Next.js App Router, Server Actions, TypeScript services, Flutter/Dart controllers/screens/models, SQL migrations, and deployment configuration.

---

## 1. Defects Identified & Fixed Locally

### DEF-001 — Mobile Seller QR Self-Activation Policy Bypass
- **Severity:** **HIGH**
- **Location:** `src/lib/mobile/phase5Operations.ts` (`uploadSellerQrImage`, `handleMobileSellerPaymentSettingsPatch`)
- **Expected Behavior:** Matching Web `src/server/actions/sellerPaymentSettings.ts` ("Strict Seller QR Policy"), uploading/replacing a QR must reset `is_qr_active = false` (awaiting Admin activation), and sellers may voluntarily pause (`isQrActive: false`) but must be denied (`403 FORBIDDEN`) when attempting to self-activate (`isQrActive: true` while `is_qr_active === false`).
- **Actual Behavior:** Mobile API allowed a seller to set `isQrActive: true` directly and left `is_qr_active` unchanged upon QR replacement.
- **Root Cause:** Phase 5A mobile settings handler did not mirror the Web Admin-activation invariant.
- **Fix Applied (Local):** Updated `uploadSellerQrImage` to set `is_qr_active: false` and `handleMobileSellerPaymentSettingsPatch` to return `403 FORBIDDEN` on self-activation while permitting voluntary pause (`200`).
- **Fix Status:** **FIXED LOCALLY** (awaiting separate authorization to push/deploy to Preview).
- **Regression Test:** `tests/phase5MobileWorkflows.test.ts` (`validates UPI handle, blocks Seller QR self-activation (403), and permits voluntary pause (200)`).

### DEF-002 — Missing Storage Path Regex & Private-Bucket Fail-Closed Checks on Screenshot View URLs
- **Severity:** **HIGH**
- **Location:** `src/server/actions/paymentScreenshot.ts` (`createAdminPaymentScreenshotUrl`) and `src/lib/mobile/phase5Operations.ts` (`getAdminPaymentScreenshotPreview`)
- **Expected Behavior:** Before signing any view URL from `payment-screenshots`, both Web and Mobile must fail closed if the bucket is misconfigured as `public === true` and validate `storage_path` against `/^[0-9a-f-]{36}\.(jpg|jpeg|png|webp)$/i`.
- **Actual Behavior:** Download (`executeDownloadPaymentScreenshot`) enforced both checks, but Web `createAdminPaymentScreenshotUrl` omitted both and Mobile `getAdminPaymentScreenshotPreview` omitted the path regex check.
- **Root Cause:** Validation logic was only centralized in the download workflow.
- **Fix Applied (Local):** Added private-bucket fail-closed check and strict UUID-extension path validation to both Web and Mobile screenshot view handlers.
- **Fix Status:** **FIXED LOCALLY**.
- **Regression Test:** `tests/phase5MobileWorkflows.test.ts` (public bucket `503` + preview tests).

### DEF-003 — Missing `X-Content-Type-Options: nosniff` on Admin Export & Missing `.vercelignore`
- **Severity:** **MEDIUM**
- **Location:** `src/lib/export/adminExportHandler.ts` (line 421) and repository root (`.vercelignore`)
- **Expected Behavior:** Exported binary/text files (`xlsx`, `csv`, `pdf`, `json`) must include `X-Content-Type-Options: nosniff`; local Vercel CLI deployments must exclude `mobile/build/` (>100 MB APK) so CLI uploads do not fail.
- **Actual Behavior:** `nosniff` header was absent on `/api/admin/export`; missing `.vercelignore` caused `npx vercel deploy` to attempt uploading 2.6 GB.
- **Fix Applied (Local):** Added `"X-Content-Type-Options": "nosniff"` to `adminExportHandler.ts` and created `.vercelignore`.
- **Fix Status:** **FIXED LOCALLY**.

### DEF-004 — Mobile Admin View-Only Indicator & Super Admin Download Launch Error Feedback
- **Severity:** **MEDIUM**
- **Location:** `mobile/lib/features/admin/presentation/admin_dashboard_screen.dart` and `mobile/lib/features/super_admin/presentation/super_admin_dashboard_screen.dart`
- **Expected Behavior:** Admin screenshot preview should explicitly indicate `View Only • SUPER_ADMIN Required to Download` (matching Web `AdminPaymentScreenshot`), and Super Admin `Open / Download` should check `launchUrl` return status and show clear user feedback / fallback guidance.
- **Actual Behavior:** Admin mobile preview omitted the explicit view-only policy badge; Super Admin `launchUrl` return value was ignored.
- **Fix Applied (Local):** Added explicit view-only `StatusBadge` to Admin preview box and `SnackBar` success/failure feedback to Super Admin `Open / Download`.
- **Fix Status:** **FIXED LOCALLY**.
- **Regression Test:** `mobile/test/features/phase5_workflows_test.dart` (`AdminDashboardScreen Payment Detail supports audited screenshot preview, resend email, and WhatsApp prep`).
