# Migration M0 — Audit (compute Cloud Functions → OCI server)

Scope M0: audit only. Firebase Auth + Firestore stay on Spark (project `kid-focus-app`); only compute moves to the OCI box running the English City backend. No deploy, no production changes, `functions/.env` untouched, no secret values printed anywhere.

## 1. Function inventory (9 functions, region `asia-southeast1`, runtime nodejs22)

| # | Function | Trigger | Input chính | Output chính | Firestore đụng tới | Env/secret |
|---|---|---|---|---|---|---|
| 1 | `getAiConfig` | callable | (auth optional) | public AI config (model, limits) | none (Remote Config) | `ENFORCE_APP_CHECK` param (default true) |
| 2 | `aiChat` | callable + AppCheck khi ENFORCE_APP_CHECK=true | `{messages:[...]}` | reply + usage/quota | `internalAiQuota/{uid_*}/days/*`, `internalAiQuota/_global/days/*`, `entitlements/{uid}` | `OPENROUTER_API_KEY` |
| 3 | `aiSchedule` | callable + AppCheck | prompt/ảnh thời khóa biểu | `ScheduleAdvicePayload` (advice + refs) | `entitlements/{uid}`, `users/{uid}` (earlyAccessUntil) | `OPENROUTER_API_KEY` |
| 4 | `claimEarlyAccess` | callable + AppCheck | (auth uid) | `{ok}` + set early access | `users/{uid}` merge `earlyAccessUntil` | — |
| 5 | `revenueCatWebhook` | HTTP (onRequest) | body event RC + header `authorization` | 200/202/401 | `entitlements/{uid}` | `REVENUECAT_WEBHOOK_AUTH` — **fail-closed**: rỗng → 401 mọi request (index.js:178-181) |
| 6 | `deleteAccount` | callable | (auth uid) | `{ok}` | recursive delete `users/{uid}` + `internalAiQuota/{uid_*}` | — |
| 7 | `registerPushSubscription` | callable | `{endpoint, keys{p256dh, auth}}` | `{ok, id}` (id = sha256(endpoint)[:32]) | `users/{uid}/pushSubscriptions/{id}` | `VAPID_PUBLIC_KEY` |
| 8 | `unregisterPushSubscription` | callable | `{endpoint}` | `{ok}` | delete `users/{uid}/pushSubscriptions/{id}` | — |
| 9 | `sendRoutineReminders` | scheduled 15 phút (TZ Asia/Ho_Chi_Minh) — hiện **gated sau `ENABLE_SCHEDULED_REMINDERS=true`** vì Cloud Scheduler cần billing | — (đọc Firestore) | push web-push + marker | đọc `users/{uid}/sync/settings`, `users/{uid}/routines`; ghi `remindersSent/`, `pushLog/` | `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY` |

Env/secret chung: `OPENROUTER_API_KEY`, `REVENUECAT_WEBHOOK_AUTH`, `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY` (đều đọc từ `process.env` qua `functions/.env`, gitignored), param `ENFORCE_APP_CHECK` (`.env.kid-focus-app`).

## 2. Client inventory — các điểm gọi callable

**Android (5 điểm, tất cả qua `Functions.getHttpsCallable`):**
- [GeminiApi.kt:68](app/src/main/java/com/kidfocus/timer/data/remote/GeminiApi.kt) `getAiConfig`, [:82](app/src/main/java/com/kidfocus/timer/data/remote/GeminiApi.kt) `aiChat`
- [ScheduleAiApi.kt:49](app/src/main/java/com/kidfocus/timer/data/remote/ScheduleAiApi.kt) `aiSchedule`, [:63](app/src/main/java/com/kidfocus/timer/data/remote/ScheduleAiApi.kt) `claimEarlyAccess`
- [FirebaseAccountRepository.kt:157](app/src/main/java/com/kidfocus/timer/data/cloud/FirebaseAccountRepository.kt) `deleteAccount`

**Web:** không có lời gọi callable nào (grep `getHttpsCallable` trong `web/app/src` = 0) — web chỉ dùng Firestore/Auth trực tiếp; tính năng AI hiện chỉ có trên Android.

**App Check thực tế:**
- Client Android cài provider theo build variant ([FirebaseAccountRepository.kt:67-68](app/src/main/java/com/kidfocus/timer/data/cloud/FirebaseAccountRepository.kt)): `app/src/debug/.../BuildAppCheckProvider.kt` (debug token) và `app/src/release/...` (Play Integrity); token được lấy tại [:104](app/src/main/java/com/kidfocus/timer/data/cloud/FirebaseAccountRepository.kt). Web không đính App Check token.
- Server: `enforceAppCheck` (param `ENFORCE_APP_CHECK`, default **true**) đang bật trên `aiChat`, `aiSchedule`, `claimEarlyAccess` (index.js:104,164,171) — nghĩa là hiện tại các callable này **bắt buộc có App Check token hợp lệ**; web không có token nên web không gọi được (không sao vì web không gọi). Khi port sang REST tự host: cần quyết định cơ chế auth mới (xem §4) — App Check của Firebase không áp dụng được trên server mới trừ khi giữ Firebase Functions làm proxy.

## 3. Đường vào máy OCI (134.185.83.168)

- **Có sẵn SSH access từ máy Mac này**: alias `oci` trong `~/.ssh/config` (HostName 134.185.83.168, User `ubuntu`, IdentityFile `~/.ssh/oci-free-arm.key`, IdentitiesOnly). Test thành công bằng BatchMode (không cần password). Không in nội dung key.
- Read-only resource check (không cài/sửa gì):
  - Host `free-arm-lab`, Oracle Linux 6.17.0-1020-oracle, uptime 59 ngày, load ~0.05
  - CPU 2 core; RAM 11.9 GB (≈5.9 GB available); disk `/` 45 GB, **còn 11 GB trống (78% used)** — cần dọn hoặc thêm volume ở M1
  - `node` chưa cài global; **docker có sẵn** (`/usr/bin/docker`), `/opt` đã có `kidfocus-web`, `kidfocus-umami`, `grafana`, v.v. — backend English City đang chạy ở đây (container hoặc process của user khác)

## 4. Bảng ánh xạ function → REST endpoint dự kiến

Quy ước giữ nguyên envelope của callable để client sửa ít nhất: callable nhận `POST {"data": {...}}` và trả `{"result": ...}` / lỗi `{"error":{"status","message"}}`. REST tương đương: `POST /api/<name>` body chính là `data`, response giữ nguyên `{"result": ...}`. Auth: `Authorization: Bearer <Firebase ID token>` (giữ nguyên Firebase Auth trên Spark, server mới tự verify bằng Firebase Admin SDK — App Check có thể off ở M3 rồi quyết định sau).

| Function | Method & path | Request body (= `data`) | Response (= `result`) | Ghi chú |
|---|---|---|---|---|
| getAiConfig | POST /api/getAiConfig | `{}` | `{...publicConfig}` | không cần quota |
| aiChat | POST /api/aiChat | `{messages:[...]}` | `{reply, usage,...}` | quota + OpenRouter; App Check → thay bằng verify ID token |
| aiSchedule | POST /api/aiSchedule | `{prompt?, image?}` | advice payload | như trên |
| claimEarlyAccess | POST /api/claimEarlyAccess | `{}` | `{ok:true}` | ghi `users/{uid}` |
| revenueCatWebhook | POST /api/revenueCatWebhook | body event (giữ nguyên), header `Authorization` = secret | 200 `ok` / 202 `ignored` / 401 | fail-closed giữ nguyên |
| deleteAccount | POST /api/deleteAccount | `{}` | `{ok:true}` | recursive delete như cũ |
| registerPushSubscription | POST /api/registerPushSubscription | `{endpoint, keys}` | `{ok, id}` | — |
| unregisterPushSubscription | POST /api/unregisterPushSubscription | `{endpoint}` | `{ok}` | — |
| sendRoutineReminders | không phải REST — timer nội bộ server (cron/interval 15 phút) hoặc để sau M4 | — | push + marker | cần billing→ không; trên OCI dùng cron nội bộ, không cần Cloud Scheduler |

Firestore schema giữ nguyên 100% (Auth + Firestore trên Spark), server mới chỉ đọc/ghi cùng đường dẫn qua Admin SDK + service account.

## Kết luận M0
- 9 functions đã được kiểm kê đủ; chỉ 2 function cần secret ngoài (OpenRouter, RevenueCat webhook) + VAPID pair cho push.
- Client cần sửa: đúng 5 lời gọi callable ở Android; web không đụng.
- OCI vào được bằng SSH alias `oci`, đủ RAM/CPU cho backend nhỏ, thiếu node global (dùng docker container ở M1), disk còn 11 GB.
- Blocker đã biết: project Firebase không billing → không deploy được Functions (đã xác nhận ở R5); giải pháp là chuyển compute sang OCI như kế hoạch này.

M0 xong — chờ Muse duyệt trước khi sang M1.
