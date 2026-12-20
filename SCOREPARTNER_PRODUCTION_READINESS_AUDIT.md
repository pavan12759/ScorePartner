# SCOREPARTNER – COMPLETE A TO Z PRODUCTION READINESS AUDIT

**Date:** December 20, 2026  
**Repository:** `D:\ScorePartner`  
**Git Baseline Commit:** `133276192e55bf2b0c4d1b1792fff5dabbd9e2c6` (`Remove live broadcast and sponsor overlay features`, dirty worktree preserved; baseline diff snapshot captured externally in session scratch before audit edits)  
**Target Domain:** `https://scorepartner.in`  
**Hosted Backend (from Render screenshot):** `https://scorepartner.onrender.com` (Render Free tier)  
**Application ID:** `com.scorepatner` *(note spelling typo: missing `r`)*  
**Firebase Project ID:** `scorepatner` *(fallback in `backend/config/firebase.js:7` still says `scorepatner-3f634`)*  
**No secrets, API keys, passwords, or private signing credentials are reproduced in this report.**

---

## 1. Executive Summary

ScorePartner is an ambitious, feature-rich Flutter + Node.js/Express + Firebase cricket scoring, team, tournament, and AI assistant platform covering Android and Flutter Web. Core foundations—such as `flutter analyze` reporting **0 compile errors**, **23/23 offline backend unit tests passing**, **217+ Flutter unit/widget tests passing**, **live MSG91 OTP verified in Render logs**, and a **successful Flutter Web release build (`50.26 MB`)**—are solid.

However, this A-to-Z audit uncovered **major security, data-integrity, cricket-scoring, Firebase-rules, and Google Play release blockers** that make the application **unsafe for public Play Store release today**.

### Safe Confirmed Fixes Applied During This Audit (Plus Earlier Play Store Hardening)
Without modifying `firestore.rules`, `applicationId`, user data, UI design, or deleting any feature, targeted fixes were applied across backend, frontend, Android manifest, and Web configs (see Section 21 for the full file list), including:
- Closed production auth-bypass risk in `MSG91` (`sendOtp`, `verifyOtp`, `resendOtp`, and `verifyAccessToken`).
- Fixed Socket.IO unauthenticated `null`-dereference remote crash (`authorizeMatchSocket`).
- Fixed guaranteed HTTP 500 `ReferenceError` on `POST /api/matches/:id/ball`.
- Stripped PII/bcrypt hashes from public `GET /api/users/*` and `GET /api/leaderboard`, disabled direct client stat overwrites (`PUT /api/users/:id/stats`), and added `DELETE /api/auth/profile` + in-app **Delete Account**.
- Fixed IDORs on tournament team registration/unregistration and cross-team join-request accept/reject.
- Mitigated phone pre-account takeover in `backend/routes/auth.js` (`PROFILE_ALLOWED_UPDATES` & verified-only lookup).
- Fixed double `/api/api/` prefix breaking all 4 client push-notification triggers, reused committed `WriteBatch` crash at 500 followers, `NotificationService.init()` context-above-`MaterialApp` crash, `BallHistoryEditScreen` `ProviderNotFoundException`, swapped tournament bowler teams, unverified `isVerified: true` during onboarding, custom-scheme `scorepartner://` deep link parsing, unvalidated URL schemes in `launchUrl`, `AIProvider` notify-after-dispose, `ai_service.dart` JSON error decoding, duplicate Web background notifications, PWA manifest colors/display mode, `scorepartner.in` Play Store pages (`privacy-policy.html`, `delete-account.html`, `assetlinks.json` template), and Help & Support actions (`scorepartner.official@gmail.com`).

### Release Decision: **RED – Not safe to release**
*(See Section 24 for exact gate criteria and reasoning.)*

### Issue Summary (Confirmed Defects Tracked in Section 19)
*(Counts reflect deduplicated confirmed issues across backend, frontend, Android, Web, and Firebase; pre-existing lint warnings are listed separately.)*

| Metric | Count |
|---|---:|
| **Critical issues** | **25** *(7 fixed locally / 2 partial — backend or UI fixed, rules open / 16 open)* |
| **High issues** | **31** *(4 fixed locally / 1 partial / 26 open)* |
| **Medium issues** | **26** *(5 fixed locally / 21 open)* |
| **Low issues** | **14** *(0 fixed locally / 14 open)* |
| **Suspected / Needs-Validation items** | **7** *(listed separately in Section 19.5)* |
| **Static analyzer (`flutter analyze`)** | 0 errors, **189 warnings**, **917 info** (1,106 total) |
| **Backend `npm audit`** | 1 moderate (`semver`, transitive), 0 high, 0 critical |
| **Tests passed** | Backend: `23` (`node --test`) + `1` script (`auth_profile_helpers.test.js`) + `6` assertions (`mobile_spp_search.test.js`); Flutter: `176` (pre-stall batch) + `21` (remaining widgets) + `20` (engine/smoke/posters) = **`217` Flutter test assertions** (`32` re-run post-fix) |
| **Tests failed / incomplete** | Backend: `3` live-Firestore assertions in `mobile_spp_search.test.js` (`7 PERMISSION_DENIED` in offline sandbox); Flutter: `1` file hung (`tournament_banner_generator_test.dart`, cancelled); Android AAB: `flutter build appbundle --release --no-pub` failed (`exit code 1`, `478.9s`, missing `annotationProcessors.json` in `:url_launcher_android:compileReleaseJavaWithJavac`) |
| **Not tested (environment/manual)** | On-device/emulator Android testing (0 `adb` devices), live production API/Firestore rules testing, live Google Sign-In/FCM/App Links verification on Play-signed build, real browser console/Web Push testing, Render paid-tier behavior, iOS build, `flutter clean` / `flutter pub get` (avoided wiping offline cache), `flutter build apk --release` |

---

## 2. Project Architecture

### Actual Tech Stack & Versions (Verified from Source)
- **Frontend:** Flutter `3.44.8` (channel stable), Dart `3.12.2` (`pubspec.yaml` SDK constraint `^3.10.4`), `190` Dart files under `frontend/lib/`.
  - Key deps: `provider ^6.1.2`, `flutter_screenutil ^5.9.3`, `firebase_core ^4.13.0`, `firebase_auth ^6.5.7`, `cloud_firestore ^6.8.0`, `firebase_storage ^13.4.6`, `firebase_messaging ^16.5.0`, `google_sign_in ^6.2.1`, `socket_io_client ^3.1.6`, `http ^1.1.0`, `mobile_scanner ^7.5.0`, `qr_flutter ^4.1.0`, `flutter_tts ^4.0.0`, `audioplayers ^6.0.0`, `geolocator ^14.0.2`, `app_links ^7.0.0`, `image_picker ^1.2.1`, `image_cropper ^12.2.1`, `share_plus ^13.3.0`, `screenshot ^3.0.0`, `gal ^2.3.3`, `url_launcher ^6.2.1`.
  - Unused deps in `pubspec.yaml`: `sendotp_flutter_sdk`, `record`, `google_maps_flutter`, `geocoding`, `permission_handler`, `dio`, `go_router`, `cupertino_icons`.
- **Android Native:** Kotlin `2.2.20`, Gradle `8.14`, `compileSdk = 37` *(preview!)*, `ndkVersion = "25.2.9519653"` *(EOL!)*, `firebase-bom:33.7.0`, custom overlay service `com.scorepatner.bubble.FloatingBubbleService`, `MainActivity.kt` (`MethodChannel` for floating bubble + notification channel `scorepartner_alerts`).
- **Host JDK:** `OpenJDK 25.0.1` on `PATH` (incompatible with Gradle 8.14); Android Studio bundles **JDK 21 (`21.0.8`)** at `C:\Program Files\Android\Android Studio\jbr`.
- **Web & Hosting:** Flutter Web hosted on **Vercel** (`frontend/vercel.json`) with SPA rewrites, `scorepartner.in` apex domain, static Play Store pages (`privacy-policy.html`, `delete-account.html`), and `.well-known/assetlinks.json`.
- **Backend:** Node.js `v22.19.0`, `express ^4.18.2` (`4.22.3` lock), `firebase-admin ^14.5.1`, `socket.io ^4.6.1` (`4.8.3` lock), `helmet ^8.3.0`, `express-rate-limit ^8.6.1`, `express-validator ^7.3.2`, `jsonwebtoken ^9.0.2` (`9.0.3` lock), `bcryptjs ^2.4.3`, `node-cache ^5.1.2`, `@google/genai ^2.22.0`, `dotenv ^16.6.1`, `cors ^2.8.5`.
  - **API Base URL:** `https://scorepartner.onrender.com/api` (hardcoded default in `frontend/lib/core/constants/app_constants.dart:9`; Socket URL `https://scorepartner.onrender.com` at line 12).
  - **Routes:** `/api/health`, `/api/proxy`, `/api/auth/*`, `/api/users/*`, `/api/matches/*`, `/api/teams/*`, `/api/tournaments/*`, `/api/leaderboard`, `/api/notifications/*`, `/api/ai/*`.
- **Database / Rules:** Firebase Firestore (`firebase.json` deploys root `firestore.rules` [227 lines]; `backend/firestore.rules` [59 lines] is a stale divergent copy). **No `storage.rules` or `firestore.indexes.json` exist in the repository.**
- **Live Streaming:** **NOT IMPLEMENTED** (removed in commit `1332761`).

---

## 3. Complete Feature Inventory

| Domain | Feature | Status | Notes |
|---|---|---|---|
| **Auth** | Email/Password signup & login | Implemented (gaps) | Missing forgot-password & email verification (`email_auth_screen.dart`, `auth_service.dart:600`); backend email auth mints no Firebase Auth session |
| **Auth** | Google Sign-In | Implemented | Android native + Web popup; only 1 SHA-1 in `google-services.json` |
| **Auth** | Phone OTP (MSG91 Widget) | Implemented | Live send & verify confirmed in Render logs; dev fallback now strictly gated |
| **Auth** | Onboarding | Implemented | Fixed hardcoded `isVerified: true` |
| **Auth** | Account Deletion | Implemented (this session) | `DELETE /api/auth/profile` + Settings UI + `delete-account.html` |
| **Home** | Live/Past/Nearby Matches & News | Implemented (perf issues) | Unbounded Firestore queries; dead `onRetry` in `_MatchesNearYouSection` |
| **Home** | Help & Support (FAQs, Email, Terms) | Implemented (this session) | `scorepartner.official@gmail.com` + `mailto:` query + in-app FAQ/Terms dialogs |
| **AI** | ScorePartner AI Chat & News & Poster Gen | Implemented | Multi-provider router (Groq/OpenRouter/NVIDIA/Zhipu/Gemini); `aiTools.js` has stat field mismatch |
| **Matches** | Create/Edit/Delete Match, Toss, Scoring, Scorecard, Summary, Highlights, Posters, Test Match, Super Over, DLS, MVP, Umpire Reviews, Floating Bubble | Implemented (bugs) | Several critical scoring/data-integrity bugs (see Section 6) |
| **Matches** | Ball History Edit | Implemented (fixed crash) | Wrapped in `ChangeNotifierProvider<ScoringProvider>` |
| **Teams** | CRUD, QR/Link Invites, Join Requests, Captain/VC, Team Poster | Implemented (bugs) | `spTId` collision, 100-team cap, permission mismatches |
| **Tournaments** | CRUD, Registration, Fixtures, Points Table, Playoff/NRR Calculator, Flowchart, Posters | Implemented (bugs) | Rematch collision, co-admin start blocked, all-out NRR & winner unset; legacy mock screens exist |
| **Ground Search** | Places Autocomplete (ArcGIS/Nominatim/Photon/Open-Meteo) & Ground Profile | Implemented (bugs) | Photon tag drop for cities, rate-limit skip, race condition |
| **Social / Chat** | Follow/Unfollow, Followers, Direct Chat, Reactions | Implemented (bugs) | Keystroke stream recreation, base64 images, missing voice-recording UI |
| **Notifications** | FCM Push + In-App Inbox | Implemented (fixed criticals) | Context & `/api/api/` fixed; cross-user client `fcmTokens` read still blocked by rules |
| **Live Streaming** | RTMP / WebRTC / Broadcast / Sponsor Overlays | **NOT IMPLEMENTED** | Removed in `1332761`; stale `broadcasts` rules remain in `firestore.rules` |

---

## 4. Frontend Audit Summary
- **Analyzer:** `0` errors, `189` warnings (unused imports, unused elements, unnecessary `!` casts, dead code), `917` info (`withOpacity` deprecated, `Share.share` deprecated, etc.).
- **Duplicate / Dead / Stray Files:**
  - `widgets/common/match_card.dart` (duplicate of `widgets/match/match_card.dart`)
  - `screens/main/profile_screen.dart` (unused legacy stub with TODOs; `main_navigation.dart` uses `screens/profile/profile_screen.dart`)
  - `screens/auth/splash_screen.dart` (unused duplicate; `main.dart` uses `screens/splash/splash_screen.dart`)
  - `screens/main/live_feed_screen.dart`, `screens/main/leaderboard_screen.dart`, `screens/main/my_cricket_screen.dart`
  - `data/models/match_model_temp_dummy.dart`, `debug_dump_matches.dart`, `recalculate_stats_script.dart`, `debug_braces.py`, `widgets/debug/debug_error_widget.dart`, `data/services/voice_announcement_service.dart`, `data/services/messaging_service.dart`
  - Dead/mock screens: `tournaments_screen.dart`, `tournament_setup_screen.dart`, `TournamentListScreen` inside `my_teams_screen.dart`
  - Unused `home_screen.dart` dead code (~1,000 lines: `_showCreateTournamentSheet`, `_getPlayerTournamentMatches`, `_showCreateMatchSheet`).
- **Missing Runtime Assets:** `assets/images/default_avatar.png` (`image_utils.dart:19`, `search_screen.dart:419`), `assets/images/placeholder.png` (`tournament_details_screen.dart:6922`), `assets/images/logo.png` & `default_profile.png` (`app_constants.dart:134-135`).
- **Controller/Stream Leaks:** `manage_access_dialog.dart:16`, `player_selection_dialogs.dart:156`, `match_initialization_dialog.dart:116`, `team_details_screen.dart:304,706`, `team_poster_screen.dart:268`, `tournament_join_requests_screen.dart:89`, `tournament_details_screen.dart:371,3383,4675,6634`, `voice_message_player.dart` subscriptions, `auth_provider.dart:43`, `auth_service.dart:47`.
- **Dead / Misleading UI Buttons:** `home_screen.dart:1943` (`_MatchesNearYouSection` `onRetry: () {}`), `match_detail_screen.dart:960` (Refresh stub), `match_summary_screen.dart:33` (Share stub), `login_screen.dart:516,525` (Terms/Privacy spans have no tap handler), `chat_list_screen.dart:268` (FAB snackbar only), `chat_screen.dart:1083` (dead square button), `my_matches_screen.dart:1815` (`Mark all read` no-op + mock notifications), `profile_screen.dart:734` (`Recalculate All Stars (Fix)` debug item visible to users).

## 5. Authentication Audit
- **Email/Password:** Works via Firebase Auth client; **no forgot-password (`sendPasswordResetEmail`) and no email verification (`sendEmailVerification`)**. Backend email/password auth (`routes/auth.js:241-352`) creates no Firebase Auth user/custom token, so backend-only email users cannot pass `request.auth != null` in Firestore rules. Password `.trim()` mutates intentional leading/trailing whitespace (`auth_service.dart:500`).
- **Google Sign-In:** Android native + Web popup implemented cleanly; `google-services.json` has only 1 Android SHA-1 (`SUSPECTED` debug-only — must verify upload + Play App Signing keys).
- **Phone Auth / MSG91:** Verified live on Render (`send` + `verify` succeeded). **Fixed** `verifyAccessToken()` fail-open bypass & gated dev OTP behind `NODE_ENV !== 'production' && ALLOW_DEV_OTP === 'true'`. Phone resend button in `phone_auth_screen.dart:1020` calls `_sendOtp()` instead of `resendOtp()`, lacks re-entry guards, and timer lacks `mounted` check. Backend has no per-phone OTP rate limit.
- **Account Hijacking (Fixed partially in backend):** Removed `phoneNumber` from `PROFILE_ALLOWED_UPDATES`, required `isVerified === true` on primary lookup, updated `pickBestUserDoc`. **Firestore rules still allow users to edit `phoneNumber`/`isVerified` directly** (must be patched after owner review!).
- **Account Deletion:** Added `DELETE /api/auth/profile` + in-app button + `delete-account.html`. Remaining gaps: no loading blocker while awaiting request, no re-authentication prompt, leaves dangling references in others' `followers`/`following`/`chats` (causing infinite `"Loading..."` in `ChatListScreen`), and custom JWTs stay valid until expiry (no revocation check).
- **Session Expiry:** `api_service.dart:326` clears token unawaited on 401 and doesn't sign out `AuthProvider` when token refresh also returns 401.

## 6. Cricket Match Module Audit
Multiple **CRITICAL** data-integrity & crash bugs remain (except `BallHistoryEditScreen` provider crash and swapped tournament bowler teams, which were fixed):
1. **`run_out` / `hit_wicket` underscore mismatch** corrupts bowling wickets, fielding stats, MVP, commentary, and dismissal text.
2. **`FielderSelectionDialog` returns `playerName` instead of `playerId`** as `fielderId`.
3. **`updateMatch()` returns `false` silently** and `ScoringProvider` ignores it everywhere (phantom Socket.io broadcasts, desynced undo/completion).
4. **Non-transactional `scoreBall()` & non-idempotent completion:** concurrent/rapid taps lose balls; double-complete/undo+re-complete double-counts team stats & tournament leaderboards.
5. **`undoLastBall()`** blindly calls `removeLast()` (deletes trailing `SYSTEM` event instead of ball, fails to roll back team/tournament stats, doesn't snapshot `currentBattingTeam`).
6. **Super Over bugs:** `onMatchTie` drops tying ball; `resolveTie` overwrites `oversPerSide: 1` & hardcodes `team1` batting first; `currentInnings == 4` chase ignored; `overs_tab`/`scorecard_tab`/`match_summary` mix Super Over & main innings.
7. **Other scoring bugs:** `Retired Hurt` increments wickets & marks `isOut: true`; No-balls excluded from balls faced; `'bowl'` vs `'field'` `tossDecision` swaps 1st/2nd innings; `MatchScoringTab` crashes on innings-ending wicket (`_showNewBatsmanDialog` always called + no `orElse`); `notifyListeners()` during `build()`; `Swap Strike` doesn't persist to Firestore; `recalculateFromBallByBall` corrupts striker/penalty extras; `EditBallDialog` strips Test metadata; `DlsCalculatorCard` reads wrong team & base-10 overs; `CreateMatchScreen` empty squad crash & allows same-team manual matches; `MatchScorecardScreen` wrong RR & FOW; `MatchHighlightsGeneratorScreen` stores raw base64 PNGs inside match doc (1 MiB limit); `SocketService.dispose()` disconnects app-wide singleton; `ManageMatchesScreen` hides upcoming matches.
- **Verified Passing Logic:** All 15 Test match engine tests (`test_match_engine_test.dart`) and 6 backend match/umpire stats tests passed.

## 7. Team and Player Module Audit
- `getTeamsWhereUserIsPlayer` scans only **100 newest teams** globally (older teams vanish for non-captains).
- `getUserTeams` queries only `captainId == userId` (hides teams from creators who transferred captaincy, VCs, co-admins, and players).
- `spTId` in `create_team_screen.dart:361` takes last 8 digits of epoch ms (collides every `27.78` hours!).
- `_lookupPlayer` in `create_team_screen.dart:217-249` leaks previous player's UID on failed search.
- `updateTeam` drops non-name fields when renaming (`firebase_data_service.dart:1248-1260`).
- `changeCaptain` and `_removePlayer` leave stale `viceCaptainId` permissions.
- `MyMatchesScreen` skips non-captain teams when `spPId` is empty and has no `try/catch` (infinite spinner on error).
- `ProfileScreen` computes fake `TEAMS` count (`matches * 0.3`), fabricates fake Instagram handles when blank, shows Camera on Web, has broken Edit Profile modal spinner, and shows `Innings = matches` / `Average = runs / matches`.

## 8. Tournament Module Audit
- **Rematch collision (CRITICAL):** Unlinked playoff fixtures match completed league matches solely by `(team1Id, team2Id)`, crowning a Champion before the Final is played (`tournament_fixture_engine.dart:476`, `tournament_flowchart_view.dart:450`, `tournament_details_screen.dart:2471`).
- **Co-admins blocked from starting matches (CRITICAL):** `_startOrResumeMatch` hardcodes `createdBy: _tournament.organizerId`, violating `firestore.rules:90-91`.
- **`updateTournamentStandings` (CRITICAL):** Scans ALL completed matches DB-wide, includes knockout rounds in league points table, violates ICC all-out overs quota in NRR, and never writes `winnerId`, `runnerUpId`, or `status: 'completed'`.
- **Predictable tournament invite token** (epoch ms base36, no expiry, no revoke); `updateTournamentJoinRequestStatus` ignores `status == 'pending'`, `maxTeams`, and `addTeamToTournament` return value.
- **Flowchart fake `BYE` node** after Round 1 winner advances; `toImage(pixelRatio: 2.5)` OOM risk on large brackets.
- **Playoff calculator** declares `"Clinched (100%)"` from 2,048 random Monte Carlo samples and ignores Ties/NR.
- **QR URL uppercase bug:** `extractTeamSptId` uppercases Firestore doc IDs in `/join/team/<docId>?invite=...`.
- **`TournamentPointsTable`** mutates `_simulatedOutcomes` inside `build()`.

## 9. Ground Search and Location Audit
- **Photon fallback drops all cities/villages** (`places_service.dart:452` forces `osm_tag: _sportsOsmTags` even when `prioritizeGrounds == false`).
- **Second Nominatim query skipped** due to immediate rate-limit check (`waitForRateLimit: false` at line 141).
- **Village ranking:** `isCricket` (+95) outranks city prefix match (+85); omits `hamlet`/`locality`/`municipality`.
- **`PlacesAutocompleteField` race condition:** Slow `getPlaceDetails` A can overwrite selected place B; no `didUpdateWidget`.
- **Coordinate validation:** `_isIndiaResult` doesn't verify finite/range lat/lng; `LocationUtils.calculateDistanceKm` can return `NaN` (`sqrt(1 - a)` unclamped).
- **GroundProfileScreen:** Swallows errors, ignores coordinates & `'ongoing'`/`'upcoming'` statuses, prints `"Match Tied won by "`.
- **No paid Google Maps API introduced** (unused `google_maps_flutter` remains in `pubspec.yaml` and should be removed).

## 10. Live Streaming Audit
- **Status: NOT IMPLEMENTED.**
- Full scan across all `190` Dart files and `pubspec.yaml` confirmed zero WebRTC/RTMP/Agora/HLS/broadcast code (removed in commit `1332761`). Only camera QR/image picking, `StreamController.broadcast()`, and two poster UI labels remain. Stale `match /broadcasts/{broadcastId}` rules remain in root `firestore.rules:124-147`.

## 11. Notification Audit
- **Android channel & sound match:** `scorepartner_alerts` (`IMPORTANCE_HIGH`) + `scorepartner_notification.wav` align across `AndroidManifest.xml`, `MainActivity.kt`, and `backend/routes/notifications.js`.
- **Fixed in this audit:** `NotificationService.init()` context-above-`MaterialApp` crash, double `/api/api/` URL prefix on all 4 push triggers, reused committed `WriteBatch` at 500 followers, and duplicate Web background notifications + missing `notificationclick` in `firebase-messaging-sw.js`.
- **Still broken / blocked:**
  - **Cross-user `fcmTokens` client reads blocked by `firestore.rules:61-62`:** `firebase_data_service.dart:3139,3769,3951` read other users' tokens directly on the client → `PERMISSION_DENIED` (no push sent!). Must move token lookup to backend Admin SDK.
  - **Web FCM `getToken()` lacks `vapidKey`** + permission race with `setupForUser()`.
  - **Duplicate foreground notification sound** if FCM and Firestore snapshot arrive >1.2s apart.
  - **`POST /api/notifications/send` still trusts client-supplied `tokens` & `title`/`body`**, and `POST /api/notifications/match-start` trusts client `playerIds`/`team1Name`/`team2Name` without 500-token chunking or dedupe.
  - `MainActivity.kt` creates notification channel only in `onCreate()` (misses cold-start background pushes before Activity launch).

## 12. Backend & API Audit
- **Fixed:** `MSG91 verifyAccessToken` & dev OTP fail-closed guard, Socket.IO `authorizeMatchSocket` null crash + `scorerId` check, `POST /api/matches/:id/ball` `ReferenceError`, `GET /api/leaderboard` PII dump + `limit` cap, `GET /api/users/*` PII stripping + `PUT /:id/stats` lockout, `DELETE /api/auth/profile`, `tournaments.js` register/unregister IDOR + transaction, `teams.js` cross-team join-request IDOR + transaction, `server.js` prod CORS regex gating + `/api/proxy` port/creds/redirect/timeout + global JSON error handler, `notifications.js` rate limiter IPv6 `ipKeyGenerator`.
- **Remaining:**
  - `teams.js:146-160` (`PUT /:id`): vice-captain can replace `captainId`/`adminIds`/`players`; inconsistent `adminIds` checks across team routes.
  - `matches.js:207-220`: `PUT /:id` `protectedFields` omits `scorers`, `scorerId`, `umpires`, `umpireReviews`, `statsProcessed`, `playerIds`, `tournamentId`, `createdAt`; `DELETE` & `rollback-stats` allow temporary scorers!
  - `POST /api/matches`, `/teams`, `/tournaments`: spread `...req.body` (mass assignment).
  - `POST /api/users/achievements`: allows arbitrary unvalidated achievement objects.
  - `POST /api/notifications/send` & `/match-start`: client-supplied tokens/playerIds/unbounded fan-out.
  - `leaderboard.js:13`: queries non-existent `totalRuns` field.
  - `aiTools.js`: reads wrong stat fields (`matchesPlayed`/`totalRuns`) and queries `player1Id`/`player2Id` instead of `playerIds`.
  - `newsService.js:270-289`: unbounded recursive redirects + no response size cap.
  - `match-stats-service.js`: full-collection scan on `/recalculate-my-stats`, no lock, global `nameLowercase` collision.
  - `auth.js`: no email/password strength policy, no per-phone OTP limit, no `JWT_SECRET` startup check, no `algorithms: ['HS256']`, no `checkRevoked: true`, `PUT /profile` uses `.set(merge:true)` (resurrects deleted doc), no dummy bcrypt timing mitigation.
  - **PII/secrets in logs:** full phone numbers/emails/FCM tokens logged; `msg91-service.js:297` & `newsService.js:225` pass API keys in URL query strings; `server.js:211` & `socket_service.dart:61` accept/send tokens in query strings.
  - **Memory leaks / volatile state:** `usageLimit.js` `userUsage` Map, `newsCache` unbounded `maxKeys`, `pendingWidgetRequests` Map, `usageLimit` burns 4 credits on failing fallback chain.
  - **Dependency audit (`npm audit`):** 1 moderate transitive vulnerability (`semver`, `GHSA-rfgr-cjwv-66j6`, `fixAvailable: true`), 0 high, 0 critical.

## 13. Firebase Audit
- **Root `firestore.rules` (active via `firebase.json`) vs `backend/firestore.rules` (stale):** `backend/firestore.rules` is severely outdated (missing `chats`, `fcmTokens`, `followers`, `joinRequests`, `processed_matches`, wrong `notifications` path & `teams.players` type). Must delete/sync it.
- **Root `firestore.rules` CRITICAL exposures (NOT auto-modified per safety rule — plan below):**
  1. `users/{userId}` `allow read: if true` (line 42) exposes `password` hashes, `email`, `phoneNumber`, `dob` publicly!
  2. `users/{userId}` `allow create` (line 43) & `update` (line 46) lack field locks on `isVerified`, `phoneNumber`, `email`, `spPId`, and creation-time stats/stars/titles!
  3. `processed_matches/{matchId}` (line 82) allows client writes (breaks stat idempotency).
  4. `teams` / `tournaments` public reads expose secret `inviteToken`s!
  5. `matches` `allow update` (lines 92-98) lets scorers overwrite `createdBy`/`adminIds`/`scorerIds`/`umpireReviews`.
  6. `notifications` `allow create` (line 53) lets any signed-in user spam any inbox.
  7. `chats` & `messages` (lines 190-204) lack `senderId` & participant immutability.
  8. `umpireReviews` (lines 112-119) lacks `resource.data.reviewerId == request.auth.uid` on update.
  9. `reels` (line 209) `resource.data == null` bug (should be `resource == null`).
  10. `broadcasts` (lines 124-147) stale rules + missing `userId` check.
- **Missing files:** `storage.rules` (bucket access unverified in repo!) and `firestore.indexes.json` (composite queries rely on manual Console setup).
- **Project ID mismatch:** `backend/config/firebase.js:7` fallback `'scorepatner-3f634'` vs `'scorepatner'`.

## 14. Security & Privacy Audit Summary
- **Confirmed Secrets Check:** `git ls-files` confirmed `backend/.env` and service account keys are **NOT** tracked (`.gitignore` covers `backend/.env`). `firebase_options.dart` and `google-services.json` contain standard Firebase client identifiers (verify API key restrictions in Google Cloud Console!). No secret values are printed here.
- **Highest-Risk Remaining Attack Paths:**
  1. Unauthenticated Firestore dump of `users` (including bcrypt password hashes & phone numbers).
  2. Client-side spoofing of `isVerified`, stats, stars, and `processed_matches` via Firestore rules.
  3. Exposed `inviteToken`s in public `teams`/`tournaments` Firestore docs.
  4. Client-supplied FCM token relay in `POST /api/notifications/send`.
  5. Team/Match privilege escalation via `PUT /api/teams/:id`, `PUT /api/matches/:id`, and `firestore.rules`.
  6. Global `usesCleartextTraffic="true"` on Android release manifest.

## 15. Performance Audit
- **Render Free Tier Cold Starts:** Confirmed from user's Render screenshot (`Free` tier) — idle spin-down causes ~30–60s cold starts on mobile OTP/scoring/AI.
- **Web Bundle:** `flutter build web --release --no-pub` built `50.26 MB` (`build/web`). `CupertinoIcons.ttf` tree-shaken 99.4% (unused dep!), `MaterialIcons-Regular.otf` tree-shaken 96.8%.
- **Assets:** `frontend/assets/` totals ~1.07 MB, of which **~766 KB (~72%) is unused** (`app_icon_fg.png` 407 KB, `cricket_qr_logo.png` 100.7 KB, `banner_*.jpg` 201.7 KB, `notification_chime.wav` 56 KB + duplicate `res/raw/scorepartner_notify.wav` 57.4 KB).
- **Excessive Firestore Reads:** Unbounded `getLiveMatches`, `streamPastMatches`, `updateTournamentStandings` (global completed scan), `searchUsers` (up to 240 reads/search), duplicate `ViewerService.streamViewerStats` listener in `MatchDetailScreen`, keystroke stream/future recreation in `ChatScreen`/`ChatListScreen`, N+1 loops in notifications/umpire reviews/team posters.
- **Memory & Rendering:** Unbounded static caches (`_base64Cache`, `_teamFutureCache`, `_arcgisSuggestions`, `_detailsCache`), uncompressed base64 PNGs inside Firestore docs (1 MiB limit risk), non-lazy `ballByBall` `Column` in `live_tab.dart`, `LAYER_TYPE_SOFTWARE` per-frame `Paint` allocations in floating bubble Kotlin views, `toImage(pixelRatio: 2.5)` OOM risk on large brackets, fixed unskippable 3.4s splash screen.
- **Startup & Rebuild:** `LayoutBuilder` wrapping `MultiProvider`/`ScreenUtilInit` in `main.dart:183`; `ErrorWidget.builder` reassigned on every rebuild.

## 16. Android Audit
- **Release Signing:** Still `signingConfigs.getByName("debug")` (`build.gradle.kts:34-39`).
- **R8 / ProGuard:** Disabled (`isMinifyEnabled`, `isShrinkResources`, `proguard-rules.pro` absent).
- **SDK/NDK/JDK:** Preview `compileSdk = 37`, EOL `ndkVersion = "25.2.9519653"` forced globally, `PATH` uses **JDK 25.0.1** (incompatible with Gradle 8.14). Bundled Android Studio **JDK 21 (`21.0.8`)** exists. All 6 prebuilt debug `.so` files checked had `PT_LOAD p_align >= 0x4000` (16 KB/64 KB compliant).
- **Kotlin Cross-Drive Cache Error:** `build_aab.txt` revealed `IllegalArgumentException: this and base files have different roots: C:\Users\HP\AppData\Local\Pub\Cache\... and D:\ScorePartner\frontend\android` (explaining 236 `.kotlin/errors/*.log` files).
- **Permissions:** Unused `RECORD_AUDIO` (+ `record` dep), unused `firebase-analytics` injecting `AD_ID` + AdServices permissions without disclosure, unused `google_maps_flutter` injecting `glEsVersion=0x00020000 required="true"`, `usesCleartextTraffic="true"` enabled globally.
- **Native Floating Bubble Bugs:** `FloatingBubbleService.kt:142` checks API 29 instead of API 34 (`UPSIDE_DOWN_CAKE`) for `FOREGROUND_SERVICE_TYPE_SPECIAL_USE`; `stopSelf()` before `startForeground()`; duplicate overlay leak; recursive `collapseCard()`; missing `handler.removeCallbacksAndMessages(null)`; `WRAP_CONTENT` drag math; 10dp clipping; `PopupMenu` on Service context; full-color `ic_launcher` small icon; IEEE-754 truncation in `oversToTotalBalls()`; `MainActivity.kt` misses cold-start `matchId` & FGS exceptions.
- **Deep Links:** `AndroidManifest.xml` has `http://scorepartner.in` inside `autoVerify="true"` and omits `www.scorepartner.in`; `assetlinks.json` has placeholder SHA-256.
- **Build Artifacts:** `flutter build appbundle --release --no-pub` with Android Studio JDK 21 **FAILED** (`exit code 1`, `478.9s` / Gradle `7m 55s`). It passed Kotlin fallback compilation and Dart/font tree-shaking (`MaterialIcons-Regular.otf` shrunk `97.1%`, `1,645,184 → 48,228` bytes), then failed at `:url_launcher_android:compileReleaseJavaWithJavac` because `D:\ScorePartner\frontend\build\url_launcher_android\intermediates\annotation_processor_list\release\javaPreCompileRelease\annotationProcessors.json` did not exist (likely stale/corrupt Gradle build dir from prior failed JDK-25 builds or missing `flutter clean`).

## 17. Web and Domain Audit (`https://scorepartner.in`)
- **Working locally:** `flutter build web --release --no-pub` succeeded (`50.26 MB`). WebAssembly dry-run flagged JS interop incompatibilities in `flutter_tts-4.2.5` and `socket_io_common-3.1.1`.
- **Fixed in this audit:** `index.html` OG/Twitter tags → `https://scorepartner.in/`; `vercel.json` excludes `.well-known/`, `/privacy-policy`, `/delete-account`; added `privacy-policy.html`, `delete-account.html`, `.well-known/assetlinks.json` template; `firebase-messaging-sw.js` duplicate push fix + `notificationclick`; `manifest.json` `"display": "standalone"` + `#FF8D48`/`#0b0d12` colors.
- **Remaining:** Missing `robots.txt`, `sitemap.xml`, canonical link, SRI `integrity` on CDN scripts, HSTS/security/SW cache headers in `vercel.json`, trailing-slash handling (`/privacy-policy/`), `www` → apex redirect verification, padded maskable icons (currently identical to standard icons), 16×16 favicon, outdated Firebase JS SDK `10.7.0`, Web `vapidKey` for FCM, dynamic OG tags for shared `/match/:id` links.
- **NOT TESTED live:** External HTTP/HTTPS/DNS/TLS/console errors on live `https://scorepartner.in` (sandbox blocks outbound requests; owner must verify in browser).

## 18. Google Play Compliance Checklist

| Requirement | Status | Details |
|---|---|---|
| Release-signed `.aab` (non-debug keystore) | **FAIL** | `build.gradle.kts:34-39` uses debug key |
| Package ID finalized (`com.scorepatner`) | **WARNING** | Missing `r`; cannot rename after publish |
| Target/Compile SDK (API 36 stable) | **WARNING** | `compileSdk = 37` preview forced; use stable 36 |
| R8 / ProGuard & Shrinking | **FAIL** | Not configured |
| Privacy Policy URL (`scorepartner.in/privacy-policy`) | **PARTIAL** | File created; must deploy & update for Geocoding/AD_ID + remove unused Mic claim |
| In-App + Web Account Deletion | **PARTIAL** | Implemented locally; push backend + web page & add re-auth/spinner |
| `FOREGROUND_SERVICE_SPECIAL_USE` & `SYSTEM_ALERT_WINDOW` justification | **FAIL** | Needs expanded subtype description + Play Console demo video + Android 10-13 crash fix |
| Data Safety / Dangerous Permissions Audit | **FAIL** | Unused `RECORD_AUDIO`, un-disclosed `AD_ID` from unused `firebase-analytics` |
| App Links (`assetlinks.json`) | **FAIL** | Placeholder SHA-256 fingerprint |
| Cleartext HTTP disabled in release | **FAIL** | `usesCleartextTraffic="true"` globally |
| 16 KB page alignment | **PASS (prebuilt)** | 6 debug `.so` libs checked have `p_align >= 0x4000`; rebuild & re-check after NDK 27/28 upgrade |
| Production Backend Availability (No Cold-Start Timeouts) | **WARNING** | Render Free tier spins down when idle |
| No Debug Features / Mock Screens Exposed | **FAIL** | `Recalculate All Stars (Fix)` in Profile Settings; mock `TournamentsScreen`/`TournamentSetupScreen`/`TournamentListScreen` |
| Live Streaming Disclosure | **N/A** | Not implemented |

---

## 19. All Discovered Bugs (Structured Registry)

### 19.1 CRITICAL Issues (25 Confirmed: 7 Fixed, 2 Partial, 16 Open)

- **BUG-C01** | Backend/Security | CRITICAL | `backend/services/msg91-service.js:365-374` | Phone OTP Auth | `verifyAccessToken()` fails open and returns `{ success: true, mobile: '919876543210' }` when MSG91 key is unset, even in production. | **Repro:** Call `POST /api/auth/otp/verify-token` without `MSG91_AUTH_KEY` set. | **Expected:** Reject with 500/400. | **Actual:** Mints valid Firebase Custom Token & JWT for hardcoded phone. | **Root cause:** Missing `NODE_ENV` & explicit dev opt-in guard. | **Fix:** Fail closed unless `NODE_ENV !== 'production' && ALLOW_DEV_OTP === 'true'`. | **Status:** FIXED | **Verification:** `playstore_security.test.js` test passed.
- **BUG-C02** | Firebase/Security | CRITICAL | `firestore.rules:41-42` | Firestore `/users` | World-readable user documents expose password hashes, emails, phone numbers, DOB. | **Repro:** Unauthenticated Firestore read on `users`. | **Expected:** Private fields readable only by owner. | **Actual:** `allow read: if true;`. | **Root cause:** Missing field/subcollection separation. | **Fix:** Restrict full `/users/{uid}` reads to owner; move private fields to subcollection or serve public profiles via backend. | **Status:** OPEN (requires approval) | **Verification:** Confirmed in source.
- **BUG-C03** | Backend/Security | CRITICAL | `backend/routes/leaderboard.js:6-27` | Leaderboard API | Unauthenticated endpoint returned raw Firestore user docs (incl. bcrypt hashes, emails, phones) with uncapped `limit`. | **Repro:** `GET /api/leaderboard?limit=9999`. | **Expected:** Public fields only, capped limit. | **Actual:** Full doc spread `{ id: doc.id, ...doc.data() }`. | **Root cause:** Bypassed `sanitizePublicUser`. | **Fix:** Use `sanitizePublicUser(doc)` and clamp `limit` 1..100. | **Status:** FIXED *(schema mismatch `totalRuns` remains open)* | **Verification:** Confirmed in source & syntax/module tests pass.
- **BUG-C04** | Backend/Firebase/Security | CRITICAL | `backend/routes/auth.js:102-122,177-191,240-272`; `firestore.rules:43-49` | Phone Account Linking | Pre-account takeover via unverified `phoneNumber` set during email register/profile update. | **Repro:** Attacker sets victim's `+91...` phone with `isProfileComplete: true`; victim logs in via OTP → routed into attacker's account. | **Expected:** Only OTP-verified phones match. | **Actual:** Primary query omitted `isVerified === true`; `PUT /profile` accepted `phoneNumber`. | **Root cause:** Missing verification gate + rules protection. | **Fix:** Backend fixed (`phoneNumber` removed from `PROFILE_ALLOWED_UPDATES`, `isVerified === true` required, `pickBestUserDoc` updated); **Firestore rules still open.** | **Status:** PARTIAL (backend FIXED, rules OPEN) | **Verification:** `auth_profile_helpers.test.js` passed.
- **BUG-C05** | Backend/Crash | CRITICAL | `backend/routes/matches.js:280` | `POST /api/matches/:id/ball` | Guaranteed `ReferenceError: matchData is not defined` returns HTTP 500 after committing ball write (duplicates on retry). | **Repro:** Valid authenticated ball post. | **Expected:** 200 OK. | **Actual:** Commits tx, broadcasts, throws `ReferenceError`. | **Root cause:** `matchData` scoped inside transaction callback. | **Fix:** Use `match.team1Name`/`match.team2Name`, map 404/403. | **Status:** FIXED | **Verification:** Confirmed in source; syntax/tests pass.
- **BUG-C06** | Notifications/Crash | CRITICAL | `frontend/lib/main.dart:82`; `frontend/lib/data/services/notification_service.dart:140+` | Push Notifications | `NotificationService.init(context)` used ancestor context above `MaterialApp`. | **Repro:** Foreground FCM message or tap notification. | **Expected:** SnackBar & navigation. | **Actual:** Throws `No ScaffoldMessenger`/`Navigator` exception. | **Root cause:** Context passed from `ScorePartnerAppState` above `MaterialApp`. | **Fix:** Pass `_navigatorKey` & `_scaffoldMessengerKey`. | **Status:** FIXED | **Verification:** `dart analyze` 0 errors; `notification_navigation_test.dart` passed.
- **BUG-C07** | Notifications/API | CRITICAL | `frontend/lib/data/services/firebase_data_service.dart:3150,3701,3779,3960` | Push Notifications | Double `/api/api/` prefix caused 404 on all 4 backend push notification calls. | **Repro:** Follow user / start match / earn badge. | **Expected:** `POST .../api/notifications/*`. | **Actual:** `POST .../api/api/notifications/*` → 404 (swallowed). | **Root cause:** Leading `/api` passed to `ApiService` whose base URL already ends with `/api`. | **Fix:** Changed to `/notifications/send` and `/notifications/match-start`. | **Status:** FIXED | **Verification:** `dart analyze` 0 errors; callers verified.
- **BUG-C08** | Auth/Security | CRITICAL | `frontend/lib/presentation/screens/auth/user_onboarding_screen.dart:360` | Email Onboarding | Unverified email signups hardcoded `isVerified: true`. | **Repro:** Email signup (no verification email sent) → complete onboarding. | **Expected:** `isVerified: false`. | **Actual:** Marked verified + green badge. | **Root cause:** Hardcoded boolean ignoring existing verification state. | **Fix:** Use `currentUserModel.isVerified`. *(Also need `sendEmailVerification` & rules lock.)* | **Status:** FIXED (UI write) / Rules OPEN | **Verification:** `user_onboarding_screen_test.dart` passed.
- **BUG-C09** | Scoring/Data Integrity | CRITICAL | `match_initialization_dialog.dart:527,529`; `scoring_provider.dart:63,140,2070`; `match_model.dart:14,1333,1347,1823`; `test_match_engine.dart:2528,2705`; `match_stats_calculator.dart:121`; `mvp_calculator_widget.dart:133`; `scorecard_tab.dart:448,1040`; `overs_tab.dart:311` | Dismissals & Bowling Stats | `run_out` / `hit_wicket` underscore mismatch corrupts wickets, bowling figures, fielding stats, MVP, dismissals, commentary. | **Repro:** Score any Run Out. | **Expected:** Not credited to bowler; counts as run-out. | **Actual:** Bowler credited; fielding/MVP miss it; raw `'run_out'`. | **Root cause:** Consumers normalize `'-'` only, not `'_'`. | **Fix:** Shared `RegExp(r'[-_]')` normalization helper across all consumers. | **Status:** OPEN | **Verification:** Confirmed in source.
- **BUG-C10** | Scoring/Crash | CRITICAL | `match_detail_screen.dart:229`; `ball_history_edit_screen.dart:199`; `edit_ball_dialog.dart:181` | Edit Ball History | Guaranteed `ProviderNotFoundException<ScoringProvider>`. | **Repro:** Match Detail (admin) → Edit Ball History → Save/Sync. | **Expected:** Saves edit & recalculates. | **Actual:** Crashes (`ScoringProvider` only provided inside `LiveScoringScreen`). | **Root cause:** Missing provider wrapper in route. | **Fix:** Wrap `BallHistoryEditScreen` with `ChangeNotifierProvider(create: (_) => ScoringProvider(), ...)`. | **Status:** FIXED | **Verification:** `dart analyze` 0 errors.
- **BUG-C11** | Scoring/Data Integrity | CRITICAL | `firebase_data_service.dart:1922`; `scoring_provider.dart:469,785,863,975,1152+` | Live Scoring Persistence | `updateMatch()` catches errors and returns `false`; `ScoringProvider` ignores return value everywhere. | **Repro:** Score ball offline / on permission failure / >1 MB doc. | **Expected:** Abort & show error. | **Actual:** Mutates memory, emits phantom socket event, speaks commentary, completes match. | **Root cause:** Ignored bool return. | **Fix:** Throw on `!ok` or roll back before side effects. | **Status:** OPEN | **Verification:** Confirmed in source.
- **BUG-C12** | Scoring/Data Integrity | CRITICAL | `match_initialization_dialog.dart:725`; `match_scoring_tab.dart:3335`; `match_stats_calculator.dart:114-137`; `mvp_calculator_widget.dart:128-141` | Fielding Stats & MVP | `FielderSelectionDialog` returns `playerName` instead of `playerId` as `fielderId`. | **Repro:** Record catch/stumping/run-out. | **Expected:** UID stored in `fielderId`. | **Actual:** Name string breaks joins & creates fake MVP row. | **Root cause:** Dialog pops `.playerName`. | **Fix:** Return `player` object; store UID in `fielderId`, name in `fielderName`. | **Status:** OPEN | **Verification:** Confirmed in source.
- **BUG-C13** | Scoring/Data Integrity | CRITICAL | `scoring_provider.dart:91,414,469,1037-1139,1744,2345-2390`; `firebase_data_service.dart:1427-1444` | Concurrent Scoring & Completion | Non-transactional full-object overwrite drops concurrent balls; `increment(1)` & additive tournament updates double-count. | **Repro:** Two scorers tap simultaneously or match re-completed. | **Expected:** Serialized balls & idempotent stats. | **Actual:** Lost balls / doubled team & tournament stats. | **Root cause:** No Firestore transaction / idempotency flag. | **Fix:** Transaction on `scoreBall` + idempotent recompute from completed matches. | **Status:** OPEN | **Verification:** Confirmed in source.
- **BUG-C14** | Scoring/Tournament | CRITICAL | `scoring_provider.dart:2337-2340` | Tournament Bowler Leaderboard | Non-Test bowler leaderboards attributed bowlers to opposing team. | **Repro:** Complete limited-overs tournament match. | **Expected:** Team 2 bowlers under Team 2. | **Actual:** Swapped to Team 1 (and vice versa). | **Root cause:** Inverted `team1Id`/`team2Id` arguments. | **Fix:** Swap team1/team2 ID & Name args. | **Status:** FIXED | **Verification:** `dart analyze` 0 errors.
- **BUG-C15** | Scoring/Data Integrity | CRITICAL | `scoring_provider.dart:151,407,1110,1152-1209` | Undo Last Ball | `removeLast()` deletes trailing `SYSTEM` event instead of ball, fails to roll back team/tournament stats, desyncs stacks on error. | **Repro:** Undo ball that triggered innings break/completion. | **Expected:** Reverts ball & system events cleanly. | **Actual:** Desynced `ballByBall` vs score; stale stats. | **Root cause:** Unconditional `removeLast()` & split stack pushes. | **Fix:** Strip trailing ball + system events together; push stacks atomically; snapshot `currentBattingTeam`. | **Status:** OPEN | **Verification:** Confirmed in source.
- **BUG-C16** | Tournament/Logic | CRITICAL | `tournament_fixture_engine.dart:476-486`; `tournament_flowchart_view.dart:450-463`; `tournament_details_screen.dart:2471-2481` | Knockout/Final Progression | Rematch collision on `(team1Id, team2Id)` marks unplayed Final as completed with league result and crowns Champion early. | **Status:** OPEN
- **BUG-C17** | Tournament/Authz | CRITICAL | `tournament_details_screen.dart:3794,3816`; `firestore.rules:90-91` | Co-Admin Match Start | Hardcodes `createdBy: _tournament.organizerId`, blocking co-admins with `permission-denied` and omitting tournament `adminIds`. | **Status:** OPEN
- **BUG-C18** | Teams/Scale | CRITICAL | `firebase_data_service.dart:1116-1147` | Player Teams Query | `getTeamsWhereUserIsPlayer` scans only 100 newest teams globally — older teams vanish for non-captains. | **Status:** OPEN
- **BUG-C19** | Tournament/NRR | CRITICAL | `firebase_data_service.dart:2258-2463` | Standings & Winner | Global completed-match scan, mixes playoffs into league table, omits ICC all-out full-overs quota in NRR, never writes `winnerId`/`runnerUpId`/`status: 'completed'`. | **Status:** OPEN
- **BUG-C20** | Android/Play Store | CRITICAL | `frontend/android/app/build.gradle.kts:34-39` | Release Signing | `release` build uses debug keystore (`signingConfigs.getByName("debug")`) — rejected by Google Play. | **Status:** OPEN
- **BUG-C21** | Android/App Links | CRITICAL | `frontend/web/.well-known/assetlinks.json:8` | Verified Deep Links | Placeholder `REPLACE_WITH_PLAY_APP_SIGNING_SHA256_FINGERPRINT` breaks `autoVerify="true"`. | **Status:** OPEN
- **BUG-C22** | Android/Security | CRITICAL | `frontend/android/app/src/main/AndroidManifest.xml:21` | Transport Security | `android:usesCleartextTraffic="true"` enabled globally in release builds. | **Status:** OPEN
- **BUG-C23** | Android/Release | CRITICAL | `frontend/android/app/build.gradle.kts:34-39` | R8 / ProGuard | No `isMinifyEnabled`, `isShrinkResources`, or `proguard-rules.pro`. | **Status:** OPEN
- **BUG-C24** | Android/Build | CRITICAL | `android/build_output.txt:39-40`; `PATH` JDK `25.0.1`; `build_aab.txt` | Android Build | Gradle 8.14 fails on JDK 25 (`PATH`); even with bundled JDK 21, `C:` vs `D:` Kotlin incremental cache error forces slow daemon fallback and `:url_launcher_android:compileReleaseJavaWithJavac` failed with missing `annotationProcessors.json` (`exit code 1`, `478.9s`). | **Status:** OPEN (run `flutter clean`, set JDK 21 + `kotlin.incremental=false` or move `PUB_CACHE` to `D:`, and re-test AAB)
- **BUG-C25** | Assets/Crash | CRITICAL | `image_utils.dart:19`; `search_screen.dart:419`; `tournament_details_screen.dart:6922`; `app_constants.dart:134-135` | Missing Assets | Missing `default_avatar.png`, `placeholder.png`, `logo.png`, `default_profile.png`. | **Status:** OPEN

*(Exact Critical Count = 25 individual items: `BUG-C01`–`BUG-C25` — 7 fully fixed [`C01, C03, C05, C06, C07, C10, C14`], 2 partial [`C04, C08`], 16 open.)*

### 19.2 HIGH Issues (31 Confirmed: 4 Fixed, 1 Partial, 26 Open)
*(Grouped cleanly with exact file/line, root cause, fix & status)*

| ID | Category | File & Line | Problem / Root Cause | Status |
|---|---|---|---|---|
| **BUG-H01** | Backend/Authz | `backend/routes/tournaments.js:136-198` | Tournament register/unregister IDOR + missing tx/team check | **FIXED** |
| **BUG-H02** | Backend/Authz | `backend/routes/teams.js:485-586` | Cross-team join-request accept/reject IDOR + missing tx | **FIXED** |
| **BUG-H03** | Backend/Authz | `backend/routes/teams.js:146-160,239+` | Vice-captain can overwrite `captainId`/`adminIds`/`players`; inconsistent `adminIds` checks | OPEN |
| **BUG-H04** | Backend/Abuse | `backend/routes/notifications.js:48-113` | `POST /send` accepts client-supplied FCM tokens & arbitrary `title`/`body` | OPEN |
| **BUG-H05** | Backend/DoS | `backend/routes/notifications.js:119-186` | `POST /match-start` trusts client `playerIds`/team names, no 500-token chunking/dedupe | OPEN |
| **BUG-H06** | Backend/Authz | `backend/routes/matches.js:36-47,207-220,378,500`; `firestore.rules:92-99` | Scorer can overwrite `scorers`/`umpires`/`statsProcessed`, delete match, or roll back stats | OPEN |
| **BUG-H07** | Firebase/Rules | `firestore.rules:43-49,80-83` | `users` `create` & `processed_matches` allow forging stats/stars/titles & resetting idempotency | OPEN |
| **BUG-H08** | Firebase/Security | `firestore.rules:151-152,217-218`; `backend/routes/teams.js:290-297` | Secret `inviteToken` exposed in public docs; weak `Math.random()` PRNG | OPEN |
| **BUG-H09** | Backend/Security | `backend/routes/users.js:240-296` | Arbitrary achievement forgery via `POST /api/users/achievements` | OPEN |
| **BUG-H10** | Notifications/Crash | `frontend/lib/data/services/firebase_data_service.dart:3664-3695,3728-3759` | Reused committed `WriteBatch` crashes at 500 followers | **FIXED** |
| **BUG-H11** | Auth/UX | `email_auth_screen.dart`; `auth_service.dart:600` | Missing Forgot Password (`sendPasswordResetEmail`) & email verification | OPEN |
| **BUG-H12** | Web/Notifications | `frontend/web/firebase-messaging-sw.js:24-37` | Duplicate background push notifications & missing `notificationclick` | **FIXED** |
| **BUG-H13** | Web/Notifications | `frontend/lib/data/services/notification_service.dart:253,275`; `main.dart:82` | Web `getToken()` lacks `vapidKey` + permission race on first launch | OPEN |
| **BUG-H14** | Notifications/Audio | `notification_service.dart:128-132,173,232-242` | Duplicate foreground notification sound if >1.2s apart | OPEN |
| **BUG-H15** | Chat/Performance | `chat_screen.dart:141,535,746`; `chat_list_screen.dart:156,231`; `firebase_data_service.dart:3511` | Keystroke stream/future recreation + `markMessagesAsRead` composite index query | OPEN |
| **BUG-H16** | Firebase/Rules | `firestore.rules:61-62` + `firebase_data_service.dart:3139,3769,3951` | Client reads of other users' `fcmTokens` blocked by rules (`PERMISSION_DENIED`) | OPEN |
| **BUG-H17** | Auth/Consistency | `auth_service.dart:360-384`; `notifications_screen.dart:17`; `profile_screen.dart:1623+` | JWT-only MSG91 fallback leaves `FirebaseAuth.currentUser == null`, breaking screens | OPEN |
| **BUG-H18** | Performance | `firebase_data_service.dart:1574,1664,385,1761`; `match_detail_screen.dart:584` | Unbounded live/past/search queries & duplicate viewer stream | OPEN |
| **BUG-H19** | Scoring | `match_initialization_dialog.dart:530`; `scoring_provider.dart:151,206` | `Retired Hurt` counts as wicket & permanently marks batter out | OPEN |
| **BUG-H20** | Scoring | `scoring_provider.dart:206,289`; `match_model.dart:486`; `test_match_engine.dart:916,2392` | Missing `dismissedBy`/`bowlerName`/`fielderName` on dismissal; No-ball excluded from balls faced | OPEN |
| **BUG-H21** | Scoring | `create_match_screen.dart:275`; `toss_selection_dialog.dart:80`; `scorecard_tab.dart:121` | `tossDecision` `'bowl'` vs `'field'` swaps 1st/2nd innings | OPEN |
| **BUG-H22** | Scoring/Crash | `match_scoring_tab.dart:121,277,3342,3404,178,2211` | Wicket ending innings crashes `_showNewBatsmanDialog`; `notifyListeners` during `build()`; `Swap Strike` doesn't persist | OPEN |
| **BUG-H23** | Scoring | `scoring_provider.dart:597,733-871`; `overs_tab.dart:26`; `scorecard_tab.dart:154`; `match_summary_screen.dart:293` | Super Over drops tying ball, overwrites `oversPerSide: 1`, wrong batting order, mixes balls/scores | OPEN |
| **BUG-H24** | Scoring/Data | `match_model.dart:424-538`; `edit_ball_dialog.dart:85-181`; `dls_calculator_widget.dart:74-166` | `recalculateFromBallByBall` striker/penalty bug; `EditBallDialog` strips Test metadata; DLS wrong team & decimal overs | OPEN |
| **BUG-H25** | Matches/UI | `create_match_screen.dart:178,206,444,582,614`; `match_scorecard_screen.dart:504,573`; `match_highlights_generator_screen.dart:120`; `manage_matches_screen.dart:97`; `socket_service.dart:33,212` | Empty-squad crash, same-team manual match, wrong RR/FOW, base64 highlight 1 MB risk, hidden upcoming tab, `SocketService.dispose()` kills singleton | OPEN |
| **BUG-H26** | Teams/Tournaments | `tournaments_screen.dart`, `tournament_setup_screen.dart`, `my_teams_screen.dart:780`, `leaderboard_screen.dart`, `live_feed_screen.dart`, `my_matches_screen.dart:1815` | Live screens rendering hardcoded mock data / dead callbacks | OPEN |
| **BUG-H27** | Teams/Tournaments | `firebase_data_service.dart:1088,4174,4388,4460`; `create_team_screen.dart:217,361`; `team_details_screen.dart:501`; `tournament_details_screen.dart:1291,1421,2284,4625,5404,6473`; `tournament_flowchart_view.dart:511` | `getUserTeams` captain-only; predictable tournament invite token; `spTId` 27.8h collision & UID leak; stale VC perms; fake flowchart BYE; co-admin delete mismatch | OPEN |
| **BUG-H28** | Grounds/Location | `places_service.dart:135,364,452,779,846` | Photon drops cities/villages, second Nominatim skipped, village ranking & `hamlet` omission | OPEN |
| **BUG-H29** | Android/Kotlin/Play | `build.gradle.kts:12,13,52`; `AndroidManifest.xml:4,10,50-64`; `deep_link_parser.dart:41`; `FloatingBubbleService.kt:126,142,153,306`; `MainActivity.kt:79,158` | Deep link parser fixed (**partial**: manifest `http`/`www` open); remaining: preview `compileSdk=37`/EOL NDK 25, unused `RECORD_AUDIO`/`firebase-analytics` (`AD_ID`), Bubble API 29 vs 34 crash + FGS `stopSelf` + recursive `collapseCard()` + overlay leak, `MainActivity` cold-start & FGS catch, Play `SPECIAL_USE` justification | **PARTIAL** (`deep_link_parser.dart` FIXED) |
| **BUG-H30** | Matches/Concurrency | `frontend/lib/data/services/viewer_service.dart:61,131` | Non-transactional viewer counters and dead `cleanupStaleViewers` | OPEN |
| **BUG-H31** | Matches/UX | `frontend/lib/presentation/screens/main/my_matches_screen.dart:58-83` | Missing `try/catch` (infinite spinner on error) and skips non-captain teams when `spPId.isEmpty` | OPEN |

*(Exact High Count = 31 individual items: `BUG-H01`–`BUG-H31` — 4 fully fixed [`H01, H02, H10, H12`], 1 partial [`H29`], 26 open.)*

### 19.3 MEDIUM Issues (26 Confirmed: 5 Fixed, 21 Open)
Key confirmed issues (exact paths in module sections above):
- **BUG-M01** [FIXED] `ai_service.dart:179-181`: Unwrapped `jsonDecode` throws `FormatException` on HTML 502/504 bodies.
- **BUG-M02** [FIXED] `ai_provider.dart:21-101`: `notifyListeners()` after `dispose()`.
- **BUG-M03** [FIXED] `ai_action_handler.dart:141-147` & `news_detail_screen.dart:179`: Unvalidated `launchUrl` schemes.
- **BUG-M04** [FIXED] `backend/server.js:35-45,106-152,177`: Prod localhost CORS regex, `/api/proxy` port/creds/timeout, `scorerId` missing in `canUserScoreMatch`.
- **BUG-M05** [FIXED] `web/manifest.json` & `web/index.html` & `vercel.json`: PWA `standalone`, `#FF8D48`/`#0b0d12`, `scorepartner.in` OG tags, rewrite exclusions.
- **BUG-M06..M26** [OPEN]: `firestore.rules` missing field checks (`notifications`, `broadcasts`, `chats`/`messages`, `umpireReviews`, `joinRequests`, `teams`/`tournaments`, `reels` `resource == null`); `newsService.js` unbounded redirects; `match-stats-service.js` full scan & `nameLowercase` collision; missing `JWT_SECRET` startup check / `algorithms: ['HS256']` / `checkRevoked`; PII & query-string API keys/tokens in logs (`auth.js`, `users.js`, `notifications.js`, `msg91-service.js:297`, `newsService.js:225`, `socket_service.dart:61`); mass assignment on `POST /matches`, `/teams`, `/tournaments`; `usageLimit.js`/`newsCache`/`pendingWidgetRequests` memory leaks + Gemini missing timeout + 4-credit burn; missing input validation / uncapped query params / no per-phone OTP limit; `auth_service.dart:500` password `.trim()` + dead `verifyEmailOtp`; `phone_auth_screen.dart` resend/re-entry/timer guards; `api_service.dart` unawaited 401 clear & hardcoded `192.168.1.19`; `profile_screen.dart` fake `TEAMS` count / fake IG handle / Web camera / broken modal spinner / debug Settings button; `deleteAccount` UI spinner/re-auth/dangling refs; `chat_screen.dart` missing `mounted`/unsafe `base64Decode`/misleading Clear Chat; `chat_list_screen.dart` deleted-user `"Loading..."` loop; `voice_message_player.dart` wrong `RenderBox`; `UserModel.fromMap` `dob`/`age` defaults; `storage_service.dart` unresized base64 fallback; `updateTeam` dropping fields on rename; `PlacesAutocompleteField` race condition + `PlacesService` coord validation/caches; `PlayoffCalculatorEngine` Monte Carlo 100% label; `TournamentFlowchartView` export OOM; `TournamentPointsTable` state mutation in `build()`; `FloatingBubbleService` `WRAP_CONTENT`/clipping/`PopupMenu`/software-render/IEEE-754 truncation; `google_maps_flutter` + 7 unused deps; Web PWA maskable icons/SEO/SRI/`vercel.json` headers.

### 19.4 LOW Issues (14 Confirmed)
1. **BUG-L01:** Firebase fallback project ID mismatch (`backend/config/firebase.js:7`).
2. **BUG-L02:** Stale `backend/firestore.rules` copy & `SECURITY.md` Agora references.
3. **BUG-L03:** Orphaned subcollections on match/team/tournament/account delete.
4. **BUG-L04:** Unused/duplicate backend files (`ai-service.js`, `ai-tools.js`, `news-service.js`, `checkFirebase.js`) & hardcoded non-secret `MSG91_WIDGET_ID` default.
5. **BUG-L05:** Unused/duplicate frontend files (14 files listed in Section 4) + dead `home_screen.dart` sheets (~1,000 lines).
6. **BUG-L06:** ~766 KB unused `assets/` files + duplicate `res/raw/scorepartner_notify.wav`.
7. **BUG-L07:** Undisposed `TextEditingController`s across dialogs & uncancelled singleton subscriptions.
8. **BUG-L08:** Overflow / dark-mode contrast defects (`join_requests_screen.dart:316`, `cardBg` on orange buttons, `team_poster_screen.dart:494`, `invite_link_share_sheet.dart:252`, `my_matches_screen.dart:219`, `umpire_profile_screen.dart:545`).
9. **BUG-L09:** Dead spans/stubs (`login_screen.dart:516,525`, `chat_screen.dart:1083`, `home_screen.dart:1083`, empty `androidApkUrl`/`iosAppStoreUrl`).
10. **BUG-L10:** Blank native Android splash screen (`launch_background.xml`) & legacy themes.
11. **BUG-L11:** `MainActivity.kt` `pendingResult` overwrite, deprecated `startActivityForResult`, `String.format` without `Locale.US`, unguarded `unregisterNetworkCallback`.
12. **BUG-L12:** `privacy-policy.html` omits geocoding providers (ArcGIS/OSM/Open-Meteo) & AD_ID (if analytics retained).
13. **BUG-L13:** Root `.gitignore:44-46` & `android/.gitignore` ignore `gradlew`/`gradle-wrapper.jar` (breaks reproducible CI); stray root scripts (`script.js`, `crop_icon.py`, `extract_foreground.py`).
14. **BUG-L14:** WebAssembly interop lint warnings (`flutter_tts-4.2.5`, `socket_io_common-3.1.1`).

### 19.5 Suspected / Needs-Validation Items (7)
1. **SUSP-01:** `google-services.json` contains only 1 Android SHA-1 (`SUSPECTED` debug key only; verify Play App Signing + Upload SHA-1/SHA-256 in Firebase Console).
2. **SUSP-02:** `backend/server.js:15` `trust proxy: 1` (depends on Render proxy hop count — verify rate limiting sees real client IPs).
3. **SUSP-03:** `firebase_data_service.dart:3511` `markMessagesAsRead` composite index (`SUSPECTED` runtime `failed-precondition` if not created in Firebase Console).
4. **SUSP-04:** `places_service.dart:377` Web Nominatim requests omit `User-Agent` (verify CORS/403/429 in live browser on `scorepartner.in`).
5. **SUSP-05:** `team_poster_screen.dart:152` & `performer_poster_widget.dart:307` `XFile.fromData().saveTo()` download behavior on iOS Safari / mobile Web.
6. **SUSP-06:** `firebase_data_service.dart:3358` `uploadVoiceMessage` Storage CORS on Web (and `storage.rules` absent from repo).
7. **SUSP-07:** `umpires_tab.dart:525` allows any signed-in user (not only match players) to rate umpires — confirm whether intended.

---

## 20. All Test & Build Results

| Command / Suite | Result | Details |
|---|---|---|
| `node --test test/playstore_security.test.js test/ai_providers.test.js test/match_stats_service.test.js test/test_match_stats.test.js test/umpire_review.test.js` | **PASS** | `23/23` passed (`4.79s`, `0` warnings) |
| `node test/auth_profile_helpers.test.js` | **PASS** | Passed cleanly post-fix |
| `node test/mobile_spp_search.test.js` | **PARTIAL FAIL (sandbox network)** | `6` passed, `3` failed (`7 PERMISSION_DENIED` calling live Firestore from offline sandbox) |
| `npm audit --json` (backend) | **1 MODERATE** | `semver` (`GHSA-rfgr-cjwv-66j6`, transitive, `fixAvailable: true`), `0` high, `0` critical |
| `flutter analyze --no-pub` | **0 ERRORS** | `0` errors, `189` warnings, `917` info (`1,106` total) |
| Post-fix `dart analyze` (10 modified files) | **0 ERRORS** | `POST_FIX_ERRORS=0` |
| `flutter test --no-pub` (full initial run) | **HUNG / CANCELLED** | `176` passed across 22 files; stalled inside `tournament_banner_generator_test.dart` (`renderBannerToBytes`) |
| `flutter test --no-pub` (5 remaining widget files) | **PASS** | `+21: All tests passed!` |
| `flutter test --no-pub` (`test_match_engine`, `widget_test`, `performer_poster`) | **PASS** | `+20: All tests passed!` |
| `flutter test --no-pub` (post-fix 6 files) | **PASS** | `+32: All tests passed!` |
| `flutter build web --release --no-pub` | **PASS (pre-Round-2 edits)** | `50.26 MB` (`128.8s`); 2 WASM interop warnings (`flutter_tts`, `socket_io_common`). Ran prior to Round-2 frontend/web edits; post-fix `dart analyze` (0 errors) and 32 targeted Flutter tests passed after. |
| `flutter build appbundle --release --no-pub` (JDK 21) | **FAIL (exit code 1)** | `478.9s` (`Gradle 7m 55s`). Repeated `C:` vs `D:` Kotlin incremental cache errors forced daemon fallback; Dart & icon tree-shaking passed (`MaterialIcons-Regular.otf` `97.1%` reduction). Failed at `:url_launcher_android:compileReleaseJavaWithJavac` — missing `build\url_launcher_android\intermediates\annotation_processor_list\release\javaPreCompileRelease\annotationProcessors.json`. No `.aab` produced. |
| `flutter build apk --release`, `flutter clean`, `flutter pub get` | **NOT TESTED** | Avoided wiping offline cache / running concurrent Gradle builds |
| On-device / Emulator Android tests | **NOT TESTED** | `adb devices` reported 0 attached devices/emulators |
| Live `https://scorepartner.in` / Render runtime tests | **NOT TESTED** | Sandbox blocks outbound probes; verified Render logs supplied by user (`MSG91` live OTP succeeded) |

---

## 21. All Fixes Performed (Across This Audit + Pre-Audit Play Store Turn)
- **Backend (`D:\ScorePartner\backend\`):** `server.js`, `services/msg91-service.js`, `routes/auth.js`, `routes/users.js`, `routes/matches.js`, `routes/teams.js`, `routes/tournaments.js`, `routes/leaderboard.js`, `routes/notifications.js`, `test/playstore_security.test.js`.
- **Frontend (`D:\ScorePartner\frontend\lib\`):** `main.dart`, `core/utils/deep_link_parser.dart`, `core/utils/ai_action_handler.dart`, `data/services/api_service.dart`, `data/services/ai_service.dart`, `data/services/notification_service.dart`, `data/services/firebase_data_service.dart`, `presentation/providers/auth_provider.dart`, `presentation/providers/ai_provider.dart`, `presentation/providers/scoring_provider.dart`, `presentation/screens/auth/user_onboarding_screen.dart`, `presentation/screens/home/home_screen.dart`, `presentation/screens/home/news_detail_screen.dart`, `presentation/screens/matches/match_detail_screen.dart`, `presentation/screens/profile/profile_screen.dart`.
- **Web & Android Config (`D:\ScorePartner\frontend\`):** `android/app/src/main/AndroidManifest.xml` (`mailto` query), `vercel.json`, `web/index.html`, `web/manifest.json`, `web/firebase-messaging-sw.js`, `web/.well-known/assetlinks.json`, `web/privacy-policy.html`, `web/delete-account.html`.

---

## 22. Remaining High-Priority Engineering Fixes (Require Approval / Larger Changes)
1. Rewrite & test `firestore.rules` (close public `/users` read, lock `isVerified`/`phoneNumber`/`email`/`spPId`/creation stats/`processed_matches`/ownership fields/chat `senderId`/notifications/reviews/`reels` bug/stale `broadcasts`), delete stale `backend/firestore.rules`, and check in `storage.rules` + `firestore.indexes.json`.
2. Fix critical scoring bugs (`run_out`/`hit_wicket` normalization, `FielderSelectionDialog` ID return, `updateMatch` error handling, transactional `scoreBall` & idempotent completion, `undoLastBall` system events, Super Over state separation, `Retired Hurt`, No-ball balls faced, `'bowl'`/`'field'` toss mismatch, `MatchScoringTab` wicket crash & `Swap Strike` persistence, `DlsCalculatorCard`, `CreateMatchScreen`, `MatchScorecardScreen`).
3. Fix critical tournament/team bugs (rematch collision, co-admin match start `createdBy`/`adminIds`, `updateTournamentStandings` scoping/playoffs/all-out NRR/winner fields, `memberIds` query replacing 100-team cap, `getUserTeams`, `spTId` collision, `_lookupPlayer` leak, stale VC perms, `PlacesService` city/village fallback & race).
4. Fix `FloatingBubbleService.kt` (API 34 guard, FGS `stopSelf()`, duplicate overlay, recursive `collapseCard()`, `oversToTotalBalls`, `MainActivity` cold-start & FGS catch).
5. Move cross-user `fcmTokens` resolution + push dispatch + tournament invite tokens strictly server-side; fix `PUT /api/teams/:id`, `PUT /api/matches/:id`, `POST /api/users/achievements`, `leaderboard.js` `totalRuns`, `aiTools.js` field names, and `match-stats-service.js` full scan.
6. Remove unused deps (`google_maps_flutter`, `record`, `sendotp_flutter_sdk`, `geocoding`, `permission_handler`, `dio`, `go_router`, `cupertino_icons`), unused `firebase-analytics`, unused `RECORD_AUDIO`, missing asset refs, and ~766 KB unused assets; add `forgot password` & `email verification`.
7. Fix `tournament_banner_generator_test.dart` hang and clean up 189 analyzer warnings.

---

## 23. Manual Actions Required (Owner)
1. **Push backend & web fixes** to `main` (Render auto-deploys backend; Vercel auto-deploys `scorepartner.in`). **Do NOT stage/push** the untracked root MP4s (`ScorePartner_App_Reel.mp4` [17.8 MB], `ScorePartner_Commercial_90s.mp4` [37.7 MB]) or `frontend/android/.kotlin/` error logs.
2. **Generate release keystore** (`key.jks` + gitignored `android/key.properties`), configure `signingConfigs.release` + R8/ProGuard in `build.gradle.kts`.
3. **Google Play Console & Firebase SHA fingerprints:** Add both **Upload Key** and **Play App Signing Key** SHA-1/SHA-256 to Firebase Console (re-download `google-services.json`), and paste Play App Signing SHA-256 into `frontend/web/.well-known/assetlinks.json`.
4. **Render Environment & Tier:** Set `NODE_ENV=production`, strong `JWT_SECRET`, `FRONTEND_URL=https://scorepartner.in,https://www.scorepartner.in`, `SOCKET_CORS_ORIGINS=https://scorepartner.in,https://www.scorepartner.in`, confirm `MSG91_*` keys (already verified live!). Upgrade from **Free** tier before public launch to prevent 30–60s cold-start timeouts.
5. **Firebase Console:** Deploy reviewed `firestore.rules` + `storage.rules` + required composite indexes; check API key HTTP referrer / package restrictions in Google Cloud Console; set up Web Push `VAPID` key.
6. **Verify `scorepartner.in` live in browser:** Confirm HTTPS, `www` redirect, `/privacy-policy`, `/delete-account`, `/.well-known/assetlinks.json` (`Content-Type: application/json`), direct `/match/<id>` link refresh, WhatsApp link preview, and `scorepartner.official@gmail.com` inbox receipt.
7. **Play Console Declarations:** Complete Data Safety form (matching final permissions after removing `RECORD_AUDIO` and `firebase-analytics`), upload `FOREGROUND_SERVICE_SPECIAL_USE` / `SYSTEM_ALERT_WINDOW` demo video, and verify `com.scorepatner` package ID choice before first upload.
8. **Run on real Android devices (API 29–36):** Test Google Sign-In, MSG91 OTP, full scoring match (incl. Run Out, Super Over, Undo, Test Follow-On, Floating Bubble), App Links, foreground/background/terminated FCM pushes, and Account Deletion.
9. **Local JDK:** Set `JAVA_HOME` / `org.gradle.java.home` to Android Studio's JDK 21 (`C:\Program Files\Android\Android Studio\jbr`) instead of JDK 25, and keep `PUB_CACHE` on the same drive (or `kotlin.incremental=false`) to eliminate Kotlin daemon cache errors.

---

## 24. Final Release Readiness Decision

### **RED – Not safe to release**

**Why:**
1. **Live security & privacy exposure in Firestore:** Active `firestore.rules` permits unauthenticated reads of `/users` (exposing password hashes, emails, phone numbers), client creation of stats/stars/titles and `processed_matches`, public reads of secret `inviteToken`s, and unguarded scorer/admin overwrites on `matches`.
2. **Release build blockers:** Release signing still uses the debug keystore, R8/ProGuard is disabled, `assetlinks.json` contains a placeholder fingerprint, `usesCleartextTraffic="true"` is enabled globally, and unused `RECORD_AUDIO` / `firebase-analytics` (`AD_ID`) create Play Store policy/Data Safety mismatches.
3. **Critical functional & data-integrity defects:** Scoring corruption on Run Outs/Hit Wickets/Fielder IDs/ignored `updateMatch()` failures/concurrent overwrites/Undo/Super Overs, tournament rematch collisions prematurely crowning Champions, co-admins blocked from starting tournament matches, cross-user client `fcmTokens` reads blocked by Firestore rules, and `FloatingBubbleService` Android 10–13 crash.
4. **Essential checks remain unverified / failing:** `flutter build appbundle --release --no-pub` failed with exit code 1 (no `.aab` produced), no physical/emulator Android tests executed (0 `adb` devices), and `tournament_banner_generator_test.dart` hung.

*Once the CRITICAL security/scoring/tournament/Android blockers above are fixed, `firestore.rules` + `storage.rules` are reviewed and deployed, and on-device release-signed `.aab` checks pass, re-evaluate for **YELLOW/GREEN**.*
