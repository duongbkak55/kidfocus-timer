# KidFocus — phần iOS (port từ Android, đang ở giai đoạn I2)

Xem kế hoạch đầy đủ ở [docs/IOS_PORT_PLAN.md](../docs/IOS_PORT_PLAN.md).

## Cấu trúc

```
ios/
├── KidFocusCore/   Swift Package thuần Swift (Foundation only) — build/test bằng swift CLI
│   └── Sources/KidFocusCore/Learning/  bridge codec thuần (LearningBridgeCodec) + test
└── KidFocus/       App SwiftUI: home native placeholder + Learning Hub host WKWebView
    ├── project.yml            (XcodeGen — KHÔNG commit .xcodeproj sinh ra)
    ├── Sources/KidFocus/      KidFocusApp, LearningHubView, LearningHubBridge, LearningNativeConfig
    └── Resources/             Info.plist, Localizable.xcstrings (vi/en)
```

## Build & test phần lõi (`ios/KidFocusCore`)

Không cần sudo hay `xcode-select`; nếu `swift`/`xcrun` không tự nhận Xcode thì gắn
`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` vào lệnh:

```bash
cd ios/KidFocusCore
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun swift test
```

Kết quả thật (Xcode 26.6 toolchain, Swift 6 mode): **101/101 test passed** (14 suite) — 84 test
port từ `app/src/test` của I1 + 17 test mới cho `LearningBridgeCodecTests` (parse đủ 9 loại
message của bridge, cả trường hợp JSON lỗi, và parse kết quả `handleBack` về native).

## App `ios/KidFocus` — build thật bằng XcodeGen + xcodebuild (đã xanh ở I2)

XcodeGen 2.49.0 đã có sẵn (`xcodegen`). Không cần sudo: mọi lệnh build/run đều gắn
`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` (Xcode 26.6, SDK iPhoneSimulator 26.5).

```bash
cd ios/KidFocus
xcodegen generate   # sinh KidFocus.xcodeproj (đã .gitignore — chỉ commit project.yml)

DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild -project KidFocus.xcodeproj -scheme KidFocus -sdk iphonesimulator \
  -destination 'platform=iOS Simulator,id=<UDID iPhone 17 Pro>' \
  -derivedDataPath build/DerivedData build
# → ** BUILD SUCCEEDED ** (ký ad-hoc "Sign to Run Locally" cho simulator,
#   DEVELOPMENT_TEAM để trống, CODE_SIGNING không cần team; không archive/upload)
```

Đã kiểm chứng trong bundle `build/DerivedData/Build/Products/Debug-iphonesimulator/KidFocus.app`:
- `www/index.html` (+ `www/tuduy/`, `www/icons/`, …) — folder `shared/learning/www` được copy
  nguyên vào bundle đúng cấu trúc (folder reference tên `www` trong project.yml);
- `vi.lproj/Localizable.strings` và `en.lproj/Localizable.strings` — String Catalog compile OK.

Lưu ý: XcodeGen 2.49 **không có key `resources` ở target** (bị warning và bỏ qua) — resource
phải liệt kê trong `sources` (vd `type: folder` cho `www`, và file `.xcstrings` để XcodeGen
tự đưa vào phase resource).

**AppIcon**: ở I2 đã bỏ hẳn cấu hình `ASSETCATALOG_COMPILER_APPICON_NAME` (chưa có
`Assets.xcassets`) để build simulator sạch warning — sẽ thêm asset catalog + AppIcon thật ở
I7 trước khi phát hành.

### Smoke test trên simulator (đã chạy xong ở I2)

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
UDID=7D64A7C4-9DE7-4D1D-9EFC-E7E0CD34A177   # iPhone 17 Pro, iOS 26.5
APP=ios/KidFocus/build/DerivedData/Build/Products/Debug-iphonesimulator/KidFocus.app

xcrun simctl boot $UDID
xcrun simctl install $UDID $APP
# mở thẳng Learning Hub không cần tap (hook DEBUG-only --smoke-open-hub):
xcrun simctl launch --console-pty $UDID com.kidfocusstudio.timer --smoke-open-hub
# đọc bridge: phải thấy dòng "[LearningHubBridge] web → native: ready" (DEBUG-only, ghi stderr)
xcrun simctl io $UDID screenshot /tmp/smoke-hub.png
xcrun simctl spawn $UDID log show --last 2m --predicate 'process == "KidFocus"'
xcrun simctl terminate $UDID com.kidfocusstudio.timer
xcrun simctl uninstall $UDID com.kidfocusstudio.timer
xcrun simctl shutdown $UDID
```

Ghi chú: `os.Logger` của app **không persist** trên simulator này (`log show` không thấy) —
dùng `--console-pty` (PTY ⇒ stdout line-buffered) để đọc bản DEBUG của bridge. Ảnh smoke của
I2 nằm ở scratchpad: `ios-i2-smoke/smoke-home.png`, `smoke-hub-loaded.png`,
`smoke-hub-final.png`, `smoke-hub-ready.png`.

Kết quả smoke I2: app boot thành công, màn home native render (String Catalog en/vi hoạt động),
Learning Hub mở được từ `www` trong bundle và render đầy đủ (không trắng), console nhận
`web → native: ready`.

## Learning Hub bridge (đủ message như Android ở I2)

- Web → native (`window.KidFocusNative.postMessage`, đúng tên Android):
  `ready / screenChanged / profileChanged / learningResult / tuduyStoreChanged / speak /
  stopSpeech / installVoice / openInterview`. Parse thuần ở
  `KidFocusCore/Learning/LearningBridgeMessage.swift` (`LearningBridgeCodec`, có test), phần
  WKWebView ở `LearningHubBridge.swift` chỉ việc điều phối (TTS bằng AVSpeechSynthesizer,
  `installVoice` mở Cài đặt vì iOS không có VoiceInstaller).
- Native → web: `window.KidFocusHost.applyConfig(...)` (gọi khi web báo `ready` và mỗi lần
  trang load xong), `window.KidFocusHost.handleBack()` qua `requestBack(completion:)` — nút
  back native chỉ rời màn khi web trả `'home'` (giống Android; chuỗi trả về có/không có ngoặc
  kép đều được `LearningBridgeCodec.backReply` xử lý).
- Chặn điều hướng ra ngoài: `decidePolicyFor` chỉ cho phép file URL nằm trong `www` của
  bundle (so path bằng `standardizedFileURL`, main frame) — mọi link http/https ngoài đều bị
  cancel + hiện notice ngắn (chuỗi `learning.hub.blockedNavigation`).
- `openInterview` ở I2: hiện sheet placeholder "Sắp có" (chuỗi `interview.comingSoon.*`);
  phỏng vấn thật port ở I6.
- Message chỉ nhận từ main frame (`message.frameInfo.isMainFrame`) — giữ nguyên review của I1.

## Dung lượng đĩa

Trước mỗi build: `df -h /` — nếu còn < 1.5 GiB thì **dừng và báo** (máy hay transparencia
APFS nên số đọc dao động; khi đĩa căng, WebProcess của simulator khởi động chậm ~30s).
Luôn build với `-derivedDataPath build/DerivedData`. Cuối task xoá `ios/KidFocus/build/` và
`ios/KidFocusCore/.build/` để trả dung lượng (đã .gitignore). Không xoá cache nào khác
(`~/Library/Developer/...`, DerivedData toàn cục, simulator khác).

## Blocker còn lại (phân loại — xem chi tiết docs/IOS_PORT_PLAN.md mục 5)

- **build-time** (cần để build lên thiết bị thật/archive): Apple Developer team +
  `DEVELOPMENT_TEAM`; bundle ID thật (hiện placeholder `com.kidfocusstudio.timer`) đăng ký trên
  developer.apple.com. Simulator build/test thì KHÔNG cần.
- **chỉ ảnh hưởng tính năng**: Firebase iOS app + `GoogleService-Info.plist` + APNs + App
  Check; RevenueCat iOS public key (`appl_…`) + product trên App Store Connect; quyết định
  STT on-device hay qua server (I6).
- **chỉ ảnh hưởng upload/phát hành**: tạo app trên App Store Connect, TestFlight, Kids
  Category + privacy labels, AppIcon/asset thật (I7), archive ký thật bằng team.
- Đã gỡ khỏi blocker: `sudo xcode-select` (không cần — dùng `DEVELOPER_DIR`), cài XcodeGen
  (đã có sẵn 2.49.0).

Không port ở I2 (theo kế hoạch): timer/alarm, SwiftData, notifications, Smart Schedule UI,
Firebase sync, RevenueCat, phỏng vấn thật (I3–I6).
