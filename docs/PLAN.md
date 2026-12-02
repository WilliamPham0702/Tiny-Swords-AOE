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

- Bản đồ có **15 nước lớn chơi được** (chốt 30/11/2026): Pháp, Tây Ban Nha, Anh, Đức, Ý, Ba Lan, Thụy Điển, Ukraina, Romania, Hy Lạp, Na Uy, Phần Lan, Belarus, Bulgaria, Hungary. Các nước châu Âu khác là đất trung lập. Nước lớn hay nhỏ chỉ khác tên, vì nước nào cũng hiện trọn một màn hình điện thoại.
- Mỗi trận **bốc ngẫu nhiên 5 nước** trong 15 nước, tất cả tự chơi (AI).
- Game chọn ngẫu nhiên **1 nước** làm nước nhận tương tác của người xem. 4 nước còn lại chỉ do AI điều khiển.
- Thông số duy nhất khác nhau giữa các nước là **Tốc độ**. Mốc chuẩn là 100%, các nước lệch nhau 5%: **90%, 95%, 100%, 105%, 110%**. Mỗi trận, game gán ngẫu nhiên 5 mức này cho 5 nước.
- **Tốc độ** ảnh hưởng đến: tốc độ xây dựng, tốc độ thu thập tài nguyên, tốc độ xuất lính và tốc độ đánh.
- Hết trận, chuyển sang nước khác và **reset toàn bộ** (tài nguyên, lính, công trình, tốc độ). Lượt sau quay lại mức Tốc độ ngẫu nhiên.
- Thời lượng một trận: **10 phút**, gồm (chốt 30/11/2026):
  - **5 phút chuẩn bị:** các nước gom tài nguyên, xây dựng, chưa đánh nhau.
  - **Chiến tranh:** hết 5 phút, game bốc ngẫu nhiên 1 nước còn sống đi đánh 1 nước còn sống khác. Quân hành quân tới thủ đô bên kia rồi giao chiến, bên thua bị loại. Xong lượt này mới tới lượt tiếp theo.
  - **Thắng:** khi nước của người xem là nước cuối cùng còn lại.
  - **Thua:** khi nước của người xem bị loại, game **tăng tốc 20 lần** để các nước còn lại đánh nhanh, kết thúc sớm.
  - **Hết 10 phút** mà còn nhiều nước: game cũng **tua nhanh 20 lần**, các nước đánh tiếp tới khi chỉ còn 1 nước (chốt 30/11/2026).
- **Camera khi live** (chốt 30/11/2026): tập trung vào nước của người xem để người xem tương tác; lâu lâu lướt sang 4 nước còn lại rồi quay về nước chính. Khi nước người xem đánh hoặc bị đánh, camera theo trận đánh.
- Không giới hạn số người xem trong mỗi phe.
- **Nước Goblin (nước thứ 6, iOS v0.9.0, chốt 02/12/2026):** mỗi trận thêm 1 nước toàn quái Goblin (nhà, lính, Vua đều là hình quái) chiếm một nước sát 5 nước kia. Nước này xây dựng, ra lính như máy thường nhưng:
  - Bị đánh bại (giết Vua, phá nhà chính) thì bên thắng nhận 4000 gỗ, 3000 thịt, 1500 vàng, 1500 đá; nước Goblin xây lại từ đầu tới hết trận.
  - Không tính vào thắng thua: còn 1 nước thường là hết trận. Người chơi không bao giờ được giao nước Goblin. Máy hay nhắm vào nước Goblin để lấy tài nguyên.
  - Không đi chiếm nước khác; từ phút 2, cứ 45 giây gửi một toán (một nửa quái ở nhà, tối đa 8) sang cướp phá một nước, đánh lính ở nhà nước đó trong 60 giây. Mỗi lính quái giết được thì nước Goblin thêm 1 quái.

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
  - Đã làm (nhánh `m0-foundation`): Vite + TypeScript + Phaser; script giải nén asset; bản đồ châu Âu thật (Natural Earth) với 40 nước, núi, rừng, sông, hồ, thảo nguyên; camera theo từng nước, bản đồ nhỏ có lâu đài và lính mẫu theo màu; bảng 5 nước với Tốc độ xáo ngẫu nhiên và nước của người xem; FPS và nút thả lính để đo tải; PWA; workflow GitHub Pages.
  - Đã làm thêm: 15 nước chơi được; diễn biến trận theo mục 3 (`src/game/flow.ts`: chuẩn bị 5 phút, lần lượt từng lượt đánh, quân tìm đường bộ qua cầu tới thủ đô bên kia, thắng/thua, tăng tốc 20 lần); camera tự động (`src/game/director.ts`); bảng nước hiện sức mạnh và nước bị loại; bảng kết quả rồi tự sang ván mới; nút Tua x1/x10/x30 để thử nhanh; 20 bài kiểm thử.
  - Sức mạnh ở M0 là con số tạm (tăng theo Tốc độ trong lúc chuẩn bị, thắng thua theo tỉ lệ sức mạnh). M1 thay bằng tài nguyên, công trình và lính thật.
  - Thứ tự thiết bị (chốt 30/11/2026): **làm và thử trên iPhone trước**, iPhone ổn rồi mới tới iPad, cuối cùng là PC.
  - Cách thử trên iPhone (chốt 30/11/2026): **mở bằng artifact riêng tư trên claude.ai** (bản build tĩnh kèm asset cần dùng). Không chia sẻ công khai vì license asset.
  - Còn lại: mở trên Safari iPhone, cài PWA vào màn hình chính, ghi FPS với 0, 300, 500 lính. Sau đó lặp lại trên iPad.
- **M1 – Vòng chơi tự động:** 5 nước tự thu thập, xây, xuất lính và đánh nhau với Tốc độ khác nhau. Reset giữa các ván.
- **M2 – Tương tác:** like, gói tài nguyên, donate lính, qua backend nhận sự kiện TikTok LIVE.
- **M3 – Cân bằng và thử live:** chỉnh số liệu, thử với tài khoản phụ trước khi live công khai.

## 7. Việc còn mở

1. Cách stream từ iPad và iPhone (phát trực tiếp từ app hay qua thiết bị khác). Nên thử sớm vì ảnh hưởng bố cục màn hình.
2. Thư viện đọc sự kiện TikTok LIVE nào, và có đủ ổn định không.
3. Bảng quà TikTok hiện hành để gán giá gói.
4. Số liệu cân bằng thật (0,1%, 500, 10 đơn vị, tần suất).
5. Bản đồ châu Âu (yêu cầu chốt 30/11/2026): một lục địa châu Âu lớn gồm các **nước thật, biên giới giống bản đồ thật**, ít nhất 5 nước (gợi ý 10), **mỗi nước vừa một màn hình iPhone**, địa hình giống thật (núi, rừng, sông, hồ, thảo nguyên, vùng khô). Đã dựng ở M0:
   - Dữ liệu Natural Earth 1:10m (public domain): biên giới, sông lớn, hồ, dãy núi, thảo nguyên. Script `scripts/build-europe-grid.mjs` chuyển sang lưới 127x145 ô (4 ô mỗi độ vĩ), 40 nước thật.
   - Rừng và vùng khô **chưa có dữ liệu thật**, đang suy ra theo vĩ độ, vùng địa lý (Iberia) và nhiễu. Có thể thay bằng dữ liệu lớp phủ đất sau.
   - Sông rộng 1 ô, cứ khoảng 10 ô có một cầu; đảo nối vào đất liền bằng cầu.
   - Đã chốt: 15 nước chơi được, mỗi trận bốc 5 nước khớp 5 màu Tiny Swords, các nước còn lại là đất trung lập (xem mục 3). Chạm thẻ nước để lướt tới, có nút Toàn cảnh và bản đồ nhỏ.
   - Chưa có Iceland. Phần Bắc Phi và Tiểu Á hiện mờ, không đi được.
6. **Bản đồ hai lớp** (yêu cầu 30/11/2026, chờ duyệt bản dựng):
   - Bản đồ toàn cảnh châu Âu giữ như bản cũ (người dùng duyệt 30/11/2026: bản chi tiết hơn bị chê rối và nhỏ).
   - Mỗi nước trong trận có **bản đồ riêng phóng to**: một vùng lãnh thổ thật quanh thủ đô (24x32 ô, mỗi ô khoảng 5 km, tức khoảng 120x160 km), vừa một màn hình iPhone. Địa hình theo dữ liệu thật (sông, hồ, bờ biển, rừng, núi, đồng cỏ). Đất nước láng giềng phủ tối, biên giới tô màu đội. Quanh thủ đô có chỗ đặt thành chính, nhà, trại lính, trường bắn, tháp, tu viện; rừng, mỏ vàng, cừu là tài nguyên; vài người dân đi chặt gỗ.
   - Tỉ lệ bản đồ riêng (yêu cầu 30/11/2026): **ít nhất 80% đất liền là đất bằng** để đặt thành, pháo đài, nhà, lính, thợ; tối đa 20% là rừng (khoảng 10%), núi có đá và vàng (khoảng 4%), sông hồ lớn (khoảng 5%). Dữ liệu thật quyết định vị trí, ngân sách quyết định số lượng. Đồng bằng để trống, chỉ có vài đàn cừu. Có kiểm thử cho cả 15 nước.
   - Bản thử 2,5D (30/11/2026, chờ duyệt): khoảng 1/5 đất ở vùng cao nhất (theo độ cao thật) thành cao nguyên nổi lên, có vách đá ở mép nam và bậc thang lên xuống. Đất thấp tối hơn một chút để cao nguyên nổi bật. Thành chính luôn ở đất thấp; công trình không đặt vắt qua hai tầng; lính chỉ lên xuống qua bậc thang. Vách đá tính vào phần 20% không xây được.
   - Yêu cầu 30/11/2026 (bản thử, chờ duyệt):
     - Camera bản đồ nước: mặc định nhìn quanh thành, khoảng 13 ô ngang (giữa bản cũ quá nhỏ và ảnh mẫu quá to). (Thu phóng đã bỏ ngày 30/11/2026 tối, xem dưới.)
     - Game live: người xem TikTok LIVE chỉ thấy video của máy phát, không tự phóng to được. Phóng to do camera tự động (đạo diễn) hoặc người phát. Sau này có thể cho người xem điều khiển bằng bình luận, quà (ví dụ gõ "zoom").
     - HUD: vào nước nào hiện nước đó (sức mạnh, gỗ, thịt, vàng, thợ, nhà, lính) và thanh tiến độ trận.
     - Mỗi trận chọn 5 nước gần nhau: bắt đầu từ một nước ngẫu nhiên, thêm dần nước giáp biên giới (kể cả qua eo biển hẹp); hết nước giáp thì lấy nước gần nhất.
     - Thú (cừu) đi lang thang, không đánh ai. Quái (goblin cầm đuốc) ở 2 trại xa thành, thấy lính thì đánh, chết thì hồi sinh sau một lúc.
     - Lính tuần tra khắp lãnh thổ, không đi sang nước khác. Thấy quái thì bật chế độ chiến đấu (PK, dấu ✕ vàng trên đầu), lúc đó được đuổi qua biên giới nhưng không quá xa thành. Có chiến tranh thì tập hợp trước thành. Số lính tăng theo sức mạnh (5 tới 16).
   - Yêu cầu 30/11/2026 tối (bản thử, chờ duyệt):
     - Bản đồ phủ toàn màn hình; bảng thông số (HUD trên, nút dưới) trong mờ nằm đè lên. Bản dọc kéo cao theo tỉ lệ màn hình máy (iPhone) để không còn dải đen; màn 9:16 giữ 720x1280.
     - Tốc độ (%) là chỉ số ẩn: không hiện trên HUD, danh sách nước, tên nước trên bản đồ.
     - Màn hình mặc định quanh thành: lõi giữa (11x15 ô quanh thành) luôn là đất trống để xây, không rừng, núi, cao nguyên, sông hồ; rừng, núi ưu tiên nằm ở viền màn hình làm tiểu cảnh. Sông hồ chạy qua lõi bị bỏ cả dòng. Có kiểm thử cho cả 15 nước.
   - Yêu cầu 30/11/2026 khuya (bản thử, chờ duyệt):
     - Ưu tiên màn hình trống để xem game. Trên cùng một dải mỏng: hàng 1 là 5 nước trên một dòng (màu, tên, 💪, chạm để xem, nước đang xem viền vàng); hàng 2 là thông số nước đang xem (gỗ, thịt, vàng, thợ, nhà, lính) và đồng hồ; hàng 3 là thanh tiến độ trận. Bản đồ châu Âu thu nhỏ ở góc dưới bên phải (chạm để xem toàn cảnh); 4 nút nhỏ (Ván mới, Toàn cảnh, Tua, +100 lính) bên trái nó.
     - Bỏ thu phóng (chụm, lăn chuột, nút 🔍). Camera chỉ kéo một ngón; chạm lên bảng, nút, bản đồ nhỏ không kéo bản đồ; khung nhìn không lớn hơn bản đồ nước nên không trôi, rung ở mép. Khi có trận đánh camera ở luôn trên bản đồ riêng của nước bị đánh (không nhảy qua lại với bản đồ châu Âu).
     - Thành chính vẽ còn 50% (chân 3x2 ô), nhà dân 62%, công trình khác 55%. Quanh thành có quầng sáng màu đội nhấp nháy, hạt lấp lánh bay lên, hai đuốc lửa ở cổng. Mỗi nhà dân có khu bếp bên phải: bếp lửa, đống thịt hoặc gỗ, bí ngô, khói bốc từ mái.
     - Đủ tài nguyên và thú trên bản đồ: 2 mỏ vàng (kèm đá vàng, túi vàng), gốc cây và đống gỗ ở bìa rừng, đống thịt ở đồng cỏ, ruộng bí có bù nhìn, biển chỉ đường, nấm, bụi, đá nhỏ; trại quái có biển đầu lâu và xương. 5 đàn cừu (một đàn luôn trong khung nhìn), ba kiểu cừu: cừu trắng, cừu vui nhảy, cừu gặm cỏ. Tài nguyên lớn không đặt trong vùng giữa để xây.
   - Yêu cầu 30/11/2026 20:00 (bản thử, chờ duyệt):
     - Mọi công trình khác luôn nhỏ hơn hoặc bằng thành chính: công trình quân sự tối đa 90% chiều cao thành, nhà dân 80% (tính theo phần có hình của ảnh).
     - Hai đuốc lửa gắn sát hai bên cổng thành. Sân trước cổng (7x3 ô) để trống.
     - Mỗi nước có một **Vua**: chọn ngẫu nhiên Warrior, Archer hoặc Lancer, vẽ to gấp đôi, vương miện vàng xoay tròn trên đầu, thanh máu vàng luôn hiện. Máu = sức mạnh nước x 10, mỗi đòn = sức mạnh x 0,3 (cập nhật liên tục theo nước). Vua đi dạo trong khoảng 3 ô quanh cổng, khoảng 1/3 số lần lên đứng trên tường thành (đi qua cổng), đánh quái tới gần thành. Chiến tranh thì đứng trước cổng. Lính thường đi cách Vua dưới 2,5 ô thì theo hộ tống (tối đa 6 lính, mỗi lượt 25 giây, nghỉ 20 giây mới hộ tống lại); Vua trên tường thì lính gác ở cổng. Nước bị loại thì mất Vua.
   - Camera: xem nước nào thì vào bản đồ riêng của nước đó; nút Toàn cảnh ra bản đồ châu Âu. Trận đánh xem trên bản đồ riêng của nước bị đánh.
7. Thời gian lính donate tồn tại và giới hạn số đơn vị tối đa mỗi trận (chưa quyết định).

## 8. Prompt để tiếp tục ở phiên khác

Dán nội dung dưới đây vào phiên chat mới:

> Tôi đang làm game Tiny-Swords-AOE, repo GitHub `WilliamPham0702/Tiny-Swords-AOE`, nhánh `update-game-plan`. Đọc file `docs/PLAN.md` trên nhánh này để nắm toàn bộ thiết kế, quyết định và việc còn mở. Trả lời bằng tiếng Việt. Khi cần làm rõ, dùng bảng câu hỏi bấm chọn và hỏi lại cho đến khi chốt. Khi được giao task, tự làm hết các bước rồi báo kết quả. Bắt đầu từ mục 7 "Việc còn mở" và M0 trong mục 6.
