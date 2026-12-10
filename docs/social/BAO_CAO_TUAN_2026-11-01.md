# Báo cáo tuần 25/10–31/10 + Cổng quyết định quảng cáo 01/11

## Kết luận cổng: KHÔNG chạy quảng cáo. Xét lại 08/11.

| | Điều kiện | 01/11 | Bằng chứng |
|---|---|---|---|
| a | WEB_FUNNEL đã deploy | CHƯA | /tu-duy/ thật 01/11 vẫn có href="/beta/" (F1); chưa có docs/tasks/WEB_FUNNEL_CODEX_REPORT.md (giao 23/10, chậm 9 ngày) |
| b | ≥1 video lô 2 xem TB ≥ 8s | CHƯA | Video thử lô 2 chưa xác nhận. Chrome 01/11 vẫn đăng nhập TikTok Studio tài khoản Nhà Bông (2 bài: 31/10 582 view, 01/11 0 view) — không phải @kidfocus.app |
| c | Người thử nghiệm mới tự nhiên < 3/tuần | CHƯA RÕ | Không đọc được Play Console |
| d | rc.7 có UX_FIX P0/P1 trên kênh thử nghiệm | CHƯA | Merge fix/ux-p2 + rc.7 chờ Duong duyệt từ 23/10 |

Nếu Duong chốt đề xuất 26/10 (bỏ b, đích = trang thử nghiệm kín): còn chặn a + d, cả hai chỉ cần Duong duyệt + thúc Codex.

## Tuần qua
- Code: không nhánh mới nào xong. Brief sẵn chờ Codex: WEB_FUNNEL (23/10), TUDUY_GAMIFY (26/10), TUDUY_NEW_TYPES (27/10).
- Web: /tu-duy/, /tu-duy/?band=4-5, /app/, /cai-app/ đều 200 cả tuần; F1 vẫn còn vì chưa deploy.
- TikTok KidFocus: ngừng phân phối từ 23/10; lô 2 (10 video) vẫn giữ, video thử chưa xác nhận.
- Thử nghiệm kín: rc.7 chưa lên; chưa có số người thử nghiệm.
- Ghi chú: kênh Nhà Bông 31/10 đạt 582 view/20 like — cho thấy tài khoản mới/nội dung khác vẫn được phân phối; củng cố giả thuyết kênh KidFocus bị hạ do đăng dày cùng khuôn.

## Quyết định đang treo
1. Duyệt merge fix/ux-p2 + push + deploy + rc.7 (từ 23/10) — chặn mốc 12 tester.
2. Hướng 12 tester: tài khoản Play cá nhân hay tổ chức; đồng ý đổi test chéo người lạ.
3. Video thử lô 2 (v04) + đăng nhập lại @kidfocus.app trên Chrome.
4. Thu email iPhone; nút Lớp 2; đường dẫn kidfocus-social.

## Tuần tới (02–08/11)
- Ưu tiên duy nhất: rc.7 lên thử nghiệm kín + bắt đầu đếm 14 ngày. Nếu bắt đầu 03/11 với đủ 12 người → sớm nhất 17/11 nộp production (đã trễ mốc 16/11).
- 04/11 Claude làm lô video 3; 06/11 lịch FB 17/11–16/12; 08/11 xét lại cổng quảng cáo.
