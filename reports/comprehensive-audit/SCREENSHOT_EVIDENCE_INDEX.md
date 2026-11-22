# Screenshot Evidence Index

**Audit Date:** 2026-11-23  
**Environment:** Live Preview Deployment `dpl_7y2yfk9KiYcm4TbQLap5SwndXoeq` (`https://ssfiticket-git-preview-production-mirror-rose1996ivs-projects.vercel.app`)  
**Screenshot Root:** `reports/comprehensive-audit/screenshots/`

---

## 1. Captured Live Screenshots & File Integrity Artifacts

| # | Filename | Timestamp (IST) | Env | Role | Screen / Action | Viewport / Specs | Expected | Actual | Verdict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | `web/admin/01_preview_homepage_desktop.png` | 2026-11-23 01:52 | Preview | Public | Homepage (`/`) | `1280x800` (`1,063,538` B) | Loads cleanly, 0 errors | HTTP 200, 0 pageErrors | **PASS** |
| 2 | `web/admin/02_preview_homepage_tablet.png` | 2026-11-23 01:52 | Preview | Public | Homepage (`/`) Tablet | `768x1024` (`902,014` B) | Responsive layout, 0 errors | HTTP 200, 0 pageErrors | **PASS** |
| 3 | `web/admin/03_preview_homepage_mobile.png` | 2026-11-23 01:52 | Preview | Public | Homepage (`/`) Mobile | `375x812` (`799,410` B) | Mobile layout, 0 errors | HTTP 200, 0 pageErrors | **PASS** |
| 4 | `web/admin/04_preview_login_desktop.png` | 2026-11-23 01:52 | Preview | Public | Login (`/login`) Desktop | `1280x800` (`36,886` B) | Clean auth form | HTTP 200, 0 pageErrors | **PASS** |
| 5 | `web/admin/05_preview_login_mobile.png` | 2026-11-23 01:52 | Preview | Public | Login (`/login`) Mobile | `375x812` (`33,147` B) | Responsive auth form | HTTP 200, 0 pageErrors | **PASS** |
| 6 | `security/01_admin_unauth_redirect.png` | 2026-11-23 01:52 | Preview | Unauth | `/admin` Guard | `1280x800` (`36,886` B) | Redirect to `/login` | Redirected to `/login`, 0 errors | **PASS** |
| 7 | `security/02_admin_payments_unauth_redirect.png` | 2026-11-23 01:52 | Preview | Unauth | `/admin/payments` Guard | `1280x800` (`36,886` B) | Redirect to `/login` | Redirected to `/login`, 0 errors | **PASS** |
| 8 | `security/03_super_admin_audit_unauth_redirect.png` | 2026-11-23 01:52 | Preview | Unauth | `/admin/audit-logs` Guard | `1280x800` (`36,886` B) | Redirect to `/login` | Redirected to `/login`, 0 errors | **PASS** |
| 9 | `web/super-admin/01_verify_portal_desktop.png` | 2026-11-23 01:52 | Preview | Public | `/verify` Portal | `1280x800` (`40,059` B) | Clean verification form | HTTP 200, 0 pageErrors | **PASS** |
| 10 | `web/super-admin/02_verify_ticket_sample_desktop.png` | 2026-11-23 01:52 | Preview | Public | `/verify/SSFI-000001` | `1280x800` (`54,241` B) | PII-free verification result | HTTP 200, 0 pageErrors | **PASS** |
| 11 | `downloads/ticket_qr_SSFI-000001.png` | 2026-11-23 01:52 | Preview | Public | Download `/api/tickets/SSFI-000001/qr` | `220x220` PNG (`3,056` B) | Valid PNG, intact SHA-256 | Magic bytes valid, SHA-256 `fada8661...` | **PASS** |
| 12 | `mobile/seller/01_device_initial_launch.png` | 2026-11-23 02:03 | Preview APK (Redmi Note 9S `ecc57eef`) | Unauth / Login | App Launch & Login Screen (Dark Mode Landscape) | `77,933` B (`PID=19581`) | Clean Dark Mode login UI, 0 crashes | Verified visually; crisp Hybrid Design System, 0 overflow | **PASS** |
| 13 | `mobile/admin/01_device_login_post_install.png` | 2026-11-23 02:04 | Preview APK (Redmi Note 9S `ecc57eef`) | Unauth / Login | Post-Install Launch (`DEF-001`–`DEF-004` APK) | `334,449` B (`PID=19972`) | Clean install & launch | `adb install -r -t` Success; 0 app errors in logcat | **PASS** |
| 14 | *(Pending interactive sign-in on `ecc57eef`)* | 2026-11-23 03:01 | Preview APK (`PID=8301`, `211,455,766` B) | Seller / Customer | Seller QR Upload Preview & Customer Assigned Seller QR | Updated APK installed | Interactive sign-in required (MIUI blocks tap injection) | Ready on device for capture once signed in | **PENDING SIGN-IN** |

---

## 2. Uncaptured / Blocked Screenshots (Honest Disclosure)

- **Authenticated Admin & Super Admin Web Portal Screenshots (`/admin`, `/admin/payments/[id]`, `/admin/draw`, `/admin/audit-logs`):** Not captured live in this run because no plaintext staff credentials are stored in the repository and creating/modifying Preview Auth users or passwords is prohibited without separate authorization.
- **Authenticated Physical Android Role Screenshots (`mobile/admin/`, `mobile/super-admin/`, `mobile/seller/`, `mobile/customer/`):** Redmi Note 9S (`ecc57eef`) is connected, running the freshly installed post-audit APK (`org.ssfi.ssfi_lucky_draw_mobile`) on the Login screen; interactive sign-in by the device owner is required before capturing authenticated per-role screens (and MIUI blocks synthetic `input tap` injection).
