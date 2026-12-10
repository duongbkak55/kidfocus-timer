# AGE_TEMPLATES — G2 review

Ngày 03/11/2026. **Verdict: PASS trên `31787dd`**, base `3e17516`, nhánh `feat/age-templates`. Bắt đầu review từ commit bàn giao `7411670`; khi chốt, HEAD đã được amend thành `31787dd`, chỉ xóa một dòng trắng thừa trong file ghi nhận ADB. Đã đối chiếu diff hai commit: production, test và resource giống hệt. Không tìm thấy lỗi chặn trong phạm vi review. Reviewer chỉ review và ghi báo cáo; không sửa implementation, commit, merge, push, deploy hoặc tăng version.

## Phạm vi đã đọc

Đọc toàn bộ diff production Android/web, các test mới, báo cáo triển khai và ba JSON tổng hợp Android; xem đủ tám ảnh web 320/390px. Đối chiếu repository/DAO, luồng tạo và chọn hồ sơ, điều hướng được bảo vệ bằng PIN, model task/routine và cách ghi kết quả phiên.

- Ba mẫu có cùng bảy giờ hằng ngày, gồm cuối tuần; năm routine tự tích không đồng hồ và hai task HOMEWORK/READING 10/15/20 phút, nghỉ 5 phút. Chọn mẫu không đổi ageBand hồ sơ.
- Preview và xác nhận trước khi ghi; có bỏ qua và lối vào từ Add/tạo hồ sơ. Màn mẫu Android được bảo vệ tại destination; nội dung không lộ khi parent session khóa. Web chỉ mở tính năng trong GuestStore.
- Kiểm trùng cùng hồ sơ, tên chuẩn hóa và giờ, bao gồm mục disabled/khác ngày. Android đọc lại trong Room transaction; web đọc lại storage trước apply/dismiss/undo và ghi cả nhóm trong một setItem.
- Hoàn tác giữ lịch trước đó, chỉ gỡ nhóm vừa thêm; apply thêm 0 mục giữ batch trước. Các guard bảo vệ edit, completion, session và day log; Android hủy alarm/notification sau khi gỡ. Batch chỉ ở bộ nhớ phiên, không tồn tại qua khởi động lại.
- Không có thay đổi Room schema, permission hoặc version trong diff.

## Kiểm chứng độc lập

- `npm test`: build TypeScript/Vite PASS, **60/60 test PASS trong một lượt**, không failure/cancelled/skipped. Gồm data và browser ở 320/390px, confirm/cancel/skip/reload, ba mẫu, apply lại/Undo, quota error/retry, hồ sơ mới và bảo vệ tab cũ. Request browser bị intercept, không dùng tài khoản hoặc dữ liệu trẻ thật. Log: `/tmp/kft-age-g2-test.log`.
- `./gradlew testDebugUnitTest --tests '*AgeTemplatesTest' --tests '*AgeTemplatesUiTest' --tests '*AgeTemplatePersistenceTest' --tests '*UxParentRoutesTest' assembleDebug lintDebug --max-workers=2`: **BUILD SUCCESSFUL**. Đọc XML của lượt reviewer: **23 test, 0 failure/error/skipped** (domain 2, UI 3, persistence 6, navigation 12). Assemble/lint PASS; XML lint: **0 Error, 215 Warning, 1 Information**. Log: `/tmp/kft-age-g2-android.log`.
- Reviewer không chạy lại toàn bộ 438 test Android. Bằng chứng implementer là full 436/438 rồi sửa hai fixture/matcher và rerun affected classes 18/18, sau resource cuối UI 3/3; không diễn đạt thành một lượt full suite 438/438.
- `git diff --check 3e17516 7411670` từng báo dòng trắng thừa tại `docs/reviews/age-templates-2026-11/adb-devices.txt:2`. HEAD `31787dd` đã xóa đúng dòng này; `git diff --check 3e17516 31787dd` PASS, không còn nit đó.

## Phần chưa nghiệm thu

G3 Android thật chưa có thiết bị/emulator; Robolectric API 28 và Chromium không thay thế G3. Giữ nguyên checklist máy thật trong báo cáo triển khai, gồm Home/Lịch, timer/nghỉ, PIN khi resume/back stack, Undo/hủy nhắc, đổi hồ sơ và offline. G2 PASS không cho phép tự phát hành; không merge/push/deploy/version.
