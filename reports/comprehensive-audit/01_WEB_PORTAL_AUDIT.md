# 01 — Web Portal Visual & Functional Audit

**Audit Date:** 2026-11-23  
**Target:** Live Preview Deployment `dpl_7y2yfk9KiYcm4TbQLap5SwndXoeq` (`https://ssfiticket-git-preview-production-mirror-rose1996ivs-projects.vercel.app`)  
**Tooling:** Headless Chromium via Playwright (read-only)  
**Verdict:** **CONDITIONAL PASS** (Public, Auth, Redirect Guards, Verification, Export Auth, and File Integrity Verified Live; Authenticated Admin/Super Admin Interactive UI Sessions Conditional on Interactive Credentials)

---

## 1. Live Playwright Inspection Summary

| Screen / Route | Viewport | HTTP Status | Final URL | Page Errors | Screenshot | Verdict |
|---|---|---|---|---|---|---|
| Homepage (`/`) | `1280x800` (Desktop) | `200` | `/` | `0` | `screenshots/web/admin/01_preview_homepage_desktop.png` | **PASS** |
| Homepage (`/`) | `768x1024` (Tablet) | `200` | `/` | `0` | `screenshots/web/admin/02_preview_homepage_tablet.png` | **PASS** |
| Homepage (`/`) | `375x812` (Mobile) | `200` | `/` | `0` | `screenshots/web/admin/03_preview_homepage_mobile.png` | **PASS** |
| Login (`/login`) | `1280x800` (Desktop) | `200` | `/login` | `0` | `screenshots/web/admin/04_preview_login_desktop.png` | **PASS** |
| Login (`/login`) | `375x812` (Mobile) | `200` | `/login` | `0` | `screenshots/web/admin/05_preview_login_mobile.png` | **PASS** |
| Admin Dashboard (`/admin`) | `1280x800` (Unauth) | `200` (307→`/login`) | `/login` | `0` | `screenshots/security/01_admin_unauth_redirect.png` | **PASS** |
| Admin Payments (`/admin/payments`) | `1280x800` (Unauth) | `200` (307→`/login`) | `/login` | `0` | `screenshots/security/02_admin_payments_unauth_redirect.png` | **PASS** |
| Super Admin Audit (`/admin/audit-logs`) | `1280x800` (Unauth) | `200` (307→`/login`) | `/login` | `0` | `screenshots/security/03_super_admin_audit_unauth_redirect.png` | **PASS** |
| Ticket Verify Portal (`/verify`) | `1280x800` | `200` | `/verify` | `0` | `screenshots/web/super-admin/01_verify_portal_desktop.png` | **PASS** |
| Ticket Verify Sample (`/verify/SSFI-000001`) | `1280x800` | `200` | `/verify/SSFI-000001` | `0` | `screenshots/web/super-admin/02_verify_ticket_sample_desktop.png` | **PASS** |

---

## 2. Admin & Super Admin Web Portal Code & Component Audit

- **Admin Payment Detail (`src/app/admin/payments/[paymentId]/page.tsx` + `AdminPaymentScreenshot.tsx`):**
  - Resolves `isSuperAdmin = await hasCurrentUserRole("SUPER_ADMIN")` strictly server-side.
  - Renders `Open Private Preview` for `SUPER_ADMIN`, `ADMIN`, and `FUNDRAISING_MANAGER` (`createAdminPaymentScreenshotUrl(paymentId, "VIEW")`, 300s signed URL, logs `PAYMENT_SCREENSHOT_VIEWED`).
  - Renders `Download Screenshot` ONLY when `canDownload === true` (`SUPER_ADMIN`), invoking `downloadPaymentScreenshot(paymentId)` (60s signed download URL, object-existence check, safe filename `{ORDER_NUMBER}.{ext}`, logs `PAYMENT_SCREENSHOT_DOWNLOAD_SUCCEEDED`).
  - Renders `View Only (SUPER_ADMIN required to download)` lock indicator for non-`SUPER_ADMIN` staff.
  - **Defect Found & Fixed Locally (DEF-002):** `createAdminPaymentScreenshotUrl` previously omitted private-bucket fail-closed (`bucketInfo?.public === true`) and `SAFE_STORAGE_PATH_REGEX` checks before signing view URLs. Patched locally in `src/server/actions/paymentScreenshot.ts`.
- **Admin Export (`GET /api/admin/export` + `adminExportHandler.ts`):**
  - Unauthenticated call returned live `HTTP 401`.
  - Enforces active profile + `is_staff`, feature flag `ENABLE_DETAILED_AUDIT_EXPORT`, `user.id`-keyed scoped rate limiting (20/15min, fail-closed in prod), `ADMIN_EXPORT_DOWNLOADED` audit logging, and safe row caps (5,000–10,000).
  - **Defect Found & Fixed Locally (DEF-003):** Added missing `X-Content-Type-Options: nosniff` header to exported file responses (`xlsx`, `csv`, `pdf`, `json`).
- **Authenticated Live Web Screenshots Blocker:** Because no plaintext Admin/Super Admin passwords are stored in the repository and creating/mutating Auth accounts is prohibited without separate authorization, authenticated live Playwright screenshots of `/admin/*` are marked **CONDITIONAL PASS** (code, server actions, unit tests, and unauthenticated redirects are verified; interactive authenticated browser walkthrough requires operator sign-in).
