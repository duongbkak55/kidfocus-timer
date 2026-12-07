# Migration M3 — Android client chuyển sang REST trên OCI (báo cáo)

M2 đã duyệt (main @ f149244/e9aeb4a). M3 chuyển 5 call-site callable của Android sang REST, có cờ rollback, và kiểm chứng App Check chiều khẳng định từ client thật (Pixel 9 của chủ dự án, wireless debugging).

## 1. Web
Không đụng (M0 đã xác minh web không có callable). Web test vẫn xanh (`npm test` pass).

## 2. Cờ backend + rollback tức thì
- `BackendConfig` (mới): SharedPreferences `backend/use_oci_rest`, mặc định `BuildConfig.OCI_BACKEND_DEFAULT` (false ở production). `OCI_API_BASE_URL` từ env/local.properties (rỗng ở production → cờ không bao giờ bật).
- Production build không đổi hành vi (Firebase callable). Rollback = lật pref về false, không cần build lại.

## 3. 5 call-site đã chuyển (nhánh theo cờ, giữ nguyên đường Firebase khi cờ off)
- `GeminiApi.kt`: getAiConfig, aiChat
- `ScheduleAiApi.kt`: aiSchedule (qua `retryAiCall` giữ nguyên cơ chế refresh credential + retry), claimEarlyAccess
- `FirebaseAccountRepository.kt`: deleteAccount (+ method `currentIdToken()`)
- `OciRestClient` (mới, OkHttp): POST {base}/api/<tên>, body = data, header `Authorization: Bearer <ID token>` + `X-Firebase-AppCheck: <token>`; envelope `{result}/{error}` giữ nguyên; lỗi ném `OciRestException` cùng `Code` enum với `FirebaseFunctionsException`.
- `AiErrorMapper` + 4 ViewModel (QuickDayLog/ChildQuickLog/QuickSchedule/SmartSchedule) nhận diện thêm `OciRestException` cho QUOTA/DISABLED/UNAVAILABLE/APP_VERIFY.

## 4. Test
- Android unit: **441 pass / 0 fail** (gồm 6 test mới `OciRestClientTest` cho envelope/status mapping).
- Web `npm test`: pass. Functions `node --test`: 181 pass / 0 fail. Shared contract golden: 11 pass / 0 fail.
- APK test (đúng quy trình R0, signed release bằng keystore local):
  - `app/build/outputs/apk/release/app-release.apk` (CN=KidFocus Upload, SHA-256 19c05c20…3920e), build với `OCI_API_BASE_URL=https://api.kidfocus.134-185-83-168.sslip.io OCI_BACKEND_DEFAULT=true` (đã xác nhận trong BuildConfig của bản release).
  - `app/build/outputs/apk/debug/app-debug.apk` (bản `.debug`, cài song song trên Pixel 9 không đụng app production; debug có `ENABLE_AI_CHAT=true` và DebugAppCheckProvider).
  - Cài lên Pixel 9: bản release bị `INSTALL_FAILED_UPDATE_INCOMPATIBLE` (app production trên máy do Play ký bằng app-signing key khác upload key) → dùng bản debug để test, không uninstall app production.

## 5. Kiểm chứng trên Pixel 9 thật (instrumented test `OciBackendM3InstrumentedTest`, chạy bằng `connectedDebugAndroidTest`)
- PASS `ociRestWithRealIdToken_getConfig200_and_missingAppCheck401`: ID token thật của client → `getAiConfig` **200**; `aiChat` thiếu App Check header → **401** (phủ định).
- App Check chiều khẳng định: `ociAcceptsRealClientAppCheckToken` — server log trên OCI ghi **`{"app":"VALID","auth":"VALID"}`** → token App Check thật do client Android cấp (DebugAppCheckProvider trên Pixel 9) **được server OCI chấp nhận**, request qua được gate (không 401). HTTP trả về 503 do handler báo `EMPTY_AI_RESPONSE` (model trả nội dung rỗng ở lần gọi đó — cùng đường code với production; kiểm tra trực tiếp OpenRouter từ trong container bằng key trong secrets.env vẫn 200 OK).
- Kết luận: chiều khẳng định của App Check đã được kiểm chứng thật: client thật → token thật → OCI chấp nhận (app:VALID).

## 6. Việc còn chờ kiểm trên Pixel thật / về sau
- Luồng AI chat end-to-end trả lời thật (200 với `text`) trên thiết bị: chờ app Play-signed có cờ OCI (sau M5) hoặc đăng ký thêm cert; phần gate + auth đã xong.
- claimEarlyAccess / deleteAccount / push register trên thiết bị thật: chờ kịch bản M4/M5 (deleteAccount chỉ nên chạy với tài khoản test).

## Files
- Mới: `data/remote/BackendConfig.kt`, `data/remote/OciRestClient.kt`, test `OciRestClientTest.kt`, instrumented `OciBackendM3InstrumentedTest.kt`.
- Sửa: `GeminiApi.kt`, `ScheduleAiApi.kt`, `FirebaseAccountRepository.kt`, `AiErrorMapper.kt`, 4 ViewModel, `app/build.gradle.kts` (2 BuildConfig field), `DayLogQuickEntryG3Test.kt` (bổ sung constructor mới).
- OCI: thêm site `api.kidfocus.134-185-83-168.sslip.io` (caddy reverse_proxy → kidfocus-api:8080) và `docker network connect proxy kidfocus-api` để public health đã 200 — chỉ cấu hình hạ tầng test, chưa cutover client.

M3 xong — DỪNG, chờ Muse duyệt sang M4.
