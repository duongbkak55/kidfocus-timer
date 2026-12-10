# KidFocus — phần iOS (port từ Android, giai đoạn I1)

Xem kế hoạch đầy đủ ở [docs/IOS_PORT_PLAN.md](../docs/IOS_PORT_PLAN.md).

## Cấu trúc

```
ios/
├── KidFocusCore/   Swift Package thuần Swift (Foundation only) — build/test bằng swift CLI
└── KidFocus/       App SwiftUI tối thiểu (I1: chỉ Learning Hub host bằng WKWebView)
```

## Build & test phần lõi (`ios/KidFocusCore`)

Yêu cầu: Swift 6.1+ (máy này dùng Command Line Tools 6.1.2). **XCTest không có sẵn với CLT**,
nên test dùng **Swift Testing** (`import Testing`):

```bash
cd ios/KidFocusCore
swift build     # build thuần
swift test      # chạy toàn bộ test
```

Kết quả thật trên máy này (Swift 6.1.2, macOS): `swift build` thành công; `swift test` →
**84/84 test passed** (13 suite), 0 fail. Danh sách suite port từ `app/src/test`:
`TimerStateTests`, `FocusTimePolicyTests`, `AgeBandTests`, `EarlyFocusCompletionTests`,
`DayCodecTests`, `ScheduleAnchorsMapTests`, `SchedulePlanTests`, `ScheduleTimelineTests`,
`ScheduleAdvisorTests`, `ScheduleDraftTests`, `InterviewQuestionBankTests` (đọc luôn
`shared/learning/www/interview-questions.json` qua `#filePath`, kỳ vọng đúng 100 câu),
`InterviewScenarioCodecTests`, `InterviewUiHelpersTests`.

## App `ios/KidFocus`

- Cấu hình dự án dạng **`project.yml` cho XcodeGen**: chạy `xcodegen generate` trong
  `ios/KidFocus` (cần cài XcodeGen bằng Homebrew — chủ dự án tự cài). Cách khác: tạo project
  tay trong Xcode rồi trỏ đúng `Sources/KidFocus`, `Resources/`, và folder `../../shared/learning/www`.
- App nạp Learning Hub từ **`shared/learning/www`** (folder reference tên `www`, không copy)
  bằng `WKWebView.loadFileURL`, chặn điều hướng ra ngoài bằng `WKNavigationDelegate`, bridge
  theo đúng `docs/LEARNING_HUB.md` (`window.KidFocusNative.postMessage` qua
  `WKScriptMessageHandler` + shim, `window.KidFocusHost.applyConfig/handleBack`).
- `Info.plist`: `NSMicrophoneUsageDescription` tiếng Việt (luyện phỏng vấn), khai báo đủ
  **4 orientation cho iPad** (tránh ITMS-90474), `NSUserNotificationsUsageDescription`.
- Bundle ID đang là **placeholder `com.kidfocusstudio.timer`** — cần chủ dự án xác nhận;
  `DEVELOPMENT_TEAM` để trống (chưa có team). Không archive/ký/upload.

### Trạng thái build thực tế (I1)

- `swift build`/`swift test` cho `KidFocusCore`: **xanh** (xem trên).
- App `KidFocus`: **chưa build thành .app** trên máy này vì thiếu project Xcode sinh ra
  (không được cài XcodeGen do giới hạn dung lượng). Đã kiểm chứng phần source bằng
  typecheck với SDK thật:

  ```bash
  XC=/Applications/Xcode.app/Contents/Developer
  SDK=$XC/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS26.5.sdk
  # 1) build module KidFocusCore cho iOS
  "$XC/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc" -emit-module -module-name KidFocusCore \
    -parse-as-library -sdk "$SDK" -target arm64-apple-ios26.0 -swift-version 6 \
    -emit-module-path /tmp/kfc/KidFocusCore.swiftmodule $(find KidFocusCore/Sources -name '*.swift')
  # 2) typecheck toàn bộ source app với Swift 6
  "$XC/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc" -typecheck -parse-as-library \
    -sdk "$SDK" -target arm64-apple-ios26.0 -swift-version 6 -I /tmp/kfc $(find KidFocus/Sources -name '*.swift')
  ```

  Kết quả: exit 0, **0 error / 0 warning** (Swift 6 mode, iPhoneOS 26.5 SDK, có `import KidFocusCore`).
  `project.yml` parse OK (YAML), `Info.plist` hợp lệ (`plutil -lint: OK`), `Localizable.xcstrings` JSON hợp lệ.

## Blocker cần chủ dự án

1. Apple Developer team + `DEVELOPMENT_TEAM`; `sudo xcode-select -s /Applications/Xcode.app`.
2. Xác nhận bundle ID thật (thay placeholder `com.kidfocusstudio.timer`).
3. Tạo iOS app trong Firebase project + `GoogleService-Info.plist`, bật APNs, App Check.
4. Tạo app trên App Store Connect + product RevenueCat; lấy **iOS SDK key** (`appl_…`).
5. Cài XcodeGen (brew) hoặc tạo project tay trong Xcode để build app; giải phóng dung lượng
   đĩa (máy còn ~4 GB; quy ước dừng build nếu `df -h /` < 1 GB).

Không port ở I1 (đã ghi trong kế hoạch): timer/alarm UI, Smart Schedule UI, Firebase sync,
RevenueCat, phỏng vấn UI.
