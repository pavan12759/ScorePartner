# Firebase Custom Auth Domain Report (`auth.scorepartner.in`)

**Project:** ScorePartner (`D:\ScorePartner\frontend`)  
**Firebase Project ID:** `scorepatner` (Project Number: `685168729318`)  
**Production Website (Vercel):** `https://scorepartner.in` (`https://www.scorepartner.in`)  
**Custom Auth Domain:** `auth.scorepartner.in`  
**Date:** 2026-12-22

---

## 1. Previous vs. New Configuration

| Setting | Previous Configuration | New Configuration |
|---|---|---|
| Firebase Project ID | `scorepatner` | `scorepatner` *(unchanged)* |
| Web `authDomain` (`firebase_options.dart`) | `scorepatner.firebaseapp.com` | `auth.scorepartner.in` |
| Service Worker `authDomain` (`firebase-messaging-sw.js`) | `scorepatner.firebaseapp.com` | `auth.scorepartner.in` |
| Web Google Sign-In OAuth Handler | `https://scorepatner.firebaseapp.com/__/auth/handler` | `https://auth.scorepartner.in/__/auth/handler` |
| Web Hosting (`scorepartner.in` / `www.scorepartner.in`) | Vercel (`216.198.79.1` / `5d35a7df3a9675f5.vercel-dns-017.com`) | Vercel *(unchanged)* |
| Android Package ID (`build.gradle.kts`, `google-services.json`) | `com.scorepatner` | `com.scorepatner` *(unchanged)* |
| Android Google Sign-In (`serverClientId`) | Web OAuth Client (`685168729318-1alvpokvlbduor0s3q16btu6qnfc59fc.apps.googleusercontent.com`) | Same Web OAuth Client *(unchanged; Android does not use `authDomain`)* |

> **Important codebase spelling note:** The existing Firebase project ID and Android package ID are spelled `scorepatner` (without the second `r`), so the previous `authDomain` was `scorepatner.firebaseapp.com`.

---

## 2. Files Changed & Backups

### Modified / Added Repository Files
1. `frontend/lib/firebase_options.dart`
   - Updated `DefaultFirebaseOptions.web.authDomain` from `'scorepatner.firebaseapp.com'` to `'auth.scorepartner.in'`.
   - Preserved all other `web`, `android`, `ios`, `macos`, and `windows` fields (keys/IDs/buckets untouched).
2. `frontend/web/firebase-messaging-sw.js`
   - Updated `authDomain` in `firebase.initializeApp({...})` from `"scorepatner.firebaseapp.com"` to `"auth.scorepartner.in"`.
3. `frontend/test/auth_profile_persistence_test.dart`
   - Added unit test verifying `DefaultFirebaseOptions.web.projectId == 'scorepatner'`, `DefaultFirebaseOptions.web.authDomain == 'auth.scorepartner.in'`, `DefaultFirebaseOptions.android.projectId == 'scorepatner'`, and `DefaultFirebaseOptions.android.authDomain == null`.
4. `frontend/docs/FIREBASE_CUSTOM_AUTH_DOMAIN_REPORT.md`
   - Added this report.

### Unchanged Auth-Related Files Inspected
- `frontend/lib/main.dart` (`Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform)`)
- `frontend/web/index.html` (`meta[name="google-signin-client_id"]`, Firebase JS compat `10.7.0`, `#recaptcha-container`)
- `frontend/vercel.json` (SPA routing, `/privacy-policy`, `/delete-account`, `/.well-known/assetlinks.json`)
- `frontend/lib/data/services/auth_service.dart` (Web uses `FirebaseAuth.instance.signInWithPopup(GoogleAuthProvider())`; mobile uses `GoogleSignIn(serverClientId: ...)` + `signInWithCredential`; errors handled via `mapGoogleSignInError`, including `unauthorized-domain`, `popup-blocked`, `popup-closed-by-user`)
- `frontend/lib/presentation/providers/auth_provider.dart`, `login_screen.dart`, `email_auth_screen.dart`, `phone_auth_screen.dart`
- `frontend/android/app/google-services.json`, `frontend/android/app/build.gradle.kts`, `frontend/android/app/src/main/AndroidManifest.xml`
- `backend/config/firebase.js`, `backend/middleware/auth.js` (`firebaseAuth.verifyIdToken` validates project audience, independent of `authDomain`)

### Pre-Change Backups
Saved outside the Git working tree at:  
`C:\Users\HP\.gemini\antigravity\brain\54aed64d-27f0-4548-b35d-54f2426275bc\scratch\backups\`
- `firebase_options.dart.bak`
- `firebase-messaging-sw.js.bak`
- `index.html.bak`
- `google-services.json.bak`

---

## 3. DNS Records Observed

### New Firebase Hosting Subdomain Record (`auth.scorepartner.in`)
Observed live via `Resolve-DnsName`:

| Host / Name | Type | Value / Target | Resolved IP | TTL |
|---|---|---|---|---|
| `auth.scorepartner.in` (`auth` in Hostinger) | `CNAME` | `scorepatner.web.app` | `199.36.158.100` | `14400` |

### Preserved Vercel & Root Domain Records (Untouched)
Observed live via `Resolve-DnsName`:

| Host / Name | Type | Value / Target | Purpose |
|---|---|---|---|
| `scorepartner.in` (`@`) | `A` | `216.198.79.1` | Vercel production apex |
| `www.scorepartner.in` (`www`) | `CNAME` | `5d35a7df3a9675f5.vercel-dns-017.com` | Vercel production `www` |
| `scorepartner.in` (`@`) | `TXT` | `v=spf1 -all` | Email SPF policy |
| `scorepartner.in` (`@`) | `TXT` | `google-site-verification=...` | Google Search Console verification |

---

## 4. Firebase & OAuth Configuration

1. **Firebase Hosting Custom Domain (`scorepatner`):**
   - `auth.scorepartner.in` verified and serving valid TLS (`Subject: CN=auth.scorepartner.in`, `SAN: DNS Name=auth.scorepartner.in`).
   - Serves Firebase Auth handler assets (`/__/auth/handler`, `/__/auth/handler.js`, `/__/auth/iframe`) with HTTP `200`.
2. **Firebase Authentication Authorized Domains:**
   - User confirmed adding `auth.scorepartner.in` (while keeping `scorepartner.in`, `www.scorepartner.in`, and `scorepatner.firebaseapp.com` for seamless rollout/rollback).
3. **Google Cloud OAuth 2.0 Client (`scorepatner`):**
   - **Web OAuth Client ID (public client identifier):** `685168729318-1alvpokvlbduor0s3q16btu6qnfc59fc.apps.googleusercontent.com`
   - **Authorized Redirect URI added:** `https://auth.scorepartner.in/__/auth/handler` (retaining `https://scorepatner.firebaseapp.com/__/auth/handler` during rollout).
   - **Authorized JavaScript Origins:** `https://scorepartner.in`, `https://www.scorepartner.in`, `https://auth.scorepartner.in`.
   - **Android OAuth Client (`google-services.json`, `client_type: 1`):** `package_name: com.scorepatner`, SHA-1 `471a132b480ad95c429aaf71a8fa4376ff971a50` — unchanged. *(No client secrets or private keys are stored in the frontend or included in this report.)*

---

## 5. Testing & Verification Results

### Executed Checks (Observed After Final Edits)

| Check | Result | Details |
|---|---|---|
| DNS resolution (`auth.scorepartner.in`) | **PASS** | `CNAME` → `scorepatner.web.app` → `199.36.158.100` |
| DNS preservation (`scorepartner.in`, `www.scorepartner.in`) | **PASS** | `A` `216.198.79.1` and `CNAME` `5d35a7df3a9675f5.vercel-dns-017.com` intact |
| TLS certificate on `auth.scorepartner.in:443` | **PASS** | `CN=auth.scorepartner.in`, `SAN=auth.scorepartner.in` |
| `https://auth.scorepartner.in/__/auth/handler` | **PASS (HTTP 200)** | Serves Firebase OAuth helper (`fireauth.oauthhelper.widget.initialize()`) |
| `https://auth.scorepartner.in/__/auth/handler.js` | **PASS (HTTP 200)** | Serves Firebase Auth handler JS |
| `https://auth.scorepartner.in/__/auth/iframe` | **PASS (HTTP 200)** | Serves Firebase Auth iframe helper |
| `https://scorepatner.firebaseapp.com/__/auth/handler` | **PASS (HTTP 200)** | Legacy fallback handler remains active |
| `https://www.scorepartner.in/` | **PASS (HTTP 200)** | Existing Vercel production website intact (`https://scorepartner.in/` returns `308` redirect) |
| `dart analyze` (`firebase_options.dart`, `main.dart`, `auth_service.dart`, `auth_provider.dart`) | **PASS (0 errors)** | `0` errors, `0` warnings; 1 pre-existing `info` (`withOpacity` deprecated in `lib\main.dart:251`) |
| `node --check web/firebase-messaging-sw.js` | **PASS** | Valid JS syntax |
| `flutter test --no-pub test/auth_profile_persistence_test.dart test/email_signup_validation_test.dart` | **PASS (14/14)** | Includes new `DefaultFirebaseOptions` `authDomain` test and existing Google/email auth unit & widget tests |

### 10-Point End-to-End Test Matrix Status

| # | Scenario | Status | Notes |
|---|---|---|---|
| 1 | Existing email/password login | **Unit-tested / Live Pending Deploy** | Covered in `email_signup_validation_test.dart`; run live after Vercel deploy |
| 2 | Google Sign-In on Chrome | **Pending Vercel Deploy** | Handler `https://auth.scorepartner.in/__/auth/handler` verified HTTP `200`; live browser popup test requires deploying updated web build |
| 3 | Google Sign-In on Android | **Config Verified / Device Pending** | `com.scorepatner`, `google-services.json`, and `serverClientId` untouched; verify on physical Android device |
| 4 | Existing user login | **Pending Live Verification** | Test after Vercel deploy |
| 5 | New user registration | **Pending Live Verification** | Email validation tested in unit suite; test live Google + Email new-user onboarding after deploy |
| 6 | Logout and login again | **Pending Live Verification** | Verify `_googleSignIn.disconnect()` + `_auth.signOut()` + re-login on live Chrome & Android |
| 7 | Password reset | **Not Implemented in App UI** | Codebase inspection confirmed no `sendPasswordResetEmail` / "Forgot Password" screen exists in `frontend/lib` (UI not modified per safety rules) |
| 8 | Authentication redirect / popup | **Endpoint Verified (HTTP 200)** | Web uses `signInWithPopup` pointing to `https://auth.scorepartner.in/__/auth/handler` |
| 9 | Browser refresh after login | **Pending Vercel Deploy** | Verify Firebase Auth IndexedDB persistence keeps session active across refresh on `scorepartner.in` |
| 10 | Existing production website | **PASS (Live HTTP 200)** | `https://www.scorepartner.in/` returns HTTP `200` |

---

## 6. Issues / Observations Found

1. **Initial TLS Propagation Delay (Resolved):** When `auth.scorepartner.in` DNS first propagated, `https://auth.scorepartner.in` served Firebase's fallback `*.firebaseapp.com` certificate until Firebase Hosting finished provisioning the dedicated `CN=auth.scorepartner.in` certificate. Re-checked and confirmed valid before editing code.
2. **`/__/firebase/init.json` Returns Hosting 404 (Expected & Harmless):** Because the Flutter Web app is hosted on Vercel (not deployed to Firebase Hosting), `https://auth.scorepartner.in/` and `https://auth.scorepartner.in/__/firebase/init.json` return Firebase Hosting's *"Site Not Found"* page, while `/__/auth/*` endpoints return `200`. Flutter Web initializes directly from `DefaultFirebaseOptions.web` in `firebase_options.dart`, so `/__/firebase/init.json` is not used.
3. **Password Reset Missing in UI:** No `sendPasswordResetEmail` or "Forgot Password" flow exists in `email_auth_screen.dart` or `auth_service.dart`.
4. **Android Release Fingerprints Check:** `frontend/android/app/google-services.json` only includes one SHA-1 (`471a132b480ad95c429aaf71a8fa4376ff971a50`) and no SHA-256. Confirm in Firebase Console that both the **Upload key** and **Google Play App Signing key** SHA-1/SHA-256 are registered for Play Store builds.

---

## 7. Rollback Instructions

If any issue occurs after deploying the Web update:
1. Revert `authDomain` back to `'scorepatner.firebaseapp.com'` in:
   - `frontend/lib/firebase_options.dart` (line 41)
   - `frontend/web/firebase-messaging-sw.js` (line 12)
   *(Or restore from `C:\Users\HP\.gemini\antigravity\brain\54aed64d-27f0-4548-b35d-54f2426275bc\scratch\backups\`.)*
2. Rebuild and redeploy the Flutter Web app to Vercel.
3. Ensure `scorepatner.firebaseapp.com` remains in Firebase Authentication **Authorized domains** and `https://scorepatner.firebaseapp.com/__/auth/handler` remains in Google Cloud OAuth **Authorized redirect URIs** (do not delete them during rollout).

---

## 8. Remaining Manual Steps

1. **Deploy Updated Web Build to Vercel:** Commit/push changes (when you approve deployment) so Vercel rebuilds `https://scorepartner.in` / `https://www.scorepartner.in` with `authDomain: 'auth.scorepartner.in'`.
2. **Verify Google Auth Platform Branding:** In Google Cloud Console → **Google Auth Platform / OAuth consent screen**, confirm `scorepartner.in` is in **Authorized domains** and the App Name (`ScorePartner`), logo, homepage, and privacy policy (`https://scorepartner.in/privacy-policy`) are configured.
3. **Run Live Browser & Android Checks (Items 1–6, 8–9):**
   - Test Google Sign-In in Chrome DevTools / Network tab to verify the popup opens `https://auth.scorepartner.in/__/auth/handler` with no `unauthorized-domain` or `redirect_uri_mismatch` errors.
   - Refresh the browser after login to verify session persistence.
   - Test Google Sign-In on a physical Android device (debug and Play/release build).
4. *(Optional, after 1–2 weeks of clean operation)* Keep `scorepatner.firebaseapp.com` in Firebase Auth & OAuth redirect URIs for cached service-worker clients, or remove only after confirming zero legacy traffic.
