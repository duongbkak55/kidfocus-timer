# WEB_FUNNEL — G2 review

## Review lại commit 61237c0 — PASS

Ngày 03/11/2026. Đã review diff `3e2b0e2..61237c0` và chạy độc lập `npm test` trên HEAD `61237c08256cd37e78922d4a6b0f29890ac914e6`: build TypeScript/Vite PASS, **59/59 test PASS trong một lượt**, không failure/cancelled/skipped (52 regression/allowlist + 7 funnel). Log reviewer: `/tmp/kft-funnel-g2-test.log`.

Lỗi P2 dưới đây đã được đóng: `inAppHelp` luôn ẩn khi nhận diện iOS, gồm iPhone + TikTok, FBAV và Instagram; `iosHelp`, nút Chơi tiếp `/tu-duy/` và `ios_visit{from:done}` đều được kiểm tra. Android TikTok vẫn có hướng dẫn Chrome/copy link. Đã xem đủ ba ảnh iPhone trong app mới, không còn hướng dẫn Chrome mâu thuẫn. `git diff --check 3e17516 61237c0` PASS. Không thấy lỗi chặn mới trong phạm vi sửa G2.

**G2 WEB_FUNNEL: PASS trên 61237c0.** Đây là chấp thuận review, chưa phải nghiệm thu G3 hay cho phép phát hành. G3 TikTok/Google Play, Safari thêm Màn hình chính và tiếp nhận sự kiện trên Umami thật còn chờ. Browser tests intercept request/stub tracker, không gửi production. Không merge/push/deploy/version.

## Review ban đầu — lưu lịch sử

Ngày 03/11/2026. Verdict: **CHANGES REQUESTED** — 1 lỗi P2 trong hướng dẫn cài. Chỉ review; không sửa implementation, commit, merge, push, deploy hoặc đổi version.

## Cần sửa

**P2 — iPhone mở từ TikTok/Facebook nhận hướng dẫn Chrome để cài Android.**

`web/cai-app/index.html:134` bật `inAppHelp` chỉ dựa vào dấu hiệu trình duyệt trong app, độc lập với nhánh iOS ở dòng 135–136. Với UA iPhone + TikTok, cả hai thẻ đều hiện: thẻ đầu nói “Mở bằng Chrome để cài được”, thẻ sau nói “Bản iPhone chưa có” và hướng dẫn Safari. Người dùng từ kênh TikTok trên iPhone nhận hai chỉ dẫn mâu thuẫn ngay đầu phễu.

Đã tái hiện bằng Chromium, viewport 390×844, UA `Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Mobile/15E148 TikTok`; kết quả `inAppVisible=true`, `iosVisible=true`. Ảnh tái hiện: `/tmp/kidfocus-review-ios-tiktok.png`.

Yêu cầu: ưu tiên hướng dẫn iOS khi đồng thời là trình duyệt trong app. Không hiển thị lời hứa mở Chrome để cài Android trên iOS; nếu cần hướng dẫn thoát trình duyệt trong app thì dùng lời dẫn Safari để chơi web/thêm Màn hình chính. Giữ hướng dẫn Chrome và copy link cho Android. Thêm ca UA iPhone + TikTok và iPhone + FBAV/Instagram; kiểm cả `ios_visit{from}`, nút Chơi tiếp và không có hướng dẫn Chrome để cài. Gửi commit sửa riêng để review lại.

## Đã kiểm chứng

- Đọc brief, toàn bộ diff `3e17516..3e2b0e2` và báo cáo bàn giao; xem đủ 6 ảnh 390×844.
- Chạy độc lập `npm test`: build TypeScript/Vite và **56/56 test PASS** (52 regression/allowlist + 4 funnel), không failure/skipped. Browser transport được intercept; không gửi production analytics.
- Không còn `/beta/` trong `web/dist/tu-duy`; `git diff --check 3e17516 3e2b0e2` PASS.
- Đọc XML kết quả Android đã có: **425 test, 0 failure/error/skipped**; lint **0 Error, 215 Warning, 1 Information**. Reviewer không chạy lại Gradle; assembleDebug PASS là bằng chứng từ báo cáo implementer.
- CTA/query, thuộc tính allowlist, cờ hoàn thành opt-in và native default phù hợp brief. Chưa thấy lỗi chặn khác trong phạm vi review này.

## Phạm vi còn chờ

G3 trên TikTok/Google Play và Safari thêm Màn hình chính cần thiết bị thật. Stub tracker chỉ xác nhận hợp đồng payload phía client; chưa xác nhận Umami server thật tiếp nhận sự kiện. AGE_TEMPLATES chưa thuộc review này; chờ commit/report riêng. Không dùng dữ liệu trẻ thật.
