# Codex task: WEB_FUNNEL — phễu web /tu-duy/ → /cai-app/

Soạn: Claude, 23/10/2026, sau khi đi thử phễu thật trên kidfocus.web.app như người lạ (390×844, Chromium, link
`/tu-duy/?band=4-5&utm_source=tiktok&utm_medium=bio`).
Nhánh: `feat/web-funnel`, tách từ main SAU KHI fix/ux-p2 đã merge; nếu chưa merge thì tách từ `fix/ux-p2` (3e17516).
Không push, không merge, không deploy. Claude review G2 rồi Duong duyệt deploy.

## 0. Hiện trạng đo được (23/10)
- /tu-duy/, /tu-duy/?band=4-5, /app/, /cai-app/, /beta/ đều 200.
- Sự kiện Umami trong 1 lượt chơi: `band_45` → pageview (có utm) → `tuduy_start` → `tuduy_done`. Tốt.
- `install_click` gắn ở 4 chỗ: nút "Cài app" trên thanh trên, nút "Cài app trên Android" trong hero, nút cuối lượt, link ở footer.
  Không phân biệt được bấm từ đâu → không đo được install_click/tuduy_done đúng nghĩa (mục tiêu ≥ 10%).

## 1. Lỗi/điểm nghẽn tìm thấy (ưu tiên giảm dần)
F1 (P1) Nút chính màn kết thúc "Tải KidFocus để luyện tiếp mỗi ngày" trỏ `/beta/` (trang cũ), mọi chỗ khác trỏ `/cai-app/`.
    Người vừa chơi xong — người nóng nhất — đi vào trang khác hướng dẫn chuẩn.
F2 (P1) Hai nút "Cài app" nằm trên cùng, trước khi bé chơi câu nào. Phụ huynh từ video vào để cho bé chơi thử; mời cài
    ngay đầu trang làm loãng nút chính "Trộn các dạng" (đang ở y≈570px, chỉ vừa lọt màn hình 844).
F3 (P2) Dòng "Chơi thử trên thiết bị này. Đăng nhập tại /app/ để đồng bộ." — người lạ không hiểu "/app/" và "đồng bộ";
    nút "← Về KidFocus" trên cùng dẫn sang /app/ (web app có đăng nhập), dễ làm rơi người mới khỏi phễu.
F4 (P2) Người dùng iPhone: bấm cài → /cai-app/ → "iPhone/iPad chưa cài được app" → ngõ cụt. Không biết có bao nhiêu người.
F5 (P2) Mở từ TikTok/Facebook (trình duyệt trong app) thì link Google Play thử nghiệm hay hỏng; /cai-app/ chỉ giải thích ở
    phần "Gặp lỗi?" cuối trang.
F6 (P3) Màn kết thúc chỉ có 1 nút mời cài; không nhắc lợi ích cụ thể theo lượt vừa chơi.

## 2. Việc cần làm
1. F1: `#webInstall` → `/cai-app/` (giữ nguyên query utm hiện tại của trang, nối thêm `&from=done`). Xoá mọi link `/beta/`
   còn lại trong web/tu-duy. Không xoá trang /beta/ (để link cũ còn sống).
2. Đo theo vị trí: giữ tên sự kiện `install_click` nhưng thêm thuộc tính Umami `data-umami-event-pos` =
   `top` | `hero` | `done` | `footer`. Thêm `band` (45|56|l1) vào sự kiện `tuduy_start`, `tuduy_done`, `install_click`.
   Trên /cai-app/: thêm sự kiện `play_join_click` (nút nhóm), `play_tester_click` (nút Trở thành người thử nghiệm),
   `play_store_click` (mở Play) kèm `from` lấy từ query — để thấy người rơi ở bước nào trong 3 bước.
3. F2: trước khi bé xong lượt đầu tiên: ẩn nút "Cài app" trong hero, thanh trên chỉ giữ chữ nhỏ "Cài app" (không nổi màu cam).
   Sau khi có `tuduy_done` (lưu cờ trong `tuduy.web.v1`), hiện lại như cũ. Hero gọn lại để nút "Trộn các dạng" nằm trong
   ~450px đầu ở 390×844.
4. F3: bỏ dòng "/app/ để đồng bộ" khỏi màn chọn dạng; chuyển thành link nhỏ ở footer "Đã có tài khoản? Mở web app".
   Nút "← Về KidFocus" → đổi thành "Giới thiệu" trỏ /cai-app/ hoặc bỏ hẳn (chọn cách ít chữ hơn, ghi lý do trong report).
5. F5: phát hiện trình duyệt trong app (UA chứa `FBAN|FBAV|Instagram|musical_ly|TikTok|BytedanceWebview|Zalo`) trên
   /cai-app/: hiện thẻ trên cùng "Mở bằng Chrome để cài được" + nút sao chép link. Android Chrome thì không hiện.
6. F4 (CHỜ DUONG QUYẾT): mặc định KHÔNG thu email. Trên /cai-app/ với iPhone/iPad (UA), thay câu ngõ cụt bằng:
   "Bản iPhone chưa có. Bé vẫn chơi được trên web mỗi ngày — thêm trang này vào Màn hình chính" + nút "Chơi tiếp" về
   /tu-duy/ + sự kiện `ios_visit`. Nếu Duong đồng ý thu email thì làm thêm ở nhánh khác, không làm ở đây.
7. F6: màn kết thúc thêm 1 dòng theo kết quả: đúng ≥4/5 → "Con làm tốt! Trong app, con mở được dạng khó hơn và có lịch luyện
   mỗi ngày."; ít hơn → "Trong app, con làm lại đúng những câu chưa đúng hôm nay." Không hứa kết quả, không dùng
   "thi/kiểm tra/đề".

## 3. Giữ nguyên
- Engine/UI dùng chung shared/learning/www/tuduy/* không sửa (trừ hook nhỏ tương thích ngược nếu bắt buộc).
- Không thêm script/bên thứ ba mới ngoài Umami đang có; không cookie; không gửi dữ liệu của bé.
- Tất cả test hiện có (425 Android + 51 web theo P2) phải xanh.

## 4. Test
- Không còn chuỗi `/beta/` trong dist/tu-duy.
- Headless: chơi hết 5 câu → `#webInstall` href bắt đầu `/cai-app/` và mang utm + `from=done`.
- Sự kiện: chặn `/api/send`, kiểm đủ `tuduy_start{band}`, `tuduy_done{band}`, `install_click{pos,band}`.
- Trước lượt đầu: nút hero cài app ẩn; sau `tuduy_done` + tải lại trang: hiện.
- /cai-app/ với UA TikTok → có thẻ "Mở bằng Chrome"; UA iPhone Safari → có khối iPhone + nút Chơi tiếp; UA Android Chrome → không có cả hai.
- Ảnh 390×844: đầu trang /tu-duy/ trước & sau lượt đầu, màn kết thúc, /cai-app/ 3 UA.

## 5. Bàn giao
Code trên feat/web-funnel + docs/tasks/WEB_FUNNEL_CODEX_REPORT.md (commit, danh sách thay đổi, số test, ảnh).
