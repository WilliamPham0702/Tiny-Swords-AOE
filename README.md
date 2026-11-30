# Tiny-Swords-AOE

Game chiến thuật kiểu Age of Empires trên bản đồ lục địa, người xem tương tác qua TikTok LIVE.

## Cơ cấu một trận

- Mỗi trận có **5 nước**, chơi tự động hoàn toàn.
- Game chọn ngẫu nhiên **1 nước** làm nước nhận donate. 4 nước còn lại do AI điều khiển.
- Thông số duy nhất khác nhau giữa các nước là **Tốc độ**. Mốc chuẩn là 100%, các nước lệch nhau 5%: 90%, 95%, 100%, 105%, 110%. Mỗi trận game gán ngẫu nhiên 5 mức này cho 5 nước.
- **Tốc độ** ảnh hưởng đến: tốc độ xây dựng, tốc độ thu thập tài nguyên, tốc độ xuất lính và tốc độ đánh.
- Hết trận, chuyển sang nước khác và reset toàn bộ (tài nguyên, lính, công trình, tốc độ).

## Tương tác của người xem

| Hành động | Chi phí | Hiệu quả |
|---|---|---|
| Like | Miễn phí | Tăng Tốc độ của nước được chọn, mỗi like +0,1%, tối đa +10% |
| Gói tài nguyên | Trả phí | Cộng 500 vàng, 500 gỗ, 500 thịt cho nước được chọn |
| Donate lính | Trả phí | Mua 10 đơn vị của một loại lính, mỗi loại có một gói riêng |

**Các loại lính có gói donate:** Warrior, Archer, Lancer, Monk. Các loại lính mới sẽ được thêm vào sau, mỗi loại sẽ có gói riêng.

## Ghi chú

- Các số trên là con số khởi đầu để thử nghiệm, sẽ điều chỉnh sau khi chơi thử.
- Giá gói và bậc quà phải đối chiếu với bảng quà TikTok hiện hành trước khi triển khai.
- Gói tài nguyên và donate lính chỉ áp dụng cho nước được chọn.

## Lộ trình

- **M0 – Nền tảng:** khung web, nạp asset Tiny Swords, bản đồ lục địa có 5 nước.
- **M1 – Vòng chơi tự động:** 5 nước tự thu thập, xây, xuất lính và đánh nhau, có Tốc độ khác nhau.
- **M2 – Tương tác:** like, gói tài nguyên, donate lính qua backend nhận sự kiện TikTok LIVE.
- **M3 – Cân bằng và thử live:** chỉnh số liệu, thử với tài khoản phụ trước khi live công khai.
