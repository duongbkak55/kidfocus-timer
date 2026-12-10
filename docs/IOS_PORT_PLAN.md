# Kế hoạch port KidFocusTimer lên iOS

Phạm vi của tài liệu này: **giai đoạn I1–I2** (khảo sát + nền tảng + project chạy được & Learning
Hub hoàn chỉnh) trong thư mục `ios/`.
Nguồn tham chiếu: app Android `app/src/main/java/com/kidfocus/timer/**`, `shared/learning/`,
`docs/LEARNING_HUB.md`, `docs/ARCHITECTURE.md`, `docs/AI_AND_SUBSCRIPTIONS.md`, `functions/`.

> Không sửa code Android/web/functions trong quá trình port. Mọi thay đổi iOS chỉ nằm trong
> `ios/` và tài liệu này.

---

## 1. Tổng quan kiến trúc hiện tại (Android + dùng chung)

| Lớp | Công nghệ hiện tại | Ghi chú |
|---|---|---|
| App Android | Kotlin + Jetpack Compose + Room (schema v8) + DataStore + Hilt, minSdk 26 / targetSdk 36, package `com.kidfocusstudio.timer` | 178 file Kotlin, 89 test (JUnit4/Robolectric) |
| Learning Hub | Nội dung canonical ở `shared/learning/www` (PWA thuần), Android đóng gói thành assets và serve qua `WebViewAssetLoader` tại `https://appassets.androidplatform.net` | Bridge JSON thuần không phụ thuộc Android — **tái sử dụng nguyên trên iOS bằng WKWebView** |
| Web app | Preact + Vite PWA (`web/`), Firebase JS SDK, guest localStorage | không ảnh hưởng port iOS |
| Cloud Functions | Node 22, region `asia-southeast1` (`functions/`): `aiChat` + quota, `schedule*` (AI import/advise), RevenueCat webhook, account deletion, web push (`push.js`, cron 15 phút) | **backend tái sử dụng nguyên**, iOS gọi qua Firebase Functions SDK (callable) |
| Firebase | Auth (anonymous + account), Firestore sync v2 (per-doc LWW, tombstones, migration lease), Remote Config, App Check, FCM | cần tạo **iOS app trong Firebase project hiện có** + `GoogleService-Info.plist` |
| Billing/AI gate | RevenueCat (Android SDK key `goog_…`), entitlement `premium`, Remote Config `ai_enabled`, quota 10 câu/ngày free | iOS dùng RevenueCat iOS SDK + **iOS API key mới** |
| Contract dùng chung | `shared/contract/rules.js` + fixtures, `shared/sync/sync-v2.js` (chuẩn sync v2 chạy cả web lẫn Android) | iOS phải implement đúng contract này (xem `SCHEMA_VERSIONING.md`) |

Các mảng tính năng Android chính (điểm neo file):

- **Timer Pomodoro + foreground service**: `domain/model/TimerState|TimerPhase|TimerSettings|FocusTimePolicy|EarlyFocusCompletion`, `service/TimerService.kt`, `ui/screens/FocusScreen|BreakScreen|CelebrationScreen`, `ui/viewmodel/TimerViewModel.kt`.
- **Lịch sinh hoạt (scheduled tasks) + báo thức**: `domain/model/ScheduledTask`, `data/schedule/*` (Room store, JSON cloud), `alarm/AlarmScheduler|TaskAlarmReceiver|BootReceiver|ExactAlarmPermission` (`SCHEDULE_EXACT_ALARM`, `setExactAndAllowWhileIdle`), `ui/screens/Schedule*|DailyScheduleScreen|QuickScheduleScreen|TodayActivityScreen`.
- **Smart Schedule (AI)**: `domain/schedule/*` (Advisor/Plan/Timeline/Draft thuần logic), `data/remote/ScheduleAiApi|OciRestClient|ScheduleImageProcessor`, `ui/screens/SmartScheduleScreen`, `ui/viewmodel/SmartScheduleViewModel`, Functions `schedule*.js`. Gồm cả **kế hoạch “dời giờ ngủ/dậy từng 15 phút / 3 ngày”** (`SchedulePlan`).
- **Routines (thói quen có deadline)**: `data/database/Routine*`, `domain/model/RoutineModels.kt`, `service/RoutineAlarm*|RoutineNotificationManager`, `ui/screens/Routine*`.
- **Day log (nhật ký thực tế)**: `domain/daylog/*`, `data/daylog/*`, `ui/screens/DayLog*`.
- **Learning Hub + Tuduy + Interview**: `ui/screens/LearningScreens|InterviewScreens`, `ui/learning/*` (WebView host, `InterviewRecorder` = MediaRecorder, `LearningTtsController` = android TTS, `InterviewSpeechPlayer`), `data/repository/LearningRepository|InterviewRepository|InterviewQuestionLoader`, nội dung `shared/learning/www` (gồm `interview-questions.json` 100 câu, `tuduy/`).
- **Hồ sơ bé + độ tuổi**: `ChildProfileEntity`, `domain/model/AgeBand` (wire id `2-3, 4-5, 5-6, l1, l2, l3`).
- **Parent PIN / parental gate**: SHA-256 hex trong DataStore (`SettingsDataStore.verifyPin/sha256Hex`), `PinEntryScreen`, `ParentSession` — trên iOS lưu **Keychain**.
- **Onboarding**: `ui/screens/OnboardingScreen.kt` + `ChildProfileScreens`.
- **Đồng bộ cloud**: `data/cloud/*` (Firebase Auth, Firestore sync v2, migration lease, owner gate), `data/datastore/SettingsDataStore` (settings LWW lên `users/{uid}/sync/settings`).
- **AI chat**: `ui/screens/AiChatScreen`, `data/remote/GeminiApi|AiErrorMapper|OciRestClient` — app không bao giờ giữ secret, gọi callable `aiChat` (quota trong Firestore transaction).
- **Thông báo**: `POST_NOTIFICATIONS`, exact alarm, boot receiver, routine reminders (cả server-side `sendRoutineReminders` qua web push).
- **Khác**: theme (`AppTheme`), lịch sử focus (`FocusHistory`), `childlog` (lock-screen child log), keep-screen-on, calm mode, ảnh lịch (`ScheduleImageProcessor`), celebration.

---

## 2. Bản đồ tính năng Android → iOS

| Tính năng Android | tương đương iOS đề xuất | Tái sử dụng nguyên | Ghi chú / rủi ro |
|---|---|---|---|
| Jetpack Compose UI | **SwiftUI** (iOS 17+, String Catalog cho vi/en) | — | đổi toàn bộ UI; giữ nguyên tên màn hình để map test |
| Room (schema v8) | **SwiftData** (iOS 17+) hoặc SQLite thuần; đề xuất SwiftData + migration plan riêng | schema/rule ở `shared/contract` | Room→SwiftData không có sẵn; cần viết migration từ dữ liệu Android nếu cần chuyển máy (thực ra mỗi máy một bản cài đặt, sync qua cloud nên không cần migrate local) |
| DataStore (settings, PIN hash, scenarios) | **SwiftData/UserDefaults + Keychain** (PIN SHA-256 hex lưu Keychain, không bao giờ ghi plaintext) | — | Keychain cho mục nhạy cảm (PIN); còn lại SwiftData |
| AlarmManager + `SCHEDULE_EXACT_ALARM` + `setExactAndAllowWhileIdle` + BootReceiver | **UserNotifications local notifications** (pending tối đa **64**), hoặc `UNCalendarNotificationTrigger`; không có “exact alarm” guarantee; khi app foreground lại thì reconciliation theo timestamp | — | iOS không guarantee deliver đúng giây; giải pháp: đặt thông báo gần giờ + tính lại phần còn lại của timer khi app mở lại (timestamp-based), xem mục 3 |
| Foreground service chạy timer (`TimerService`, `FOREGROUND_SERVICE_SPECIAL_USE`) | **không có foreground service tương đương**; dùng local notification + `BGTaskScheduler` (`BGAppRefreshTask`/`BGProcessingTask`) để reschedule; màn hình sáng khi chạy bằng `idleTimerDisabled` | — | timer chạy nền bị suspend sau ~phút; phải “bù giờ” khi active lại |
| `POST_NOTIFICATIONS` runtime permission | `UNUserNotificationCenter.requestAuthorization` | — | bắt buộc trước iOS 12+; badge/sound tuỳ chọn |
| WebView + `WebViewAssetLoader` (`https://appassets.androidplatform.net`) | **WKWebView** nạp `loadFileURL` từ folder `www` (bundle từ `shared/learning/www`), chặn navigation ngoài thư mục bằng `WKNavigationDelegate` | `shared/learning/www` **nguyên**, bridge cùng tên (`KidFocusNative`/`KidFocusHost`) | xem `ios/KidFocus/Sources/KidFocus/LearningHubBridge.swift` (I1 đã làm skeleton) |
| `android.speech.tts` (`LearningTtsController`) | **AVSpeechSynthesizer** (voice `vi-VN`) | — | `installVoice` trên iOS mở Settings thay vì VoiceInstaller |
| MediaRecorder (`InterviewRecorder`) | **AVAudioRecorder** + `AVAudioSession` (category `.playAndRecord`) | — | cần `NSMicrophoneUsageDescription` (đã có trong Info.plist) |
| Speech-to-text phỏng vấn (`data/remote/InterviewSpeechClient`) | gọi cùng endpoint qua Functions, hoặc `SFSpeechRecognizer` (on-device, cần quyền) — quyết định ở I6 | endpoint Functions giữ nguyên | — |
| Firebase Auth/Firestore/App Check/FCM | **Firebase iOS SDK** (Swift Package `FirebaseAuth`, `FirebaseFirestore`, `FirebaseFunctions`, `FirebaseMessaging`, `FirebaseAppCheck`) | project Firebase hiện tại, rules Firestore giữ nguyên | cần tạo iOS app trong Firebase console + `GoogleService-Info.plist` (chủ dự án) |
| Sync v2 (LWW, tombstones) | port `shared/sync/sync-v2.js` + `shared/contract/rules.js` sang Swift (đã có bản Kotlin `SyncV2Model.kt` để đối chiếu) | contract + fixtures dùng chung | test golden bằng fixtures trong `shared/contract/fixtures` |
| RevenueCat Android (`goog_…`) | **RevenueCat iOS SDK**, cùng entitlement `premium`, product Apple tạo trong App Store Connect | entitlement/product map ở server (webhook) giữ nguyên | cần **iOS public SDK key** mới + product trên App Store Connect |
| AI chat/quota | gọi callable `aiChat` qua `FirebaseFunctions` (giống Android), quota server-side giữ nguyên | Functions `index.js` nguyên | không bao giờ bundle secret trong app iOS |
| Remote Config (`ai_enabled`, quota…) | Firebase Remote Config iOS SDK, cùng default trong `remoteconfig.template.json` | template giữ nguyên | — |
| Push (web push + FCM) | **APNs qua FCM** (FirebaseMessaging tự động), local notification cho alarm client-side | `push.js` server-side giữ nguyên | cần bật APNs trong Xcode + Firebase console |
| Onboarding / child profiles / age band | SwiftUI screens mới; `AgeBand` wire id giữ nguyên (`2-3…l3`) — đã port trong `KidFocusCore` | — | — |
| Exact alarm permission UI (`ExactAlarmPermission`) | iOS **không cần và không có** quyền tương đương; thay bằng giải thích “thông báo có thể trễ vài giây” + cài đặt “Thông báo quan trọng (Time Sensitive)” nếu cần | — | khác biệt cần truyền thông cho phụ huynh |
| Lock-screen child log (`childlog/`, `allowLockScreenChildLog`) | **App Clips hoặc Widget (WidgetKit)** để log nhanh không mở app | — | quyết định ở I4; Widget cần dữ liệu shared qua App Group |
| Ảnh lịch (`ScheduleImageProcessor`, crop dialog) | PhotosUI + SwiftUI crop hoặc `PHPicker` | — | lưu ảnh trong App Group container nếu widget đọc được |
| Store listing / Kids Category | App Store Connect (app mới), nếu chọn **Kids Category**: parental gate bắt buộc trước subscription/link ngoài, khai báo third-party SDK + child data | `docs/LEARNING_HUB.md` mục Store release | xem mục 5 |

### Đã port xong ở I1 (xem `ios/KidFocusCore`)

- Model cơ bản: `TaskType` (đủ 24 loại + ngày mặc định theo Calendar), `TaskCategory`, `TimerPhase`, `TimerState`, `TimerSettings`, `AppTheme`, `AgeBand`, `ScheduledTask`, `FocusSession` (từ `SessionEntity`), `FocusTimePolicy`, `EarlyFocusCompletion`.
- Smart Schedule thuần logic: `DayCodec` + `ScheduleIds`, `ScheduleAnchors`/`Block`/`ScheduleThresholds`, `SchedulePlan` (kế hoạch từng bước 15 phút), `ScheduleChange`/`Finding`/`RuleId`/`Severity`, `ScheduleAdvisor.advise` (11 rule, trừ 3 rule từ day log — xem lưu ý bên dưới), `intervalsForDay`, `ScheduleTimeline`, `ScheduleDraft` + `DraftItem` + `ScheduleDraftMapper` (parse/validate/merge/warnings), `ScheduleJson` (anchors map/JSON), `SchedulePlanJson`.
- Interview: `InterviewQuestion`/`InterviewQuestionBank` (parse `interview-questions.json`, `draw`), `InterviewScenario`/`InterviewScenarioCodec`, helper (`interviewLevelStars`, `pickPraiseIndex`, 4 lời khen tiếng Việt).
- Test: port tương ứng 13 suite / **84 test** từ `app/src/test` (`TimerStateTest`, `FocusTimePolicyTest`, `AgeBandTest`, `EarlyFocusCompletionTest`, `DayCodecTest`, `ScheduleAnchorsMapTest`, `SchedulePlanTest`, `ScheduleTimelineTest`, `ScheduleAdvisorTest`, `ScheduleDraftTest`, `InterviewQuestionBankTest`, `InterviewScenarioCodecTest`, `InterviewUiHelpersTest`) — `swift test` xanh 84/84.
- Lưu ý: `ScheduleAdvisor.advise` bản Android còn cộng thêm finding từ `ActualScheduleAdvisor` (day log: `BED_DRIFT`, `TASK_OVERRUN`, `OFTEN_SKIPPED`). Bản iOS I1 chưa port day log nên chưa có 3 rule này; với `actualEntries` rỗng thì kết quả y hệt Android (đủ các ca test). Port day log ở I4.

---

## 3. Rủi ro khác biệt nền tảng quan trọng

1. **Không có exact alarm & foreground service trên iOS.**
   - Local notification pending tối đa **64** (Android không giới hạn như vậy) → cần chiến lược gộp: chỉ đặt thông báo cho các task trong N ngày tới, reschedule khi app active hoặc qua `BGTaskScheduler` (processing/fetch).
   - iOS có thể deliver trễ hoặc không đánh thức màn hình đúng giây (đặc biệt khi app bị kill). Giải pháp đề xuất: lưu `phaseStartedAt`/`deadline` theo timestamp; mỗi lần app foreground hoặc nhận notification, tính lại thời gian còn lại (`TimerState` port đã giữ nguyên ngữ nghĩa `remainingSeconds`), rồi cập nhật UI. Phần “đánh thức” vẫn bằng local notification + âm thanh.
   - `SCHEDULE_EXACT_ALARM` và `ACTION_REQUEST_SCHEDULE_EXACT_ALARM` không tồn tại trên iOS — không cần port permission UI đó.
2. **Timer nền bị suspend.** Foreground service Android không có tương đương; dùng `idleTimerDisabled` khi app mở + notification khi app nền + reconciliation khi mở lại. Cân nhắc `Audio` background mode nếu muốn giữ app sống khi phát nhạc đồng hành (chưa cần ở I1–I3).
3. **WKWebView khác WebViewAssetLoader.** Android serve bằng domain ảo; iOS nạp `file://` từ bundle folder `www` + chặn navigation ngoài thư mục (`decidePolicyFor` → cancel). Service worker của PWA chỉ đăng ký ở chế độ standalone — giữ nguyên hành vi trong `shared/learning/www`.
4. **Keychain cho PIN**: SHA-256 hex y hệt Android để dữ liệu cloud (`users/{uid}/sync/settings`) tương thích; lưu trong Keychain với `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`.
5. **StoreKit/RevenueCat**: subscription trên iOS phải qua App Store Connect; nếu phát hành category **Kids**, mọi entry point subscription/link ngoài phải đi qua parental gate (đã có ở Android — port sang iOS), và phải khai báo quyền riêng tư trẻ em + third-party SDK (Firebase, RevenueCat) trong App Privacy.
6. **iPad & orientation (ITMS-90474)**: nếu hỗ trợ iPad thì hoặc khai báo đủ 4 orientation (`UISupportedInterfaceOrientations~ipad`, đã làm trong `ios/KidFocus/Resources/Info.plist`) hoặc bật `UIRequiresFullScreen=true`. Đã chọn đủ 4 hướng.
7. **APNs & push**: cần bật trong Xcode (target Signing & Capabilities → Push Notifications) và upload key trong Firebase console; server-side `push.js` giữ nguyên.
8. **App Check**: đăng ký iOS app trong Firebase App Check (DeviceCheck) trước khi bật `enforceAppCheck=true`.
9. **Đồng bộ múi giờ/ngày**: logic lịch dùng `CalendarDate`/`ClockTime` thuần ngày (port từ `java.time`) để tránh trôi nửa đêm — đã làm trong `KidFocusCore`.

---

## 4. Chia giai đoạn I1…I7 với tiêu chí xong

| Giai đoạn | Nội dung | Tiêu chí xong |
|---|---|---|
| **I1 — Nền tảng (đây)** | Kế hoạch này; `ios/KidFocusCore` (model + Smart Schedule thuần + interview codec, 84 test); `ios/KidFocus` skeleton SwiftUI + Learning Hub host WKWebView + `project.yml` + Info.plist; `ios/README.md` | `swift build`/`swift test` xanh trong `ios/KidFocusCore`; app sources typecheck với iOS SDK; tài liệu được duyệt |
| **I2 — Project chạy được & Learning Hub hoàn chỉnh** ✅ **đã xong** | `xcodegen generate` từ `ios/KidFocus/project.yml`; build bằng Xcode 26.6 + SDK iPhoneSimulator 26.5 bằng `xcodebuild … -derivedDataPath build/DerivedData` (không cần sudo — gắn `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`); bridge đủ message, back, config; String Catalog vi/en | ✅ `BUILD SUCCEEDED`; app chạy trên simulator iPhone 17 Pro (iOS 26.5), `KidFocus.app/www/index.html` tồn tại trong bundle; mở được Learning Hub từ `shared/learning/www` (render đầy đủ, ảnh smoke trong scratchpad), console xác nhận `web → native: ready`; chặn navigation ngoài (file URL ngoài `www` bị cancel + notice); `swift test` 101/101 |
| **I3 — Timer + thông báo + dữ liệu cơ bản** ✅ **đã xong** | SwiftData schema (tasks, sessions, settings, profiles, routines, day log); timer engine timestamp-based; UserNotifications (64-limit); onboarding + PIN Keychain + parental gate | ✅ xem mục "Đã xong ở I3/I4" bên dưới |
| **I4 — Lịch sinh hoạt + Smart Schedule UI + routines + day log** ✅ **đã xong (offline)** | CRUD tasks/anchors, `ScheduleAdvisor` UI đủ 11 rule (gồm 3 rule day log), `SchedulePlan` áp từng bước, `ScheduleTimeline`, `ScheduleDraft` editor; routines + completions + reminders; day log CRUD; interview practice offline (I6 phần không cần mạng) | ✅ xem mục "Đã xong ở I3/I4" bên dưới |
| **I5 — Cloud sync** ✅ **đã xong (code)** | Firebase iOS app + `GoogleService-Info.plist` (không commit), Auth email/Ẩn danh, Firestore sync v2 port (`Sync/SyncV2.swift`), dayLogs + settings LWW, migrate v1 | ✅ `swift test` 143/143 (golden fixtures sync pass); đồng bộ 2 thiết bị thật cần GoogleService-Info.plist trên máy thật |
| **I6 — Premium + AI + phỏng vấn** ✅ **đã xong (code)** | RevenueCat iOS SDK + entitlement `premium` (key đọc từ build setting, mặc định rỗng); `aiChat` callable + quota UI; phỏng vấn AVAudioRecorder/AVSpeechSynthesizer + cú mascot + confetti + chuông | ✅ build xanh; mua thật cần `REVENUECAT_IOS_API_KEY` + product App Store Connect (mục 4 bên dưới) |
| **I7 — Hoàn thiện phát hành** | iPad layout, accessibility (VoiceOver), localization đầy đủ, Kids Category review, TestFlight (cần team), privacy nutrition labels | build release archive (khi có team), TestFlight beta, checklist `docs/RELEASE_CHECKLIST.md` mở rộng cho iOS |

Quy tắc chung mỗi giai đoạn: không sửa code Android/web/functions; `swift test` trong `ios/KidFocusCore` luôn xanh; app iOS build được bằng Xcode của chủ dự án.

---

### Đã xong ở I2 (lệnh build/smoke cụ thể xem `ios/README.md`)

- `xcodegen generate` từ `ios/KidFocus/project.yml` (XcodeGen 2.49.0 đã có sẵn) → `xcodebuild -scheme KidFocus -sdk iphonesimulator … -derivedDataPath build/DerivedData` **BUILD SUCCEEDED** (Xcode 26.6, SDK iPhoneSimulator 26.5, ký ad-hoc cho simulator, `DEVELOPMENT_TEAM` để trống — build simulator không cần team/sudo).
- `shared/learning/www` vào bundle đúng cấu trúc `KidFocus.app/www/` (folder reference trong `sources` — XcodeGen 2.49 không có key `resources` ở target); `Localizable.xcstrings` compile thành `vi/en.lproj` trong bundle.
- Bridge 2 chiều đủ message như Android (`ready/screenChanged/profileChanged/learningResult/tuduyStoreChanged/speak/stopSpeech/installVoice/openInterview` + `applyConfig`/`handleBack`); **parse message thuần chuyển vào `KidFocusCore` (`LearningBridgeCodec`) kèm 17 test** — `swift test` tổng **101/101 xanh (14 suite)**. Phần WKWebView chỉ còn điều phối (TTS = AVSpeechSynthesizer; `installVoice` mở Cài đặt vì iOS không có VoiceInstaller).
- Nút back native gọi `KidFocusHost.handleBack()` và chỉ rời màn khi web trả `'home'` (`LearningBridgeCodec.backReply` xử lý cả chuỗi có/không ngoặc kép); chặn mọi điều hướng ra ngoài `www` (kể cả link http/https) + notice theo String Catalog; `openInterview` hiện sheet "Sắp có" (port thật ở I6).
- Smoke trên simulator iPhone 17 Pro (iOS 26.5, UDID `7D64A7C4-…`): app boot, home native render, Learning Hub render đầy đủ từ bundle (không trắng), console (`simctl launch --console-pty`) xác nhận **`web → native: ready`**; đã terminate/uninstall/shutdown. Ảnh smoke lưu ở scratchpad `ios-i2-smoke/`.
- AppIcon: **chọn bỏ cấu hình AppIcon ở I2** (chưa có `Assets.xcassets`) để build simulator sạch warning — thêm asset thật ở I7.
- `Info.plist`: giữ nguyên thay đổi review của I1 (không `UIBackgroundModes`, không `NSUserNotificationsUsageDescription`); thêm `CFBundleExecutable=$(EXECUTABLE_NAME)` (bắt buộc vì `GENERATE_INFOPLIST_FILE=NO`, thiếu là `simctl install` báo "missing or invalid CFBundleExecutable").

---

### Đã xong ở I3/I4 (offline — không cần Firebase/RevenueCat)

**KidFocusCore** (`swift test` **127/127 xanh, 18 suite** — 101 test cũ + 26 test mới):
- `Core/Sha256.swift`: SHA-256 thuần Swift (không cần CryptoKit), test bằng vector chuẩn + đối chiếu CryptoKit cả chuỗi UTF-8 tiếng Việt — dùng để băm PIN, khớp đúng `SettingsDataStore.sha256Hex` của Android.
- `DayLog/DayLogModels.swift`: `DayLogSource`/`DayLogCategory`/`DayLogEntry` (+`validate`, `durationMinutes`), `newerDayLog` (LWW, delete thắng ở cùng version), codec cloud `DayLogCloud` (schemaVersion 2).
- `DayLog/DayPlan.swift`: `planForDate` + `compareWeek` port nguyên từ `DayPlan.kt` (gán bản ghi↔plan theo thời gian gần nhất, hỗ trợ task 23:55 bắt đầu 00:05 hôm sau, ghép SLEEP với WAKE hôm sau).
- `DayLog/ActualScheduleAdvisor.swift`: port đủ `overlapsSchool`/`hasTimingEvidence`/`evaluate` — 3 rule còn lại `BED_DRIFT`/`TASK_OVERRUN`/`OFTEN_SKIPPED`. `ScheduleAdvisor.advise` nhận thêm `actualEntries`/`extendedMinutesByLogId` và cộng finding như Android (distinct + sort ổn định theo severity) → advisor đủ **11 rule** (`RuleId.allCases.count == 11`, đúng bằng Android; 8 rule tĩnh + 3 rule day log).
- Test mới: `Sha256Tests` (3), `ActualScheduleAdvisorTests` (7 — port nguyên `ActualScheduleAdvisorTest.kt`), `DayComparisonTests` (13 — port `DayComparisonTest.kt` incl. cloud round-trip), `ScheduleAdvisorDayLogTests` (2 — tích hợp advise + day log).

**App `ios/KidFocus`** (`xcodegen generate` + `xcodebuild -sdk iphonesimulator … -derivedDataPath build/DerivedData build` → **BUILD SUCCEEDED**, Swift 6 strict concurrency clean, chỉ còn warning AppIntents của simulator):
- **SwiftData** (`Data/Persistence.swift`): 9 model (`ScheduledTaskRecord`, `FocusSessionRecord`, `ChildProfileRecord`, `RoutineRecord`, `RoutineCompletionRecord`, `DayLogEntryRecord`, `AppSettingsRecord`, `ScheduleAnchorsRecord`, `SchedulePlanRecord`) + `AppStore` (@MainActor @Observable) toàn bộ CRUD; anchors/plan lưu JSON đúng định dạng cloud (`ScheduleJson`/`SchedulePlanJson`) theo profile.
- **PIN Keychain** (`Data/KeychainPin.swift`): SHA-256 hex lưu `kSecClassGenericPassword` với `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`, plaintext không bao giờ ghi đĩa. Parental gate: tab Cài đặt bị khoá bằng `PinEntryView` (4 số, nhập 2 lần khi đặt) nếu đã đặt PIN; `SettingsView` đủ theme/timer defaults/keep-screen-on/calm mode/sound/allow-extend/learning age/PIN/version.
- **Onboarding + profiles**: `OnboardingView` (welcome → hồ sơ bé: tên/avatar/AgeBand wire id `2-3…l3` → tuỳ chọn đặt PIN) + quản lý nhiều profile ở Settings (thêm/sửa/lưu trữ, chọn profile active).
- **Timer engine** (`Timer/TimerEngine.swift`): timestamp-based — lưu `phaseEndsAt`, mỗi tick và mỗi lần `didBecomeActive` tính lại `remainingSeconds` từ đồng hồ thật (bù giờ khi app bị suspend/kill, snapshot trong UserDefaults); start/pause/resume/extend (qua `FocusTimePolicy`)/completeEarly (qua `EarlyFocusCompletion`)/stop; ghi `FocusSession` khi kết thúc; `isIdleTimerDisabled` khi chạy + keepScreenOn; màn Focus/Break/Celebration + Focus History (`Features/FocusTimerView.swift`).
- **Thông báo** (`Services/NotificationManager.swift`): `UNUserNotificationCenter` — xin quyền, báo thức task theo occurrence 7 ngày tới (sort theo thời điểm, cắt đúng **giới hạn 64 pending** của iOS), reschedule khi app active; timer-end notification; routine reminders (port `RoutineTime.nextReminder`); `Info.plist` thêm `NSUserNotificationsUsageDescription` (vi).
- **Điều hướng**: `TabView` 5 tab — Today / Timer / Routines / Learn / Settings (`KidFocusApp.swift`).
- **Today/Schedule/Quick Schedule** (`Features/TodayView.swift`, `ScheduleViews.swift`): thẻ ngang hôm nay (bấm là chạy timer task), CRUD task (TaskEditView: tên/loại 24 TaskType/emoji/giờ/ngày lặp/thời lượng/enabled), anchors wake/bed/commute, QuickSchedule tạo nhanh.
- **Smart Schedule** (`Features/SmartScheduleView.swift`): findings của `ScheduleAdvisor` (đủ 11 rule incl. day log, nút áp suggestion), `SchedulePlan` tạo/áp từng bước 15 phút/3 ngày, `ScheduleTimeline` (thanh + danh sách), `ScheduleDraft` editor áp qua `draft.merge`.
- **Routines + Day Log** (`Features/RoutinesView.swift`): CRUD routine (deadline, repeat mask, reminder), check-off hôm nay với policy ON_TIME/LATE/MISSED (port `RoutineCompletionPolicy`), reminders; day log CRUD với LWW delete (`newerDayLog`).
- **Interview practice offline (I6 phần không cần mạng)** (`Features/InterviewPracticeView.swift`): nạp `www/interview-questions.json` qua `InterviewQuestionBank`, lọc cấp độ, TTS `AVSpeechSynthesizer` (vi-VN/en-US), ghi âm `AVAudioRecorder` + phát lại `AVAudioPlayer` (`.playAndRecord`), khen qua `interviewPraiseMessages`/`pickPraiseIndex`, kịch bản phụ huynh lưu bằng `InterviewScenarioCodec` (UserDefaults theo profile). Mở được từ tab Learn **và** từ bridge `openInterview` của Learning Hub (thay sheet "Sắp có" cũ bằng màn thật).
- `Localizable.xcstrings`: đủ **196 key vi/en** cho toàn bộ màn hình mới.
- Smoke simulator iPhone 17 Pro (iOS 26.5): app boot, hỏi quyền thông báo với chuỗi vi trong Info.plist, không crash.

---

### Đã xong ở I5/I6 (cloud sync + Premium + AI + phỏng vấn vui nhộn)

**KidFocusCore** (`swift test` **143/143 xanh, 20 suite** — 127 test cũ + 16 test mới):
- `Sync/SyncValue.swift` + `Sync/SyncV2.swift`: port thuần Swift của `shared/sync/sync-v2.js` (đối chiếu `SyncV2Model.kt`): coercion theo từng collection, `toDoc`/`fromDoc`, LWW `pickWinner` (hoà `updatedAtMillis` thì so `deviceId`), chính sách completions `betterCompletion` (ON_TIME thắng rồi sớm nhất), tombstone, `migrateV1` (snapshot v1 → doc v2, bỏ completion mồ côi), `parseSettings` (KHÔNG gồm PIN/onboarding — device-only), `newId` 52-bit, `normalizeDays`.
- `Contract/ContractRules.swift`: port `shared/contract/rules.js` — `dailyGoalMinutes`, `goalProgress`, `focusMinutes`, `streakDays`/`streakFromCompletions`, difficulty Dễ/Vừa/Khó, `taskOnDate`/`routineOnDate`.
- Test mới chạy đúng fixture dùng chung: `SyncV2Tests` (7 test: `shared/sync/fixtures/{v1-snapshot,v1-expected,conflicts}.json` — migrate, xung đột, từ chối doc lỗi, newId 100k, normalizeDays, parseSettings) và `ContractRulesTests` (9 test: `shared/contract/fixtures/core-rules.json` incl. guestMerge=LWW).

**App `ios/KidFocus`** (xem `project.yml` — thêm SPM `firebase-ios-sdk` từ 11.0.0: FirebaseCore/Auth/Firestore/Functions/RemoteConfig/AppCheck; `purchases-ios-spm` từ 5.0.0: RevenueCat):
- `Resources/GoogleService-Info.plist` **không commit** (đã thêm vào `ios/.gitignore`, có bản mẫu `.example`); `project.yml` thêm resource với `optional: true` nên project vẫn generate khi file vắng. App chỉ `FirebaseApp.configure()` khi plist có trong bundle, ngược lại chạy **local-only** không crash.
- `Services/FirebaseManager.swift`: App Check (Debug provider ở DEBUG, DeviceCheck ở Release), Auth Email/Password + anonymous + sign-out, Remote Config defaults đúng `remoteconfig.template.json` + `fetchAndActivate`, functions region `asia-southeast1`.
- `Services/CloudSyncService.swift` + `Data/SyncMapping.swift` + journal tombstone ở `AppStore`: đồng bộ 2 chiều `users/{uid}/{tasks,routines,completions,sessions,profiles}` (LWW/tombstone qua `SyncV2.pickWinner`), `dayLogs` (codec `DayLogCloud`, LWW `updated_at`), `sync/settings` (một doc LWW, **loại PIN & onboarding**), `sync/meta` + migrate một lần từ `backups/current` (v1) bằng `SyncV2.migrateV1`. Ghi batch ≤ 450. `SettingsView` có mục Cloud Sync (trạng thái tài khoản, đăng nhập/đăng ký/ẩn danh, Đồng bộ ngay, lần sync cuối).
- `Services/RevenueCatService.swift`: đọc `REVENUECAT_IOS_API_KEY` từ Info.plist (`$(REVENUECAT_IOS_API_KEY)`, build setting mặc định rỗng → trạng thái unconfigured êm, không hardcode key); configure với Firebase UID làm appUserID + `logIn`/`logOut` khi đổi tài khoản; entitlement `premium`; gói `$rc_monthly`/`$rc_annual` của offering `default`; purchase/restore. `Features/PaywallView.swift` + `GatedPaywall`: mọi đường vào paywall ngoài Settings đều qua **parental gate** (Kids Category).
- `Services/AiChatService.swift` + `Features/AiChatView.swift`: gọi callable `aiChat`/`getAiConfig` (region `asia-southeast1`) — **không bao giờ bundle API key**; payload `{guestId, requestId, modelId, messages}`, retry 1 lần với cùng payload khi UNAUTHENTICATED (App Check refresh); hiển thị quota hôm nay, model picker (premium bị khoá), lỗi thân thiện (hết quota / premium / offline / chưa cấu hình). Mở từ tab Learn (qua PIN gate) và Settings.
- `Features/InterviewPracticeView.swift` bản vui nhộn: `OwlMascotView` (cú vector Canvas 5 mood: happy/listening/thinking/speaking/cheering), thẻ câu hỏi pastel xoay vòng + huy hiệu cấp độ emoji + sao độ khó, `ConfettiView` (canvas) + `RewardChime` (chuông hợp âm tổng hợp bằng AVAudioEngine, tôn trọng sound/calm mode) khi bé ghi âm xong và ở màn Celebration.
- `Localizable.xcstrings`: thêm 44 key vi/en (cloud.*, premium.*, aichat.*, interview.*) → tổng **240 key**.

## 5. Danh sách việc CHỦ DỰ ÁN phải làm (blocker ngoài code) — phân loại theo tác động

**build-time** (cần để build lên thiết bị thật / archive; build và chạy trên simulator thì không cần):

1. **Apple Developer team** (paid) + set `DEVELOPMENT_TEAM` trong `ios/KidFocus/project.yml` (hiện để trống). Không cần `sudo xcode-select` nữa — trên máy dev chỉ cần gắn `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` vào mọi lệnh `xcodebuild`/`xcrun`/`simctl` (đã xác minh với Xcode 26.6; agent không được sudo).
2. **Bundle ID thật**: hiện dùng placeholder `com.kidfocusstudio.timer` — cần xác nhận và đăng ký trên developer.apple.com (kèm Push Notifications, App Groups cho widget, Background Modes nếu dùng về sau).

**chỉ ảnh hưởng tính năng** (app vẫn build/run; thiếu thì chỉ thiếu tính năng tương ứng ở I5/I6):

3. **Firebase console**: tạo **iOS app** trong project `kid-focus-app` hiện có, tải `GoogleService-Info.plist` về (chủ dự án quyết định có commit hay không), bật APNs (Auth Key), đăng ký App Check (DeviceCheck) cho iOS app, thêm iOS bundle ID vào Firebase Auth allowed apps.
4. **RevenueCat dashboard**: tạo **iOS public SDK key** (`appl_…`) và gắn product App Store Connect vào offering `default` (cùng entitlement `premium`).
5. **Quyết định chính sách**: có dùng on-device STT (`SFSpeechRecognizer`) hay tiếp tục dùng endpoint server cho chấm điểm phỏng vấn (I6).

**chỉ ảnh hưởng upload/phát hành** (không chặn build/test/tính năng):

6. **App Store Connect**: tạo app mới cho iOS, cấu hình product `kidfocus_premium:monthly`/`kidfocus_premium:annual` (khớp RevenueCat), privacy details + khai báo third-party SDK (Firebase, RevenueCat) nếu chọn **Kids Category**, TestFlight.
7. **Asset phát hành**: AppIcon + `Assets.xcassets` thật (I7), archive ký thật bằng team, upload TestFlight.
8. **Quyết định phát hành**: có hỗ trợ iPad không (đã khai báo đủ 4 orientation), có chọn Kids Category không.

**Đã gỡ khỏi blocker**: `sudo xcode-select` (không cần — dùng `DEVELOPER_DIR`); cài XcodeGen (đã có sẵn 2.49.0, không cài thêm gì). Quy ước dung lượng: trước mỗi build `df -h /`, nếu < 1.5 GiB thì dừng và báo; build app luôn dùng `-derivedDataPath ios/KidFocus/build/DerivedData`; cuối mỗi task xoá `ios/KidFocus/build/` và `ios/KidFocusCore/.build/` (đã `.gitignore`), không xoá cache/file nào khác.

---

## 6. Cấu trúc thư mục iOS (I1 + I2)

```
ios/
├── README.md                     # cách build/test/smoke (DEVELOPER_DIR, không cần sudo), blocker
├── .gitignore                    # .build/, KidFocus/KidFocus.xcodeproj/, KidFocus/build/
├── KidFocusCore/                 # Swift Package thuần (Foundation only) — build/test bằng swift CLI
│   ├── Package.swift             # tools 6.0, Swift 6 mode, platforms macOS 14 / iOS 17
│   ├── Sources/KidFocusCore/
│   │   ├── Core/                 # CalendarDate, ClockTime, DayOfWeek, SeededRandom, takeUtf16
│   │   ├── Models/               # TaskType, TaskCategory, TimerPhase/State/Settings, AppTheme, AgeBand,
│   │   │                         # ScheduledTask, FocusSession, FocusTimePolicy, EarlyFocusCompletion
│   │   ├── Schedule/             # DayCodec, ScheduleIds, ScheduleAnchors, SchedulePlan, ScheduleChange,
│   │   │                         # ScheduleAdvisor, ScheduleTimeline, ScheduleDraft(+Mapper), ScheduleJson, SchedulePlanJson
│   │   ├── Interview/            # InterviewQuestion(+Bank), InterviewScenario(+Codec), InterviewUiHelpers
│   │   └── Learning/             # (I2) LearningBridgeCodec: parse message bridge thuần + test
│   └── Tests/KidFocusCoreTests/  # 14 suite / 101 test (84 port từ app/src/test + 17 test bridge)
└── KidFocus/                     # app SwiftUI — I2 đã BUILD SUCCEEDED trên simulator
    ├── project.yml               # cấu hình XcodeGen (bundle id placeholder, team để trống)
    ├── Sources/KidFocus/         # KidFocusApp (home placeholder + NavigationStack),
    │                             # LearningHubView (back native, sheet "Sắp có"), LearningHubBridge, LearningNativeConfig
    └── Resources/                # Info.plist (micro vi, orientation iPad đủ 4, CFBundleExecutable),
                                  # Localizable.xcstrings (vi/en)
```
