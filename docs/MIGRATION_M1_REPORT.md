# Migration M1 — skeleton + auth trên OCI (báo cáo)

## 0. Thay đổi chưa commit phát hiện được (không commit mù)
Checkout chính `/Users/duongnguyen/Projects/KidFocusTimer` (branch `feature/smart-schedule-w4`) có đúng **+1/−1** trong `functions/index.js`: dòng `revenueCatWebhook` bỏ `secrets: [revenueCatWebhookAuth]` → `{region: REGION, maxInstances: 1}`. Đây là thay đổi dư của một agent khác trên branch cũ — **nội dung y hệt đã có trên main** (commit `52a4d37`/`24c50c1`), không commit lại.

## 1. Re-check OCI (3 lệnh riêng, không gộp pipe)
- `docker ps`: **10 container đang chạy**, gồm `proxy` (caddy:2-alpine, port 80/443), `pixel-english-society` (English City backend, 5179/tcp, healthy), `echowork`, `echowork-staging`, `quant-invest`, `quant-watcher`, `grafana`, `swing-bowling-web`, `kidfocus-umami-umami-1` (127.0.0.1:3000), `kidfocus-umami-db-1`.
- `ls /home/ubuntu`: echowork*, grafana, hedging, kidfocus-umami, kidfocus-web, license-service, logs, pixel-english-society(-deploy), proxy, quant-invest, …
- `ls /opt`: containerd, swing-bowling, unified-monitoring-agent.
- `id`: user `ubuntu` thuộc nhóm **docker (111)** → chạy docker không cần sudo. `docker info`: Server 29.1.3 OK. `docker compose version`: **v2.40.3** (plugin v2 có sẵn).
- `proxy` = **caddy:2-alpine**, config `/home/ubuntu/proxy/Caddyfile` import `sites/*.caddy`, reload bằng `docker exec proxy caddy reload`. Pattern expose: mỗi service một file `.caddy`, vd `newcomer.134-185-83-168.sslip.io { reverse_proxy pixel-english-society:5179 }`; kidfocus web: `kidfocus.134-185-83-168.sslip.io` serve static + `stats.…` → umami. → kidfocus-api sẽ theo pattern `api.kidfocus.134-185-83-168.sslip.io → kidfocus-api:8080` (thêm ở M2/cutover, chưa đụng proxy ở M1).

## 2. Runtime đã chốt: **Docker image node:22-alpine**
Lý do: docker/compose v2 đã sẵn và user ubuntu có quyền docker; không cần cài Node lên host (host không có node global, tránh đụng OS đang chạy nhiều service khác); disk còn 11GB đủ cho image node:22-alpine (~50MB) + deps.

## 3. Service account
- Mac **không có gcloud CLI** (`command not found`) — không sao, chủ dự án tạo SA bằng GCP Console theo đúng hướng dẫn; key JSON chỉ để trên server (`/home/ubuntu/kidfocus-api/service-account.json`, chmod 600, ngoài git). **Chưa có key → phần verify bằng Admin SDK và verify ID token thật đang CHỜ KEY** (không tự tạo SA).

## 4. Skeleton đã dựng và chạy trên OCI
- `/home/ubuntu/kidfocus-api/`: `server.js` (Express), `Dockerfile` (node:22-alpine), `docker-compose.yml` (port `127.0.0.1:8080` — chưa expose ra ngoài), `.env` (chmod 600, ngoài git; chỉ chứa PORT/PROJECT_ID/public web API key + đường dẫn SA).
- Container `kidfocus-api` đang chạy (compose up -d --build OK).
- Endpoint: `GET /health` → `{"ok":true,"service":"kidfocus-api",...}`; `POST /api/getAiConfig` (đã port, envelope `{result}`); `POST /api/aiChat` (placeholder, yêu cầu App Check).
- Middleware: `requireAuth` (verify Firebase ID token — Admin SDK khi có SA, fallback REST identitytoolkit bằng public web key) bắt buộc cho mọi `/api/*`; `requireAppCheck` (header `x-firebase-appcheck`, verify qua Admin SDK) cho các endpoint trước đây enforceAppCheck (aiChat/aiSchedule/claimEarlyAccess ở M2).
- Smoke trên server: `/health` OK; `getAiConfig` không token → **401 UNAUTHENTICATED**; token sai → **401**; `aiChat` thiếu token → **401**. Verify bằng **token thật của tài khoản test**: CHƯA làm được — **chờ service account key** (adminReady hiện true theo env nhưng file key chưa có, verify thật sẽ test lại ngay khi key lên server).

M1 xong — DỪNG, chờ Muse duyệt sang M2.
