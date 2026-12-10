# Codex task: TUDUY_GAMIFY — chuỗi ngày, huy hiệu, mở khoá dạng (web trước)

Soạn: Claude, 26/10/2026 (job sáng), sau khi đọc shared/learning/www/tuduy/tuduy-ui.js + tuduy-core.js.
Nhánh: `feat/tuduy-gamify`, tách từ `feat/web-funnel` nếu đã có; nếu chưa thì từ main sau merge fix/ux-p2 (hoặc `fix/ux-p2` 3e17516).
Không push, không merge, không deploy. Claude review G2 → Duong duyệt deploy.
Ưu tiên: SAU WEB_FUNNEL. Nếu WEB_FUNNEL chưa xong, làm WEB_FUNNEL trước.

## 0. Mục tiêu
Bé quay lại web mỗi ngày (chuỗi ngày), có cái để khoe với bố mẹ (huy hiệu), có cái để mong (dạng mới mở khoá).
Mỗi lần đạt huy hiệu → nhắc nhẹ "Lưu tiến bộ & luyện mỗi ngày trong app" (dẫn /cai-app/). Chỉ trong gia đình:
KHÔNG bảng xếp hạng, KHÔNG chia sẻ công khai, KHÔNG chat, KHÔNG gửi dữ liệu của bé ra ngoài (ngoài sự kiện Umami ẩn danh).

## 1. Hiện trạng code (để bám đúng chỗ)
- Store: `tuduy-ui.js` → `store = { stats, review }`, khoá localStorage `options.storageKey` (web: `tuduy.web.v1`), cloud mode qua
  `options.onStoreChanged({stats, review})`, `applyStore(next)` chỉ nhận `{stats, review}` và GHI ĐÈ store → mọi trường mới sẽ mất khi đồng bộ.
- Sao theo dạng: `open()` tính `floor(right/4)` tối đa 3 ⭐, key `statKey(type, level)` (`l1:<type>` cho 4–5 tuổi).
- Kết thúc lượt: `next()` → `#tdDone`, `#tdDoneStars`, `#tdDoneText`, gọi `recordLearningResult`.
- Lỗi "?" lặp (level 1): `renderLevel1` với `l1Sequence` và `l1Neighbor` vẽ ô `?` trong hàng số VÀ thêm `answer()` (blankBox `?`) bên dưới → bé thấy 2 dấu "?".

## 2. Việc cần làm
### 2.1 Dữ liệu (tương thích ngược)
- Thêm `store.progress` (tuỳ chọn): `{ v:1, days:[ 'YYYY-MM-DD', ... ≤ 60 ngày gần nhất ], streak, best, badges:{ <id>: 'YYYY-MM-DD' }, unlocked:[type...] }`.
  Ngày tính theo giờ máy bé (local date), không dùng UTC.
- `save()`, `exportStore()`, `onStoreChanged` gửi thêm `progress`. `applyStore(next)`: vẫn chấp nhận object KHÔNG có `progress`
  (dữ liệu cũ / Android cũ); khi thiếu thì GIỮ progress hiện có, khi có thì gộp: `days` = hợp 2 tập, `badges` = hợp (giữ ngày sớm hơn),
  `unlocked` = hợp, `best` = max, `streak` tính lại từ `days`. Không bao giờ làm mất huy hiệu khi đồng bộ.
- Đọc docs/tasks/SYNC_V2_SPEC.md + cầu nối Android: nếu Android/Firestore lọc khoá lạ thì thêm `progress` vào schema; nếu phải đổi
  Android thì chỉ đổi tối thiểu và ghi rõ trong report (app nhận cùng engine sau).
### 2.2 Chuỗi ngày chơi
- Một ngày được tính khi hoàn thành ≥ 1 lượt (tới màn kết quả), không cần đúng hết.
- `streak` = số ngày liên tiếp tới hôm nay hoặc hôm qua (chưa chơi hôm nay vẫn giữ chuỗi tới hết ngày). Có "1 ngày nghỉ miễn phí"
  mỗi 7 ngày (bỏ 1 ngày không đứt chuỗi, tối đa 1 lần/7 ngày) — tránh làm bé buồn khi bố mẹ bận.
- Hiển thị: màn chọn dạng có chip nhỏ `🔥 3 ngày liền` (ẩn khi streak=0 với người mới); màn kết quả: `🔥 Chuỗi 3 ngày! Mai chơi tiếp nhé.`
  Không dùng câu doạ mất chuỗi.
### 2.3 Huy hiệu (≤ 12 cái, chữ ngắn, emoji, không cần ảnh mới)
- Theo dạng: đạt 3⭐ ở một dạng → huy hiệu dạng đó (`type:<key>`), hiện tên dạng + emoji của `TYPE_INFO`.
- Theo kệ (SHELVES): có ≥ 1⭐ ở mọi dạng hiển thị trong kệ → `shelf:<index>` ("Nhà quy luật", "Thợ đếm hình", "Vua phép tính", "Cao thủ ô số").
- Chuỗi: `streak:3`, `streak:7`, `streak:14`. Lượt hoàn hảo đầu tiên (đúng ngay lần đầu tất cả câu): `perfect:1`.
- Màn kết quả: khi có huy hiệu mới → thẻ "Huy hiệu mới: 🔢 Quy luật dãy số" + confetti; NGAY DƯỚI là 1 dòng
  "Lưu tiến bộ & luyện mỗi ngày trong app" (link `/cai-app/?<utm hiện tại>&from=badge`, `data-umami-event="install_click"`,
  `data-umami-event-pos="badge"`). Trong app Android (không phải web) KHÔNG hiện dòng này (dùng cờ `options.isWeb` hoặc tương đương).
- Nút "🏅 Huy hiệu (n)" ở màn chọn dạng → khung liệt kê đã có / chưa có (chưa có hiện mờ + điều kiện ngắn).
### 2.4 Mở khoá dạng mới khi đạt sao
- Mỗi band có bộ "mở sẵn" và bộ "mở khoá": 4–5 tuổi mở sẵn 8 dạng đầu của `LEVEL1_TYPES`, 5 dạng còn lại mở dần;
  band khác mở sẵn các dạng thuộc `TYPES` + `PHASE2_TYPES`, khoá `PHASE2B_TYPES` (trừ `latin`, `numberLine` mở sẵn).
- Quy tắc: tổng ⭐ (tổng các dạng trong band) mỗi khi tăng thêm 3 → mở 1 dạng tiếp theo (thứ tự cố định trong 1 mảng hằng, dễ chỉnh).
- Thẻ khoá vẫn hiện trên màn chọn: `🔒 Còn 2⭐ nữa`; bấm vào → rung nhẹ + câu "Con kiếm thêm 2⭐ để mở nhé" (không mở được).
- "Trộn các dạng" chỉ lấy dạng đã mở. Người dùng cũ đã có stats ở dạng bị khoá → coi là đã mở (không được khoá lại thứ bé đã chơi).
- Nếu URL có tham số chọn dạng (vd từ video) → dạng đó luôn mở cho lượt ấy.
- Màn kết quả khi vừa mở khoá: `🔓 Mở khoá: ✨ Ô vuông kì diệu`.
### 2.5 Sửa dấu "?" lặp ở level 1
- `l1Sequence`: ô trống nằm NGAY trong hàng số (blankBox tại vị trí null), bỏ `answer()` bên dưới.
- `l1Neighbor`: tương tự, blankBox thay cho `?` trong hàng, bỏ `answer()`. Rà các kind level-1 khác: mỗi câu đúng 1 chỗ "?" hiển thị.
### 2.6 Đo (Umami, không thêm thư viện)
- `badge_earned` {id, band}, `type_unlocked` {type, band}, `streak_day` {n, band} (gửi khi ngày mới được tính).
- `install_click` pos=`badge` như trên.

## 3. Giữ nguyên / ràng buộc
- Engine tuduy-core.js không đổi logic sinh câu. Thay đổi chủ yếu ở tuduy-ui.js + web/tu-duy + CSS.
- Không thêm thư viện/bên thứ ba, không cookie mới. Chữ cho phụ huynh/bé: không dùng "thi/kiểm tra/đề", không hứa kết quả học tập.
- Giao diện 360–390px: chip chuỗi + nút huy hiệu không đẩy nút "Trộn các dạng" xuống dưới ~450px (giữ cam kết WEB_FUNNEL).
- Tất cả test hiện có (≥ 425 Android + web theo nhánh gốc) xanh.

## 4. Test (thêm mới)
- Đơn vị (Node): tính streak (liên tiếp, nghỉ 1 ngày trong 7, nghỉ 2 ngày → đứt, đổi tháng/năm, chơi 2 lượt 1 ngày → +1).
- Gộp progress trong `applyStore`: thiếu progress → giữ cũ; hợp days/badges/unlocked; không mất huy hiệu.
- Mở khoá: tổng ⭐ 0/3/6 → số dạng mở đúng; người cũ có stats ở dạng khoá → vẫn mở; Mix không chứa dạng khoá.
- Huy hiệu: đạt 3⭐ dạng → `type:<key>` 1 lần duy nhất; lượt hoàn hảo → `perfect:1`.
- Level 1: render `l1Sequence`/`l1Neighbor` có đúng 1 phần tử chứa "?".
- Headless web 390×844: chơi xong 1 lượt → chip `🔥 1 ngày`; giả lập đạt huy hiệu → thẻ huy hiệu + link `/cai-app/...from=badge`
  có utm; chặn `/api/send` kiểm `badge_earned`, `install_click{pos:badge}`.
- Ảnh 390×844 lưu docs/tasks/tuduy-gamify-screenshots/: màn chọn (người mới / có chuỗi + thẻ khoá), màn kết quả có huy hiệu,
  khung huy hiệu, câu dãy số level 1 sau sửa.

## 5. Bàn giao
- `docs/tasks/TUDUY_GAMIFY_CODEX_REPORT.md`: commit, danh sách file, số test, ảnh, quyết định đã chọn (bộ mở sẵn/thứ tự mở khoá,
  có đụng Android/sync không), việc còn lại. Claude review G2 sau đó.
