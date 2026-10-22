# KidFocus — Một luồng Hoạt động và Điều chỉnh lịch

- Branch: `feat/unified-activities`, base `main 69ce1a5`.
- Worktree: `KidFocusTimer-activities`; không thay đổi working tree gốc đang dirty hoặc `.omc`.
- Phạm vi: Android và web; triển khai cục bộ, chưa push/merge/deploy/phát hành/cài lên Pixel.

## Luồng sử dụng

- **Lịch → Điều chỉnh lịch** là điểm quản lý chính. Android kiểm PIN tại destination, kể cả các route editor được mở trực tiếp. Cài đặt chỉ dẫn người dùng sang Lịch.
- Danh sách chung gồm mọi hoạt động đã lưu, theo giờ; không yêu cầu phụ huynh phân biệt task và routine. Một nút **+ Thêm hoạt động**; mẫu có sẵn vẫn nằm trong trình chọn gợi ý.
- Android có lối vào **Góp ý AI và áp dụng dần** và **Thực tế/So sánh** ngay trong Điều chỉnh lịch. Web giữ phạm vi AI/PIN của bản web hiện tại: không bổ sung backend AI hoặc cơ chế PIN web trong thay đổi này.
- Tạo mới: lặp hằng tuần hoặc một phiên/ghi xong chỉ hôm nay. Tuỳ chọn **Có dùng đồng hồ**. Một lần hôm nay không tạo lịch cho tuần sau; không phải kế hoạch riêng cho một tuần hay lưu hẹn một hoạt động phát sinh chưa làm vào tương lai.
- Hôm nay và lịch ngày dùng cùng khái niệm: có đồng hồ thì Bắt đầu; có thể **Hoàn thành** trực tiếp hoặc **Bỏ qua hôm nay → Hoàn tác**. Không ép thứ tự thực hiện. Mục không có đồng hồ không tự mở Focus; tab chọn Focus vẫn có thể chủ động chọn nó và thời lượng cho phiên.
- Hoàn thành trực tiếp ghi thực tế và xuất hiện trong Đã xong, không bịa phút tập trung. Web bổ sung **Xong sớm** có xác nhận và giữ liên kết hoạt động.
- Chọn lại mục đang chạy quay về timer. Android bổ sung xác nhận khi đổi sang mục khác: lưu dừng sớm trước khi mở lượt mới; huỷ giữ nguyên phiên. Web giữ regression tests cho cùng chính sách.

## Dữ liệu cũ và trùng mục

- Không đổi Room schema (giữ v8 từ main), manifest, permission, Cloud Functions hay `shared/sync`.
- Adapter UI giữ nguyên ID và collection. Task và routine legacy cùng ID vẫn là hai namespace khác nhau. ID âm chỉ dùng nội bộ timeline để phân biệt; không ghi ID âm xuống DB, cloud hoặc timer.
- Hoạt động có đồng hồ đã là task vẫn giữ nguyên khi sửa. Tắt đồng hồ tạo routine không timer và tắt task cũ **trong một transaction** (Room/Firestore; Guest dùng một lần persist). Lỗi không được để lại nửa chuyển đổi. Task cũ và toàn bộ lịch sử vẫn còn. Với routine cũ, bật/tắt đồng hồ chỉ sửa `linkedTimerMinutes`, giữ ID.
- Đề nghị gộp chỉ khi tên chuẩn hoá, hồ sơ, giờ, toàn bộ ngày lặp và thời lượng tương thích. Phụ huynh xác nhận rồi tắt routine trùng, giữ task có đồng hồ; không xoá hay viết lại lịch sử/ID cũ. Có thể bật lại mục đã tắt. Các mục khác ngày/giờ hoặc khác thời lượng không tự gộp.
- Skip dùng dayLog hiện có, đúng hồ sơ/ngày; category ROUTINE phân biệt ID routine với ID task cũ. Comparison không coi skip của routine là skip task có cùng ID. Receiver đọc bản ghi hiện tại, chặn nhắc cho mục đã tắt/gộp/xong/bỏ qua và vẫn lên lịch lần kế tiếp.
- Trình sửa chờ mục cũ tải xong, tránh lưu nhầm thành mục mới khi flow ban đầu còn rỗng.

## Kiểm tra

Lượt kiểm tra cuối đã hoàn tất. Version giữ nguyên `8 / 1.0.0-rc.6`, compile/target SDK 36.

| Lệnh | Kết quả |
|---|---|
| `JAVA_HOME=<JDK17> ./gradlew testDebugUnitTest assembleDebug lintDebug` | 405/405 PASS; assembleDebug + lintDebug PASS (có warnings) |
| `npm --prefix web test` | 41/41 PASS, gồm build TypeScript/Vite và Playwright offline |
| `git diff --check` | PASS |

So với base: thêm 18 test Android và 11 test web; tổng 405 Android + 41 web, không skip. Test bổ sung bao phủ adapter, Sunday/Saturday, legacy ID collision, phạm vi hồ sơ/ngày, tiêu chí trùng, giữ dữ liệu/lịch sử khi đổi timer, rollback khi storage lỗi, chặn hồ sơ đổi giữa chừng, confirmation gộp, mục không timer, phiên đang chạy, PIN từ lịch trẻ, hoàn thành không tăng phút Focus; web có test giao diện 320/390/1280, skip/undo, đổi timer giữ ID, chọn routine từ Focus, Xong sớm, chỉ hôm nay và bàn phím modal.

- Dữ liệu kiểm thử hoàn toàn tổng hợp; Playwright chặn mọi request ra ngoài localhost. Không gọi production/OpenRouter, không đăng nhập hoặc dùng dữ liệu trẻ thật.
- Các assertion cũ chỉ cập nhật selector có chủ đích: nút `+ Hoạt động` → `+ Thêm hoạt động`, chọn đúng nút Focus khi một thẻ nay có thêm Hoàn thành/Bỏ qua. Không sửa các test tư duy cũ; không nới assertion chức năng.
- Chưa chạy G3 Android trên máy thật hoặc kiểm đồng bộ hai thiết bị cho thay đổi này. Pixel 9 được ADB nhận ra nhưng chưa cài/thao tác dữ liệu trên máy.

## Ảnh web

Ảnh dùng GuestStore tổng hợp, trước/sau xác nhận gộp trong cùng test; không có tài khoản thật.

| Kích thước | Điều chỉnh lịch | Hôm nay sau gộp + bỏ qua |
|---|---|---|
| 320 × 844 | [Quản lý](activities-2026-10-23/activities-manage-320.png) | [Hôm nay](activities-2026-10-23/activities-today-320.png) |
| 390 × 844 | [Quản lý](activities-2026-10-23/activities-manage-390.png) | [Hôm nay](activities-2026-10-23/activities-today-390.png) |
| 1280 × 844 | [Quản lý](activities-2026-10-23/activities-manage-1280.png) | [Hôm nay](activities-2026-10-23/activities-today-1280.png) |

Ảnh full-page giữ viewport kiểm thử nêu trên. Có assertion không tràn ngang; lịch tuần điện thoại cuộn bên trong khung.

## Checklist G2/G3 trước phát hành

- [ ] Claude G2: adapter/transaction/namespace skip và các đường PIN.
- [ ] Pixel: Lịch → Điều chỉnh lịch → PIN; quay về trẻ phải khoá lại quyền sửa.
- [ ] Pixel: luyện đàn có timer và đánh răng không timer; hoàn thành/skip/undo; Đã xong không cộng giờ Focus cho thao tác tick.
- [ ] Pixel: quay lại phiên, đổi mục có xác nhận, Xong sớm; kiểm dừng sớm vẫn lưu.
- [ ] Pixel + web: chuyển task sang không timer; kiểm thiết bị còn lại, thông báo cũ bị tắt, lịch sử còn nguyên.
- [ ] Xác nhận gộp cặp trùng có lịch sử; các bản ghi cũ vẫn xem được, mục tắt có thể bật lại. Trạng thái/lịch sử cũ không được viết lại thành ID của mục giữ lại.
- [ ] Chỉ sau review và duyệt mới merge/push/deploy hosting hoặc phát hành APK/AAB.
