# Migration M4 — webhook + nhắc lịch (báo cáo)

M3 đã duyệt (main @ c5800ea). M4: retry aiChat, bật systemd timer nhắc lịch, verify webhook RevenueCat trên OCI, tài liệu hạ tầng Caddy.

## 1. Retry aiChat (đầu M4, trên Pixel 9 thật qua instrumented test)
- `ociAcceptsRealClientAppCheckToken` PASS lần này với **HTTP 200** (App Check token thật → server OCI chấp nhận, log `{"app":"VALID","auth":"VALID"}`, handler trả lời AI thật). `ociRestWithRealIdToken_getConfig200_and_missingAppCheck401` cũng PASS (getAiConfig 200, thiếu App Check 401).
- Kết luận: 503 `EMPTY_AI_RESPONSE` ở M3 là **lỗi thoáng qua của model** (trả nội dung rỗng một lần), không phải lỗi gate/key. Key OpenRouter kiểm tra trực tiếp từ trong container: HTTP 200. Không cần M5 smoke đặc biệt cho mục này.

## 2. systemd timer nhắc lịch — đã BẬT
- `sudo systemctl enable --now kidfocus-reminders.timer` → `is-enabled` = **enabled**; `systemctl list-timers` hiện `kidfocus-reminders.timer` chạy mỗi **15 phút** (`OnCalendar=*:0/15`, khớp "every 15 minutes" của Cloud Scheduler cũ; server chạy UTC nhưng múi giờ Asia/Ho_Chi_Minh offset +7 nguyên giờ nên lịch khớp cả hai).
- Chạy thử tay `systemctl start kidfocus-reminders.service` → journal báo Finished; log container: `sendRoutineReminders: 0 push sent, 0 subscriptions scanned`.
- Quiet hours 20:00–07:00 + `remindersEnabled` + dedup qua `remindersSent` nằm trong code gốc không đổi (đã unit test ở `functions/test/push.test.js`). Kiểm tra Firestore production: **pushSubscriptions = 0** → timer này không gửi nhắc thật tới thiết bị nào (kể cả máy chủ dự án).

## 3. Webhook trên OCI — verify
| Test | Kết quả |
|---|---|
| POST /api/revenueCatWebhook không header Authorization | **401** (fail-closed giữ nguyên) |
| Sai auth | **401** |
| Đúng auth (REVENUECAT_WEBHOOK_AUTH từ secrets.env, chỉ đọc độ dài = 64 ký tự, không in giá trị) | **200 ok** |

**URL webhook công khai chính xác để chủ dự án đổi trong RevenueCat dashboard:**
`https://api.kidfocus.134-185-83-168.sslip.io/api/revenueCatWebhook`
(Header `Authorization` = giá trị `REVENUECAT_WEBHOOK_AUTH` hiện tại trong `functions/.env` / `secrets.env` trên OCI. Không tự đổi dashboard — việc của chủ dự án.)

## 4. Tài liệu hạ tầng Caddy (bổ sung theo ghi nhận của Muse về M3)
- Site mới: `/home/ubuntu/proxy/sites/kidfocus-api.caddy` — domain **`api.kidfocus.134-185-83-168.sslip.io`**, `reverse_proxy kidfocus-api:8080`.
- TLS: tự động qua Caddy + Let's Encrypt (on-demand cho sslip.io) — `curl https://api.kidfocus.134-185-83-168.sslip.io/health` → 200. HTTP tự redirect 308 lên HTTPS.
- Để container `kidfocus-api` join được mạng của proxy: `docker network connect proxy kidfocus-api`; reload bằng `docker exec proxy caddy reload`.
- Mục đích: để điện thoại (Android) gọi được API qua domain công khai — là hạ tầng cần thiết cho migration, không phải thay đổi hành vi sản phẩm.

## Các mục cấm đã tuân thủ
Không đổi URL RevenueCat dashboard, không cutover, không xóa functions cũ, không in secret ra log/thread (chỉ in độ dài), không gửi push thật.

M4 xong — DỪNG, chờ Muse duyệt sang M5.
