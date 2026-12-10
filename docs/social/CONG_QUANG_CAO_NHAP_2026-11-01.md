# Cổng quyết định quảng cáo 01/11 — nháp (cập nhật job sáng 31/10)

Trạng thái 4 điều kiện tại 31/10:

| | Điều kiện | Trạng thái 31/10 | Bằng chứng |
|---|---|---|---|
| a | WEB_FUNNEL đã deploy | CHƯA | /tu-duy/ thật (31/10) vẫn còn link /beta/ (F1); chưa có docs/tasks/WEB_FUNNEL_CODEX_REPORT.md (Codex chậm 8 ngày) |
| b | ≥1 video lô 2 xem TB ≥ 8s | CHƯA | Chưa xác nhận video thử lô 2. 31/10 Chrome vẫn đăng nhập TikTok Studio tài khoản khác (1 bài #nhabong 31/10, 46 view) — không phải @kidfocus.app |
| c | Người thử nghiệm mới tự nhiên < 3/tuần | CHƯA RÕ | Chưa đọc được Play Console |
| d | rc.7 có UX_FIX P0/P1 trên kênh thử nghiệm | CHƯA | Merge P2 + rc.7 chờ Duong duyệt từ 23/10 (8 ngày) |

Kết luận dự kiến: KHÔNG chạy quảng cáo 01/11; xét lại 08/11.
Ngoại lệ: nếu Duong chốt đề xuất 26/10 (bỏ (b), đích = trang thử nghiệm kín) thì điều kiện chặn còn (a) và (d) — cả hai chỉ cần Duong duyệt merge/deploy/rc.7 và thúc Codex.

Việc mở khoá nhanh nhất: Duong duyệt merge fix/ux-p2 + rc.7 → (d); thúc Codex WEB_FUNNEL → (a).

## Nháp báo cáo tuần 25/10–31/10 (để job 01/11 gửi)
- Code: không có nhánh mới xong. WEB_FUNNEL chưa báo (giao 23/10). Brief sẵn chờ: TUDUY_GAMIFY (26/10), TUDUY_NEW_TYPES (27/10).
- Web: 4 trang 200 cả tuần; lỗi F1 /beta/ vẫn trên web thật vì chưa deploy.
- TikTok KidFocus: ngừng phân phối từ 23/10; video thử lô 2 chưa xác nhận đã đăng. Lô 2 (10 video) vẫn giữ.
- Thử nghiệm kín: rc.7 chưa lên; chưa có số người thử nghiệm.
- Quyết định đang treo (lâu nhất 23/10): duyệt merge P2/rc.7; thu email iPhone; nút Lớp 2; hướng 12 tester (cá nhân/tổ chức, đổi test chéo); đường dẫn kidfocus-social.
- Đề xuất tuần tới: ưu tiên duy nhất là cổng 12 tester × 14 ngày — mỗi ngày trễ rc.7 là lùi 1 ngày mốc production.

Job 01/11 cập nhật bảng này bằng số liệu mới (nếu Duong gửi ảnh Umami/Play/TikTok) rồi gửi Duong.
