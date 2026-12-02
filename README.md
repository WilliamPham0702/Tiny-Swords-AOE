# Tiny-Swords-AOE

Game chiến thuật kiểu Age of Empires cho iOS (Swift + SpriteKit, thư mục `ios/`). **Trạng thái hiện tại và luật game: xem [`docs/STATUS.md`](docs/STATUS.md).**

> Phần dưới mô tả bản web cũ (Phaser, thời TikTok LIVE), giữ lại để tham khảo. Hướng TikTok LIVE đã bỏ.

## Cơ cấu một trận

- Mỗi trận bốc ngẫu nhiên **5 trong 15 nước** châu Âu, chơi tự động hoàn toàn: 5 phút chuẩn bị rồi lần lượt đánh nhau tới khi còn 1 nước.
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

## Chạy thử (M0)

Cần Node.js 22 trở lên.

```bash
npm install
npm run dev        # tự giải nén asset rồi mở server tại http://localhost:5173
npm test           # kiểm thử bản đồ và thiết lập trận
npm run build      # build bản web vào dist/
```

- `npm run dev` tự giải nén `Resources/*.zip` vào `public/assets/` (bỏ `__MACOSX`, `.DS_Store`). Chạy lại thủ công: `npm run assets -- --force`.
- **Thử trên iPhone (ưu tiên) hoặc iPad qua Wi-Fi:** máy tính và điện thoại cùng mạng, chạy `npm run dev`, mở địa chỉ `Network: http://192.168.x.x:5173` mà terminal in ra bằng Safari.
- **Thử qua GitHub Pages:** bật Settings > Pages > Source: GitHub Actions. Mỗi lần push lên nhánh `update-game-plan`, workflow `pages.yml` build và đăng lên `https://<user>.github.io/Tiny-Swords-AOE/`.
- **Cài lên màn hình chính:** trong Safari bấm Chia sẻ > Thêm vào MH chính, game mở toàn màn hình.

Tham số URL để thử:

| Tham số | Ý nghĩa |
|---|---|
| `?stress=300` | Thả 300 lính chạy ngẫu nhiên để đo FPS |
| `?layout=landscape` | Xem bố cục ngang 16:9 (mặc định dọc 9:16) |

Nút dưới màn hình: **Ván mới** (bốc 5 nước, xáo Tốc độ, đổi nước người xem), **Toàn cảnh**, **+100 lính**, **Xóa lính**. Chạm thẻ nước ở trên để camera lướt tới nước đó; kéo để xem chỗ khác. Dòng trên cùng của thanh dưới hiện FPS, số lính thử, WebGL/Canvas và kích thước màn hình.

## Cấu trúc code

| Đường dẫn | Nội dung |
|---|---|
| `src/map/europe.ts` | Đọc lưới bản đồ, danh sách nước chơi được, thủ đô, hàm tra địa hình |
| `src/data/europe-grid.json` | Lưới châu Âu toàn cảnh (127x145 ô, mỗi ô 1/4 độ) |
| `scripts/build-europe-grid.mjs` | Dựng lại lưới toàn cảnh (biên giới, sông, hồ): `node scripts/build-europe-grid.mjs` (cần mạng) |
| `src/map/local.ts`, `src/data/local-maps.json` | Bản đồ riêng phóng to của 15 nước (24x32 ô, mỗi ô khoảng 5 km quanh thủ đô) |
| `scripts/build_local_maps.py` | Dựng lại bản đồ riêng: `python3 scripts/build_local_maps.py` (cần `pip install rasterio numpy pillow` và mạng) |
| `src/scenes/LocalView.ts` | Vẽ bản đồ riêng: thành, nhà, công trình, rừng, mỏ, cừu, người dân đi chặt gỗ |
| `src/scenes/terrain.ts` | Vẽ mặt đất theo lưới (dùng chung cho toàn cảnh và bản đồ riêng) |
| `src/game/config.ts` | Thông số trận (Tốc độ, thời lượng, gói donate, màu 5 nước) |
| `src/game/match.ts` | Xáo Tốc độ, chọn nước người xem |
| `src/game/flow.ts` | Diễn biến trận: chuẩn bị, lần lượt từng lượt đánh, thắng thua, tăng tốc 20 lần |
| `src/game/director.ts` | Camera tự động: bám nước người xem, lâu lâu lướt sang nước khác |
| `src/assets.ts` | Danh sách asset và animation |
| `src/scenes/` | Boot (nạp asset), Map (bản đồ), UI (bảng 5 nước, FPS, nút) |
| `scripts/extract-assets.mjs` | Giải nén asset |
| `tests/` | Kiểm thử Vitest |

## Nguồn dữ liệu bản đồ (cần ghi công khi phát hành)

- Biên giới, sông, hồ: [Natural Earth](https://www.naturalearthdata.com) 1:10m, public domain.
- Rừng, đồng cỏ, cây bụi, đất trống, mặt nước: © ESA WorldCover project 2021 / Contains modified Copernicus Sentinel data (2021) processed by ESA WorldCover consortium. Giấy phép [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/): **bắt buộc ghi dòng này trong game hoặc trang giới thiệu khi phát hành**.
- Độ cao (núi, đồi): [AWS Terrain Tiles](https://registry.opendata.aws/terrain-tiles/) (SRTM, GMTED, ETOPO1 và các nguồn khác, xem trang đó để ghi công đầy đủ).

## Lộ trình

- **M0 – Nền tảng:** khung web, nạp asset Tiny Swords, bản đồ lục địa có 5 nước.
- **M1 – Vòng chơi tự động:** 5 nước tự thu thập, xây, xuất lính và đánh nhau, có Tốc độ khác nhau.
- **M2 – Tương tác:** like, gói tài nguyên, donate lính qua backend nhận sự kiện TikTok LIVE.
- **M3 – Cân bằng và thử live:** chỉnh số liệu, thử với tài khoản phụ trước khi live công khai.
