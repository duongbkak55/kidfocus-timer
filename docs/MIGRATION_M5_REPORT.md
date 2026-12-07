# Migration M5 — cutover production sang OCI (báo cáo)

Chủ dự án đã duyệt cutover 13:55. Webhook đã thông đầu-cuối (M4). M5 lật mặc định backend sang OCI, chạy full suite, build release, smoke test production trên OCI.

## 1. Cờ đã lật ở đâu
- `app/build.gradle.kts` (defaultConfig): `OCI_API_BASE_URL` nay mặc định `https://api.kidfocus.134-185-83-168.sslip.io` khi không set env; `OCI_BACKEND_DEFAULT` mặc định **true** (trừ khi build với `OCI_BACKEND_DEFAULT=false`). Đã xác nhận trong BuildConfig của bản release vừa build: `OCI_BACKEND_DEFAULT = true`.
- Rollback tức thì không cần build lại: cờ runtime `use_oci_rest` trong `BackendConfig` (SharedPreferences) về false → app quay lại Firebase callable ngay. Rollback theo bản build: build với `OCI_BACKEND_DEFAULT=false`.
- Web: không có callable (M0) → không sửa gì, web production không đổi.

## 2. Full test suite (trước khi build)
- Android unit: BUILD SUCCESSFUL (441 test, 0 fail). Web `npm test`: 62 pass / 0 fail. Functions `node --test`: 181 pass / 0 fail. Shared contract golden: 11 pass / 0 fail.

## 3. Bản build sẵn sàng submit (KHÔNG tự submit — chờ duyệt riêng của chủ dự án)
- APK: `app/build/outputs/apk/release/app-release.apk` (14:01, 11.5MB), signed release keystore local — CN=KidFocus Upload, SHA-256 `19c05c20…3920e`.
- AAB: `app/build/outputs/bundle/release/app-release.aab` (13:59, 26MB), cùng keystore.

## 4. Smoke test production trên OCI (qua domain công khai + Pixel 9 với app test)
| Smoke | Kết quả |
|---|---|
| getAiConfig không token | **401** ✓ |
| getAiConfig với ID token thật (Pixel 9) | **200** ✓ |
| aiChat 1 lượt bằng tài khoản test + App Check thật | **200**, có trả lời thật từ model (server log `app:VALID, auth:VALID`) — xác nhận OpenRouter key chạy trên OCI ✓ |
| aiChat thiếu App Check | **401** ✓ |
| claimEarlyAccess (tài khoản test) | qua gate (200/412) ✓ |
| aiSchedule (tài khoản test) | gate + quota OK nhưng **503 AI_PARSE_FAILED** — xem mục 5 |
| deleteAccount | chỉ chạy trên tài khoản throwaway tạo trong test → **200 {deleted:true}**, không đụng tài khoản thật ✓ |
| registerPushSubscription | **200 {ok:true, id}** ✓ |
| sweep nhắc lịch (timer + manual) | quét được subscription, nhưng **0 push sent** — xem mục 5 |
| webhook | không auth → **401**; đúng auth + event ẩn danh → **202 ignored** (đúng hành vi cũ) ✓ |

## 5. Hai phát hiện (đều pre-existing, giống hệt trên Firebase cũ — không phải lỗi migration)
1. **aiSchedule 503 `AI_PARSE_FAILED`:** model trong Remote Config (`ai_schedule_model` = `google/gemini-2.5-flash`) đã bị OpenRouter gỡ (kiểm tra trực tiếp: `/api/v1/models` không còn model này, và gọi completions với model đó trả 404). Backend cũ đọc cùng Remote Config nên production hiện cũng lỗi như vậy. Fix = chủ dự án đổi param `ai_schedule_model` (vd sang `google/gemini-2.5-flash-lite` — còn tồn tại) trong Firebase Console. Không đổi code trong M5.
2. **Push reminders không gửi được:** `functions/push.js` gọi `settingsSnap.exists()` — với firebase-admin v14 đây là property không phải method → ném "settingsSnap.exists is not a function", bị catch nên mỗi user bị skip (log: "reminder scan failed …"). Cùng code + cùng package ở Firebase Functions cũ → production hiện cũng không gửi được. Parity giữ nguyên (OCI chạy đúng code gốc). Cần quyết định sửa riêng (sau M5, không phải blocker cutover vì hành vi = production).

## 6. Trạng thái hệ thống sau cutover
- API công khai: `https://api.kidfocus.134-185-83-168.sslip.io` (Caddy → kidfocus-api:8080, TLS Let's Encrypt).
- Timer nhắc lịch đã bật (M4), health `adminReady:true`.
- Webhook RevenueCat đã trỏ về OCI (chủ dự án đổi dashboard 13:41, test event 200 lúc 13:45).
- Functions cũ vẫn còn nguyên (M6 dọn sau ≥2 tuần ổn định).

M5 xong — DỪNG, chờ chủ dự án duyệt submit store riêng.
