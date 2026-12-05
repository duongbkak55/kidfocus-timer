# KidFocus — System architecture (R5 handover)

## Stack
- **Android app** — Kotlin + Jetpack Compose, Room (local DB, schema v8), DataStore (settings), Hilt. Package `com.kidfocusstudio.timer`, minSdk 26, targetSdk 36. Release signed via `keystore.properties` / CI secrets (see [RELEASE.md](../RELEASE.md)).
- **Web app** — Preact 11 + TypeScript + Vite 8, single-page app at `/app/` (`web/app/src/main.tsx`), Firebase JS SDK 13 (Auth + Firestore), PWA (manifest + `web/app/public/sw.js`, offline app shell), web push via the same service worker. Static marketing/legal pages: `web/beta`, `web/cai-app`, `site/`, and the learning hub `/tu-duy/` (`web/tu-duy/index.html` + `shared/learning/www/tuduy/*.js`, shell-level integration since R3).
- **Cloud Functions** — Node 22 (`functions/`), region `asia-southeast1`: AI chat/quota (`index.js`), schedule advise (`schedule*.js`), RevenueCat webhook, account deletion, and R4 web-push (`push.js`: `registerPushSubscription`, `unregisterPushSubscription`, `sendRoutineReminders` scheduled every 15 min).
- **Firebase Hosting** — web targets per `.firebaserc` (demo `kidfocus`, legal `kidfocus-studio`).

## Data map (single source per entity)
| Entity | Android local | Firestore (sync) | Web local (guest) |
|---|---|---|---|
| Profile | Room `child_profiles` | `users/{uid}/profiles/{id}` | localStorage `kidfocus-web-guest-data-v1` |
| Activity (task/routine) | `scheduled_tasks`, `routines`, `routine_completions` | `tasks/`, `routines/`, `completions/{routineId}_{date}` | same guest record |
| FocusSession | `sessions` | `sessions/{id}` (reader queries last 400 days) | same |
| DailyLog | `day_log_entries` | `dayLogs/{id}` (snake_case, extra-sync) | same |
| Settings | DataStore | `users/{uid}/sync/settings` (LWW) | guest `settings` field |
| Learning progress | Room `learning_attempts` | `users/{uid}/learning/{profileId}_tuduy` | per-profile localStorage key |
| Push subscriptions | — | `users/{uid}/pushSubscriptions/{sha256(endpoint)}` | — |

Sync model: **sync v2** — reference implementation `shared/sync/sync-v2.js` (web) ported to `SyncV2Model.kt` (Android); per-doc LWW on `updatedAtMillis` (tie → larger `deviceId`), tombstones `deleted:true`, writes in Firestore transactions via `pickWinner`, one-time v1→v2 migration under a 120 s lease in `users/{uid}/sync/meta`. Domain rules contract: `shared/contract/rules.js` + golden fixtures `shared/contract/fixtures/*.json` (run by both platforms, see [SCHEMA_VERSIONING.md](SCHEMA_VERSIONING.md)).

## Schema versioning & migrations
See [SCHEMA_VERSIONING.md](SCHEMA_VERSIONING.md). Summary: Firestore docs carry `schemaVersion: 2` (`sync/meta` is the account-level marker); Room is at version 8 — new migrations are `MIGRATION_x_y` in `SessionDatabase` + registered in `DataModule.addMigrations`, never edit shipped migrations; guest localStorage payload is `version: 1` under a versioned key. Bump rules and registration points are documented there.

## Deploy
- **Hosting**: `firebase deploy --only hosting` (targets per `.firebaserc`).
- **Functions**: `firebase deploy --only functions`. **Secrets = runtime env, không dùng Secret Manager** (project này bị billing-gate ở Secret Manager): tất cả giá trị (`OPENROUTER_API_KEY`, `REVENUECAT_WEBHOOK_AUTH`, `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY`) đọc từ `process.env`, nạp từ `functions/.env` (gitignore qua pattern `functions/.env*`, không bao giờ commit giá trị thật). Giá trị thật do chủ dự án cung cấp từ GitHub Actions secrets / vault khi deploy. `defineBoolean("ENFORCE_APP_CHECK")` vẫn là param thường (`.env.kid-focus-app`).
