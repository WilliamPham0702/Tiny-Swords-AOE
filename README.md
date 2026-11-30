# Tiny-Swords-AOE

Game RTS 2 phe kiểu Age of Empires, người xem tương tác qua TikTok LIVE.

## Quyết định đã chốt

- **Thể loại:** game 2 phe đấu nhau, người xem tham gia qua live TikTok.
- **Nền tảng:** bản web (HTML5 + TypeScript), chạy trên Safari iPad/iPhone và trình duyệt PC. Có thể cài vào màn hình chính (PWA).
- **Asset:** Tiny Swords trong `Resources/`. Phe 1 dùng Knights, phe 2 dùng Goblins (Update 010). Tileset và trang trí lấy từ Free Pack.
- **Tương tác:** chat và quà tặng có mặt ngay từ bản đầu.
- **Thời lượng trận:** 10 phút.
- **Số người xem mỗi phe:** không giới hạn.

## Kiến trúc đề xuất

- **Frontend:** game web (Phaser hoặc tương đương, TypeScript, Vite).
- **Backend nhỏ (Node.js):** đọc sự kiện chat và quà từ TikTok LIVE, đẩy sang game qua WebSocket. Trình duyệt không tự kết nối trực tiếp được. Thư viện đọc sự kiện cần kiểm tra lại độ ổn định và điều khoản trước khi dùng.

## Lộ trình

- **M0 – Nền tảng (3-5 ngày):** khung web, nạp asset, bản đồ có hai căn cứ. Thử chạy trên iPad thật.
- **M1 – Vòng chơi cơ bản (1-2 tuần):** thu thập tài nguyên, xây nhà, huấn luyện lính, lính tự tìm đường và đánh nhau. Chơi trọn một trận 10 phút không cần TikTok.
- **M2 – Tương tác chat (1 tuần):** người xem gõ lệnh để chọn phe và ra lệnh. Có giới hạn tần suất lệnh cho mỗi người xem.
- **M3 – Quà tặng (1 tuần):** ánh xạ quà TikTok thành tài nguyên hoặc lính. Đây là bước rủi ro nhất vì phụ thuộc thư viện và nền tảng.
- **M4 – Cân bằng và thử live:** chỉnh chỉ số hai phe, thử với tài khoản phụ hoặc bạn bè trước khi live công khai.

## Việc cần xác định thêm

- Cách stream từ iPad/iPhone (phát trực tiếp từ app hay qua thiết bị khác). Nên thử sớm vì ảnh hưởng đến bố cục màn hình.
- Cách ánh xạ quà thành lợi thế trong trận, tránh để một người xem chi phối cả trận.
