# Schema versioning — KidFocus (R1)

Mọi nơi lưu dữ liệu đều có một phiên bản schema rõ ràng. Khi đổi format, bump version
và đăng ký migration ở đúng chỗ liệt kê dưới đây — không sửa migration cũ đã phát hành.

## 1. Firestore (đồng bộ tài khoản)

| Doc | Trường version | Giá trị hiện tại | Hằng số nguồn |
|---|---|---|---|
| `users/{uid}/sync/meta` | `schemaVersion` | 2 | `shared/sync/sync-v2.js` `SCHEMA_VERSION`, Android `SyncV2Model.SCHEMA_VERSION` |
| `users/{uid}/sync/settings` | `schemaVersion` | 2 | như trên (ghi qua `extra-sync.mjs` / `CloudSyncManager`) |
| `users/{uid}/{tasks,routines,completions,sessions,profiles}/{id}` | `schemaVersion` | 2 | như trên |
| `users/{uid}/dayLogs/{id}` | `schemaVersion` | 2 | `extra-sync.mjs` (web), `DayLogCloud.kt` (Android) |
| `users/{uid}/learning/{profileId}_tuduy` | `schemaVersion` | 2 | `extra-sync.mjs`, `TuduyCloudStore.kt` |
| `users/{uid}/backups/current` (v1 cũ) | `schemaVersion` | 1 | chỉ đọc để migrate, không ghi mới |

Quy ước bump Firestore:
1. Đổi format doc → tăng `SCHEMA_VERSION` ở **cả hai** `shared/sync/sync-v2.js` (web + spec chung)
   và `SyncV2Model.SCHEMA_VERSION` (Android), rồi thêm hàm migrate (vd `migrateV1`) trong cùng file.
2. Client nào đăng nhập đầu tiên claim lease 120 giây ở `sync/meta` (`migration-lease.mjs` /
   `MigrationLeasePolicy.kt`), chạy migration qua `pickWinner` transaction, rồi set `meta.schemaVersion` mới.
3. Reader từ chối doc có `schemaVersion` không khớp (`fromDoc` trả null) — test `shared/sync/test/sync-v2.test.js`
   và `app/src/test` đọc chung fixture để giữ hai phía đồng nhất.
4. Firestore Security Rules: hiện tại `users/{uid}/{document=**}` chỉ cho chủ sở hữu đọc/ghi (xem `firestore.rules`).
   Mọi thay đổi rules (vd thêm kiểm tra `schemaVersion` ở server) phải được mô tả trong báo cáo và duyệt
   riêng — **không deploy rules trong đợt này**.

## 2. Room (local Android)

- Version hiện tại: **8** (`SessionDatabase`, `exportSchema = true`).
- Đăng ký migration: định nghĩa `MIGRATION_x_y` trong `SessionDatabase.companion` rồi thêm vào
  `DataModule` qua `.addMigrations(...)`. Không bao giờ sửa migration đã ship; muốn đổi schema thì
  viết `MIGRATION_8_9` và bump `version = 9`.

## 3. localStorage (web guest)

- Key `kidfocus-web-guest-data-v1`, payload có field `version: 1` (đọc qua `readGuestRecords` ở
  `web/app/src/guest-store.mjs`). Đổi format thì bump cả tên key lẫn `version`, và xử lý bản cũ khi đọc.

## Test liên quan

- `shared/sync/test/sync-v2.test.js` — reference web.
- `web/test/schema-version.test.js` — kiểm tra hai phía (JS/Kotlin) dùng cùng hằng số.
- `app/src/test` đọc cùng fixture với `shared/sync/fixtures` (không fork).
