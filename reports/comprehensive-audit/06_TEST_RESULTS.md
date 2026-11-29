# 06 — Automated & Live Test Results

**Audit Date:** 2026-11-23  
**Note:** Individual suites are reported separately (never combined into a misleading aggregate).

---

## 1. Backend & Database Test Suites

| Suite | Command | Passed | Failed | Status |
|---|---|---|---|---|
| **TypeScript Static Type Check** | `npm run typecheck` (`tsc --noEmit`) | 0 errors | 0 | **PASS** |
| **Core Backend Unit & Security Suite** | `npm test` (30 test files) | **433** | **0** | **PASS** |
| **Mobile API Phase 3.3 + Phase 5 Suite** | `node --test tests/phase3_3MobileOperations.test.ts tests/phase5MobileWorkflows.test.ts` | **42** (22 Phase 3.3 + 20 Phase 5, incl. `DEF-001` & `DEF-002` regressions) | **0** | **PASS** |
| **Disposable PostgreSQL 18 RLS & Realtime** | `node --test tests/phase2bPostgresRLSAndRealtime.test.ts` | **5** | **0** | **PASS** |

---

## 2. Flutter Mobile Test & Build Suites

| Suite | Command | Passed | Failed | Status |
|---|---|---|---|---|
| **Flutter Dependencies** | `flutter pub get` | Resolved cleanly | 0 | **PASS** |
| **Flutter Static Analysis** | `flutter analyze` | 0 issues | 0 | **PASS** |
| **Flutter Unit, Widget & Responsive Suite** | `flutter test` | **58** | **0** | **PASS** |
| **Preview Debug APK Build** | `flutter build apk --debug` (`jiyuiydzsfydjklosvvq`) | Built (`211,444,890` bytes, `2026-11-23T01:58:26+05:30`) | 0 | **PASS** |

---

## 3. Live Preview Read-Only Browser & HTTP Checks

| Check | Target | Result | Status |
|---|---|---|---|
| **Playwright Live Web Portal Capture** | `https://ssfiticket-git-preview-production-mirror-rose1996ivs-projects.vercel.app` | 10/10 pages loaded cleanly (`0` pageErrors), 3/3 `/admin*` unauth redirected to `/login` | **PASS** |
| **Live File Integrity (`/api/tickets/SSFI-000001/qr`)** | Preview API | HTTP `200`, `image/png`, `3,056` bytes, PNG magic valid, `220x220`, SHA-256 `fada866142cb7d38318327608b8e1527efe50efb71a7bceee04a8d13aec02286` | **PASS** |
| **Live Unauth Export Protection (`/api/admin/export`)** | Preview API | HTTP `401` | **PASS** |
| **Live Mobile API v1 Auth Boundary (16 checks)** | Preview `dpl_7y2yfk9KiYcm4TbQLap5SwndXoeq` | 14/14 protected endpoints returned `401 UNAUTHORIZED`, 2/2 public returned `200`, `leak=False` on all 16 | **PASS** |
| **Physical Device Live Run (`ecc57eef`)** | Redmi Note 9S | Disconnected from USB/ADB during this audit (`adb devices -l` empty); prior Phase 5 install/launch (`PID=18170`) recorded | **BLOCKED (USB Disconnected)** |
