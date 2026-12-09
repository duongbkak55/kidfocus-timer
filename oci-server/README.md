# kidfocus-api on OCI (migration M1–M2)

Server REST thay Cloud Functions, chạy bằng Docker trên máy OCI (`ssh oci`).
Firebase Auth + Firestore giữ nguyên trên project Spark `kid-focus-app`; chỉ phần compute chuyển sang đây.

## Cấu trúc trên server

```
/home/ubuntu/kidfocus-api/          <- build root
├── oci-server/                     <- từ repo (server.js, Dockerfile, systemd/)
├── functions/                      <- từ repo (đã loại node_modules, .env*) — dùng NGUYÊN bản để parity
├── shared/learning/www/interview-questions.json  <- ngân hàng câu hỏi song ngữ
├── docker-compose.yml              <- copy từ oci-server/docker-compose.yml
├── .dockerignore                   <- copy từ oci-server/.dockerignore
├── .env                            <- cấu hình thường (PORT, FIREBASE_PROJECT_ID, GCLOUD_PROJECT (= project id — functions/index.js gọi initializeApp() không tham số nên cần biến này, giống runtime Cloud Functions), FIREBASE_WEB_API_KEY, GOOGLE_APPLICATION_CREDENTIALS, ENFORCE_APP_CHECK=true), chmod 600, ngoài git
├── secrets.env                     <- OPENROUTER_API_KEY, REVENUECAT_WEBHOOK_AUTH, VAPID_PUBLIC_KEY, VAPID_PRIVATE_KEY (copy từ functions/.env trên Mac), chmod 600, TUYỆT ĐỐI không in giá trị ra log
└── service-account.json            <- GCP service account key, chmod 600, mount read-only vào container
```

Deploy: `cd /home/ubuntu/kidfocus-api && docker compose up -d --build`
Health (chỉ nội bộ server): `curl http://127.0.0.1:8080/health`

## Endpoint

| Endpoint | Ghi chú |
|---|---|
| GET /health | `adminReady` = kết quả probe Firestore thật lúc boot |
| POST /api/interviewTts | MP3 Edge TTS cho luyện phỏng vấn. Câu mẫu gửi `questionId`, câu tự soạn gửi `text` kèm App Check. Cả hai gửi `locale` (vi/en) và `kind` (question/answer) |
| POST /api/getAiConfig | body = data của callable |
| POST /api/aiChat | App Check bắt buộc (ENFORCE_APP_CHECK=true) |
| POST /api/aiSchedule | App Check bắt buộc |
| POST /api/claimEarlyAccess | App Check bắt buộc |
| POST /api/deleteAccount | cần ID token |
| POST /api/registerPushSubscription | cần ID token |
| POST /api/unregisterPushSubscription | cần ID token |
| POST /api/revenueCatWebhook | header Authorization = REVENUECAT_WEBHOOK_AUTH, fail-closed 401 |
| POST /internal/sendRoutineReminders | loopback only — systemd timer gọi mỗi 15 phút |

Giọng phỏng vấn dùng Edge TTS như EnglishCity. Backend cache audio của bộ mẫu trong bộ nhớ.
Nội dung do phụ huynh nhập chỉ được gửi đến dịch vụ đọc khi bấm nút nghe, và backend không lưu nội dung đó.
Bản ghi luyện nói chỉ phát trên thiết bị.

Auth: `Authorization: Bearer <Firebase ID token>` — wrapper của firebase-functions tự verify (giống production), App Check verify bằng Admin SDK khi enforce.

## systemd timer (nhắc lịch, thay Cloud Scheduler)

```
sudo cp oci-server/systemd/kidfocus-reminders.{service,timer} /etc/systemd/system/
sudo systemctl daemon-reload
# CHƯA bật ở M2 — bật ở M4: sudo systemctl enable --now kidfocus-reminders.timer
```

`OnCalendar=*:0/15` tương đương lịch "every 15 minutes" của Cloud Scheduler (Asia/Ho_Chi_Minh — offset +7 nguyên giờ nên khớp cả khi server chạy UTC).
