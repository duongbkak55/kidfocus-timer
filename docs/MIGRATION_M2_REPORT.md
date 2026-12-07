# Migration M2 — port 9 functions sang REST trên OCI (báo cáo)

M1 đã duyệt (main @ ff2da14). M2 port toàn bộ 9 functions từ `functions/` (main @ 24c50c1) lên `kidfocus-api` trên OCI, giữ nguyên hành vi bằng cách **mount đúng wrapper firebase-functions gốc làm Express handler** (zero-drift) thay vì viết lại logic.

## 1. Cách port (zero-drift)
- `oci-server/server.js` require trực tiếp `functions/index.js` (và `push.js` qua nó) — code production chạy nguyên văn, chỉ bọc thêm adapter: REST body (= `data` của callable) được wrap thành `{data: body}` rồi truyền vào wrapper `onCall` gốc. Wrapper tự verify **Firebase ID token** (Admin SDK) và **App Check** (khi `ENFORCE_APP_CHECK=true`) — nghĩa là cơ chế auth mới trên OCI giống hệt production, không còn middleware tự viết ở M1.
- `revenueCatWebhook` (`onRequest`) mount trực tiếp, giữ fail-closed: thiếu/sai `Authorization` → 401 mọi request.
- `sendRoutineReminders` (`onSchedule`) expose ở `POST /internal/sendRoutineReminders` (chỉ loopback vì compose bind `127.0.0.1:8080`).
- Cần thêm `GCLOUD_PROJECT=kid-focus-app` vào env server vì `functions/index.js` gọi `initializeApp()` không tham số (runtime Cloud Functions tự set biến này).
- Sửa 2 lỗi phát hiện khi test: firebase-admin v14 cần `getAuth()/getAppCheck()` từ subpath (đã vá ở M1); và thêm `unhandledRejection/uncaughtException` handler để khi thiếu service account key server vẫn lên và `/health` báo `adminReady:false` thay vì crash (Firestore client ném uncaughtException nội bộ).

## 2. 9 endpoint đã port (đều đang chạy trên OCI)
| Endpoint | Kết quả smoke trên OCI |
|---|---|
| POST /api/getAiConfig | 200 với ID token thật (đọc Remote Config production qua SA) |
| POST /api/aiChat | 401 khi thiếu App Check token (enforce đúng như cũ) |
| POST /api/aiSchedule | mount OK (App Check gate như aiChat) |
| POST /api/claimEarlyAccess | mount OK (App Check gate) |
| POST /api/deleteAccount | mount OK; recursiveDelete giữ nguyên phạm vi cũ (users/{uid}, internalAiQuota/uid_*, entitlements/{uid} + xóa Auth user) |
| POST /api/registerPushSubscription | mount OK |
| POST /api/unregisterPushSubscription | mount OK |
| POST /api/revenueCatWebhook | 401 khi không auth — fail-closed giữ nguyên |
| POST /internal/sendRoutineReminders | 200 loopback; log `0 push sent, 0 subscriptions scanned` (đọc production Firestore, không ghi) |

Health: `GET /health` → `adminReady:true` (có key) và `adminReady:false` (container one-off không key) — đã kiểm chứng trung thực cả 2 chiều.

## 3. Parity test (cổng M2)
- `oci-server/test/parity.js` + `old-call.js` + `old-sweep.js`. Bên CŨ chạy đúng code `functions/` (Firestore + Auth qua Firebase emulator; riêng phần gọi callable chạy in-process qua đúng wrapper onCall vì emulator không mint được App Check token — gate App Check đã verify 401 ở M1). Bên MỚI là REST server chạy local với cùng emulator.
- **Kết quả: 18/18 PASS** — getAiConfig (guest/authed), aiChat (bad guestId / thiếu requestId / premium required), aiSchedule (invalid input / disabled), claimEarlyAccess (closed), register/unregisterPushSubscription (ok + bad endpoint), revenueCatWebhook (no auth / wrong auth / anonymous ignored / real event / expired → 401/401/202/200/200), sendRoutineReminders sweep (200/200), deleteAccount ({deleted:true}).
- Happy-path AI (gọi OpenRouter thật) cố ý không chạy ở parity để không tốn credit; phần quota reserve/complete/refund đã có unit test sẵn trong `functions/test` (chạy lại: fail 0).
- Lưu ý config: ở parity cả hai bên đều fallback DEFAULT_CONFIG (máy Mac không có ADC); trên OCI server đọc Remote Config production như cũ.

## 4. systemd timer (thay Cloud Scheduler) — đã cấu hình, CHƯA bật
- `oci-server/systemd/kidfocus-reminders.{service,timer}` đã copy vào `/etc/systemd/system/` + `daemon-reload`. `systemctl is-enabled kidfocus-reminders.timer` → **disabled** (bật ở M4: `sudo systemctl enable --now kidfocus-reminders.timer`).
- `OnCalendar=*:0/15` tương đương "every 15 minutes" của Cloud Scheduler (Asia/Ho_Chi_Minh; server chạy UTC nhưng offset +7 nguyên giờ nên khớp). Service gọi `POST http://127.0.0.1:8080/internal/sendRoutineReminders` — cùng điều kiện gửi như function cũ (quiet hours 20:00–07:00, remindersEnabled, dedup qua remindersSent, xóa subscription 404/410 — toàn bộ nằm trong code gốc không đổi).

## 5. Secrets
- `functions/.env` trên Mac được copy nguyên vẹn thành `/home/ubuntu/kidfocus-api/secrets.env` (chmod 600, ngoài git, không in giá trị ra log): `OPENROUTER_API_KEY`, `REVENUECAT_WEBHOOK_AUTH`, `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY`. Compose nạp qua `env_file: [.env, secrets.env]`. Không đụng `functions/.env` trên Mac, không commit file env, không deploy Firebase.

## 6. Lệch so với bản cũ (có lý do)
1. **App Check trên OCI enforce bằng `ENFORCE_APP_CHECK=true`** (giống production Spark) — path dương (token App Check thật) sẽ kiểm ở M3/M5 bằng client thật, không chặn M2.
2. **`/internal/sendRoutineReminders` không có IP guard trong container** vì qua docker-proxy peer hiện là bridge gateway; bảo vệ bằng host bind `127.0.0.1` (chỉ host gọi được).
3. Không có lệch hành vi nào khác — toàn bộ handler là code gốc.

## Files
- Mới: `oci-server/` (server.js, package.json, Dockerfile, docker-compose.yml, .dockerignore, README.md, systemd/, test/parity.js, old-call.js, old-sweep.js); `firebase.json` thêm block `emulators` (chỉ ảnh hưởng chạy local).
- Server: `/home/ubuntu/kidfocus-api/` (build root: oci-server/, functions/, docker-compose.yml, .env, secrets.env, service-account.json). Container `kidfocus-api` đang chạy image mới.

M2 xong — DỪNG, chờ Muse duyệt sang M3.
