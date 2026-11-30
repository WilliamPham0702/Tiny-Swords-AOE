# Kế hoạch dự án Tiny-Swords-AOE

Tài liệu này là nguồn chính thức cho thiết kế và lộ trình. Khi bắt đầu phiên làm việc mới, đọc file này trước.

## 1. Mục tiêu

Game chiến thuật kiểu Age of Empires trên bản đồ lục địa, chơi tự động hoàn toàn. Người xem tương tác qua TikTok LIVE. Chạy trên iPad, iPhone và PC.

## 2. Quyết định nền tảng

- **Nền tảng:** bản web (HTML5 + TypeScript), chạy trên Safari iPad/iPhone và trình duyệt PC. Có thể cài vào màn hình chính (PWA).
- **Lý do chọn web thay vì IPA:** một bộ code chạy được cả ba thiết bị, không cần ký ứng dụng, cập nhật nhanh. Nếu bản web bị giật trên iPad khi nhiều đơn vị, cân nhắc chuyển sang native sau.
- **Engine:** Phaser 3.90, TypeScript, Vite (dựng ở M0). Chưa so sánh các engine khác; nếu iPad giật khi nhiều lính thì xem lại.
- **Bố cục màn hình:** dọc 9:16 (720x1280) để khớp khung TikTok LIVE. Bản ngang 16:9 vẫn xem được bằng `?layout=landscape`.
- **Backend nhỏ (Node.js):** nhận sự kiện từ TikTok LIVE (like, quà) và đẩy sang game qua WebSocket. Trình duyệt không tự kết nối trực tiếp. Thư viện đọc sự kiện TikTok cần kiểm tra độ ổn định và điều khoản trước khi dùng.

## 3. Cơ cấu một trận

- Mỗi trận có **5 nước**, tất cả tự chơi (AI).
- Game chọn ngẫu nhiên **1 nước** làm nước nhận tương tác của người xem. 4 nước còn lại chỉ do AI điều khiển.
- Thông số duy nhất khác nhau giữa các nước là **Tốc độ**. Mốc chuẩn là 100%, các nước lệch nhau 5%: **90%, 95%, 100%, 105%, 110%**. Mỗi trận, game gán ngẫu nhiên 5 mức này cho 5 nước.
- **Tốc độ** ảnh hưởng đến: tốc độ xây dựng, tốc độ thu thập tài nguyên, tốc độ xuất lính và tốc độ đánh.
- Hết trận, chuyển sang nước khác và **reset toàn bộ** (tài nguyên, lính, công trình, tốc độ). Lượt sau quay lại mức Tốc độ ngẫu nhiên.
- Thời lượng một trận: **10 phút**.
- Không giới hạn số người xem trong mỗi phe.

## 4. Tương tác của người xem

| Hành động | Chi phí | Hiệu quả |
|---|---|---|
| Like | Miễn phí | Tăng Tốc độ của nước được chọn, mỗi like +0,1%, tối đa +10% |
| Gói tài nguyên | Trả phí | Cộng 500 vàng, 500 gỗ, 500 thịt cho nước được chọn |
| Donate lính | Trả phí | Mua 10 đơn vị của một loại lính, mỗi loại có một gói riêng |

- **Gói tài nguyên:** chỉ cộng cho nước nhận donate, không cộng cho 4 nước còn lại.
- **Donate lính:** các loại có gói ban đầu là **Warrior, Archer, Lancer, Monk**. Các loại lính mới sẽ được thêm sau, mỗi loại có gói riêng.
- Các con số (0,1%, 500, 10 đơn vị) là giá trị khởi đầu để thử nghiệm, cần điều chỉnh sau khi chơi thử.
- Giá gói và bậc quà phải đối chiếu với bảng quà TikTok hiện hành trước khi triển khai.

## 5. Tài nguyên đã có trong repo

Hai file zip nằm trong thư mục `Resources/`. Khi dựng M0 cần giải nén, bỏ thư mục `__MACOSX` và file `.DS_Store`.

**Tiny Swords (Free Pack).zip**
- **Units:** 5 màu (Blue, Red, Yellow, Purple, Black). Mỗi màu có Pawn, Warrior, Lancer, Archer, Monk.
- **Buildings:** 5 màu. Mỗi màu có Archery, Barracks, Castle, House1-3, Monastery, Tower.
- **Terrain:** Tileset nhiều màu, Water Foam, Water Background, Shadow.
- **Decorations:** Bushes, Clouds, Rocks, Rocks in the Water, Rubber Duck.
- **Resources:** Gold (Gold Stones, Gold Resource), Meat (Meat Resource, Sheep), Wood (Trees, Wood Resource), Tools.
- **Particle FX:** Dust, Explosion, Fire, Water Splash.
- **UI:** Human Avatars, Buttons, Icons, Banners, Ribbons.

**Tiny Swords (Update 010).zip**
- **Factions Knights:** Archer, Pawn, Warrior; Buildings Tower, House, Castle.
- **Factions Goblins:** Barrel, TNT, Torch; Buildings Wood_Tower, Wood_House.
- **Resources:** Gold Mine, Sheep, Trees, bộ tài nguyên Gold/Meat/Wood (có trạng thái Idle và Spawn).
- **Terrain:** Ground (Flat, Elevation), Water, Foam, Rocks, Bridge.
- **Effects:** Explosion, Fire.
- **UI:** Banners, Buttons, Icons, Pointers, Ribbons.
- **Deco:** 18 mẫu trang trí.

**Ghi chú:**
- Free Pack có 5 màu, vừa khít với 5 nước. Mỗi nước có thể gắn một màu.
- Chưa có bản đồ châu Âu có biên giới thật trong asset. Cần tự dựng từ Tileset hoặc tìm nguồn hình dạng khác, và kiểm tra điều kiện sử dụng trước khi dùng.
- **License (đã kiểm tra sơ bộ trang itch.io của Pixel Frog, 30/11/2026):** được dùng trong game thương mại, được chỉnh sửa; **không được phân phối lại, bán lại hay đóng gói lại** asset, kể cả khi đã sửa. Vì repo đang chứa file zip gốc, cần **giữ repo ở chế độ private**. Live TikTok bằng game dùng asset này được coi là dùng trong game. Nên đọc lại nguyên văn trên trang itch.io trước khi kiếm tiền.

## 6. Lộ trình

- **M0 – Nền tảng:** khung web, giải nén và nạp asset, bản đồ lục địa có 5 nước. Thử chạy trên iPhone thật trước, rồi iPad.
  - Đã làm (nhánh `m0-foundation`): Vite + TypeScript + Phaser; script giải nén asset; bản đồ châu Âu theo dữ liệu thật Natural Earth chia 5 vùng (Tây, Bắc, Trung, Đông, Nam Âu), đảo nối bằng cầu có lâu đài và lính mẫu theo màu; bảng 5 nước với Tốc độ xáo ngẫu nhiên và nước của người xem; đồng hồ 10 phút; FPS và nút thả lính để đo tải; PWA; workflow GitHub Pages; 13 bài kiểm thử.
  - Thứ tự thiết bị (chốt 30/11/2026): **làm và thử trên iPhone trước**, iPhone ổn rồi mới tới iPad, cuối cùng là PC.
  - Còn lại: mở trên Safari iPhone, cài PWA vào màn hình chính, ghi FPS với 0, 300, 500 lính. Sau đó lặp lại trên iPad.
- **M1 – Vòng chơi tự động:** 5 nước tự thu thập, xây, xuất lính và đánh nhau với Tốc độ khác nhau. Reset giữa các ván.
- **M2 – Tương tác:** like, gói tài nguyên, donate lính, qua backend nhận sự kiện TikTok LIVE.
- **M3 – Cân bằng và thử live:** chỉnh số liệu, thử với tài khoản phụ trước khi live công khai.

## 7. Việc còn mở

1. Cách stream từ iPad và iPhone (phát trực tiếp từ app hay qua thiết bị khác). Nên thử sớm vì ảnh hưởng bố cục màn hình.
2. Thư viện đọc sự kiện TikTok LIVE nào, và có đủ ổn định không.
3. Bảng quà TikTok hiện hành để gán giá gói.
4. Số liệu cân bằng thật (0,1%, 500, 10 đơn vị, tần suất).
5. Bản đồ châu Âu: **đã chốt dùng dữ liệu thật** Natural Earth 1:50m (public domain). Script `scripts/build-europe-grid.mjs` chuyển đường biên sang lưới 46x59 ô (kinh độ -11 đến 35, vĩ độ 35 đến 71,5) và gom các nước thật thành 5 vùng: Tây (Bồ Đào Nha, Tây Ban Nha, Pháp, Benelux, Anh, Ireland), Bắc (Na Uy, Thụy Điển, Phần Lan, Đan Mạch), Trung (Đức, Ba Lan, Séc, Áo, Thụy Sĩ, Slovakia, Litva, Latvia), Đông (Nga phần phía tây, Belarus, Ukraine, Estonia, Moldova), Nam (Ý, Balkan, Hy Lạp, Hungary, Romania, Bulgaria, phần châu Âu của Thổ Nhĩ Kỳ). Diện tích: 277 / 322 / 217 / 325 / 189 ô. Đảo nhỏ hơn 6 ô bị bỏ; đảo còn lại nối vào đất liền bằng cầu (đang chờ chốt cách xử lý đảo). Chưa có Iceland.
6. Thời gian lính donate tồn tại và giới hạn số đơn vị tối đa mỗi trận (chưa quyết định).

## 8. Prompt để tiếp tục ở phiên khác

Dán nội dung dưới đây vào phiên chat mới:

> Tôi đang làm game Tiny-Swords-AOE, repo GitHub `WilliamPham0702/Tiny-Swords-AOE`, nhánh `update-game-plan`. Đọc file `docs/PLAN.md` trên nhánh này để nắm toàn bộ thiết kế, quyết định và việc còn mở. Trả lời bằng tiếng Việt. Khi cần làm rõ, dùng bảng câu hỏi bấm chọn và hỏi lại cho đến khi chốt. Khi được giao task, tự làm hết các bước rồi báo kết quả. Bắt đầu từ mục 7 "Việc còn mở" và M0 trong mục 6.
