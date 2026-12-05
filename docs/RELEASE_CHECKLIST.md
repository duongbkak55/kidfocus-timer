# Release checklist — KidFocus

Áp dụng cho mọi bản phát hành (app Android + web + Functions). Version quy ước: `v<versionName>` (vd `v1.0.0-rc.6`), versionName trong `app/build.gradle.kts`.

## 1. Build
- [ ] `main` xanh: CI `Test` workflow (Android unit / web+learning+contract / functions) và `Build & Publish Release AAB` đều pass.
- [ ] Android: `./gradlew :app:assembleRelease` (ký bằng keystore local hoặc CI secrets) → `app/build/outputs/apk/release/app-release.apk` (+ AAB cho Play).
- [ ] Web: `cd web && npm test` (tự build `dist/`) → deploy hosting khi được duyệt: `firebase deploy --only hosting`.
- [ ] Functions: `firebase deploy --only functions` (chú ý: hiện project đang bị chặn Secret Manager do billing — xem [ARCHITECTURE.md](ARCHITECTURE.md)).

## 2. Test
- [ ] Android: `./gradlew :app:testDebugUnitTest` — 0 fail.
- [ ] Web: `cd web && npm test` (CHROMIUM_PATH cho test trình duyệt) — 0 fail.
- [ ] Functions: `cd functions && npm run lint && npm test` — 0 fail.
- [ ] Shared/golden: `node --test "shared/contract/test/*.test.js" "shared/sync/test/*.test.js" "shared/learning/tests/*.test.js"` — 0 fail (hai phía Android/web phải cùng pass trên một fixture).

## 3. Tag
- [ ] `git tag -a v<versionName> -m "..."` trên commit phát hành của `main` và `git push origin main --tags`.

## 4. Cài máy thật (G3 Pixel)
- [ ] `adb install -r app/build/outputs/apk/release/app-release.apk` (hoặc chép tay + cho phép cài từ nguồn không xác định).
- [ ] Kiểm tra thật: PWA cài được trên Chrome Android (menu ⋮ → "Thêm vào màn hình chính" / dấu +), thông báo push thật từ Functions (sau khi deploy), xóa mục trong nhật ký web, gộp dữ liệu khách khi đăng nhập lần đầu.

## 5. Nộp store (chỉ khi chủ dự án duyệt)
- [ ] Play Console: upload AAB, hoàn善 store listing (`store-listing/`), release notes, rollout từng đợt.
