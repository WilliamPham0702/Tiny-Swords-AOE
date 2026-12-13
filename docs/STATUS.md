# Trạng thái dự án (bàn giao)

Cập nhật: 02/12/2026, 20:10 giờ Việt Nam. Bản mới nhất: **iOS v0.13.0** (PR #27).

File này là nguồn chính để làm tiếp. Đọc file này trước, rồi mới tới `docs/PLAN.md`. Phần lớn `docs/PLAN.md` ghi thời bản web/TikTok LIVE (30/11/2026) và đã cũ. `docs/SWIFT-PLAN.md` và `docs/PLAN-huong-moi.md` chỉ là lịch sử.

## 1. Game là gì (hướng hiện tại)

- Game chiến thuật kiểu Age of Empires, **chơi thật trên iPhone/iPad** (viết bằng Swift + SpriteKit). **Đã bỏ hẳn TikTok LIVE** (không người xem, không tim, quà, donate).
- Người chơi điều khiển **1 nước** đánh các nước còn lại (máy). Mỗi trận có 5 nước thường bốc từ 15 nước châu Âu, thêm **1 nước Goblin** (nước thứ 6).
- Nhịp ván: 10 phút chuẩn bị (đủ nhà, lính cơ bản), rồi chiến tranh. Khoảng 30 phút xong ván. Hết 30 phút thì tua nhanh x20 tới khi còn 1 nước thường.
- Bản web (Phaser/TypeScript trong `src/`) **dừng ở trạng thái trước khi viết Swift**. Người dùng chọn làm iOS trước; bản web sẽ chuyển theo đợt khi xong mốc lớn (chưa làm).

## 2. Quy tắc làm việc (người dùng đã chốt, bắt buộc)

- **Trả lời bằng tiếng Việt.**
- **Nhánh:**
  - `AOE` là nhánh làm việc.
  - `main` chỉ đổi qua PR từ `AOE`.
  - **`Live` là bản backup đứng yên, không bao giờ sửa.** Artifact Live https://claude.ai/artifact/CJbG4zJvfrkrURFDxvzgUV cũng không sửa.
  - `update-game-plan` và `m0-foundation` là nhánh cũ thời web.
- **Luôn tự đẩy code lên GitHub** sau mỗi phần xong, không cần hỏi. Sau khi CI xanh thì tạo PR `AOE` → `main` và **tự merge** (không cần hỏi). Không đẩy thẳng lên `main`.
- **Nhận task thì làm ngay**, tự làm hết các bước rồi báo. Nếu thay đổi làm game khác đi thì báo người dùng.
- **Tự build và gửi IPA sau mỗi thay đổi** (không cần hỏi, GitHub Actions miễn phí vì repo đang public).
  - Tên file: `TinySwordsAOE-v<version>-b<build>.ipa`, ví dụ `TinySwordsAOE-v0.9.1-b86.ipa`.
  - Lấy version và build trong `update.json` trên nhánh `ci-screens`.
  - Ghi rõ version trong tin nhắn.
  - Mỗi lần đổi game thì tăng `MARKETING_VERSION` trong `ios/project.yml`. Build = số lần chạy CI.
- **Thẻ câu hỏi bấm chọn:** luôn có lựa chọn cuối "Khác (tôi tự nhập)", và hỏi tới khi chốt.
- Người dùng chơi bằng IPA chưa ký, cài qua LiveContainer/SideStore trên iPhone và iPad.

## 3. Build, kiểm thử, lấy IPA

- Máy của Claude là Linux, không có Swift/Xcode (tải toolchain bị chặn). **Mọi build và `swift test` chạy trên GitHub Actions macOS:** workflow `iOS` (`.github/workflows/ios.yml`), chạy khi đẩy lên `AOE` hoặc `main`.
- **Các bước CI:**
  1. `ios/scripts/prepare.sh`: giải nén ảnh từ `Resources/*.zip` vào `ios/Assets`.
  2. XcodeGen.
  3. `swift test` cho `GameCore`.
  4. Build cho Simulator.
  5. Chụp ảnh iPhone với từng chế độ `-demo`: `army build upgrade train unit jobs region zoomback move defend siege raid goblin goblinraid spells`.
  6. Build IPA chưa ký.
  7. Bài thử `-demo monkey` trên iPad giả lập (chạm khắp nơi để bắt lỗi văng).
  8. Đẩy ảnh, log, IPA, `update.json` lên nhánh **`ci-screens`**.
- **Đọc kết quả:**
  - Trạng thái CI: `gh api repos/WilliamPham0702/Tiny-Swords-AOE/commits/<sha>/check-runs`
  - Ảnh: `gh api "repos/.../contents/iphone-goblin.png?ref=ci-screens" -H "Accept: application/vnd.github.raw" > x.png`
  - IPA: `TinySwordsAOE-unsigned.ipa?ref=ci-screens`
  - Tải file artifact zip **không được** (host blob bị chặn), nên đọc qua nhánh `ci-screens`.
- `gh pr` không chạy được (GraphQL bị chặn). Dùng REST:
  - Tạo PR: `gh api repos/.../pulls --input pr.json`
  - Merge: `gh api -X PUT repos/.../pulls/N/merge -f merge_method=merge`
- Nếu CI hỏng ngay mà không có log: xem annotations, có thể do giới hạn chi tiêu GitHub (đã xảy ra khi repo private).

## 4. Cấu trúc code iOS (`ios/`)

- `GameCore/` (Swift Package, logic thuần, có test `GameRulesTests.swift`, `LocalMapTests.swift`):
  - `Config.swift`: mọi thông số (thời gian, năng suất, máu, thưởng Goblin…) và `TeamColor`.
  - `Match.swift`: tạo trận (5 nước gần nhau + 1 Goblin).
  - `Flow.swift`: diễn biến trận: kinh tế, máy xây, trận đánh (`Battle`, `SiegeStage`), Cướp, thế trận (`Stance`), bảo vệ nước khác, nước Goblin, toán quái (`GoblinBand`).
  - `Kingdom.swift`: công trình, cấp, luyện lính, nâng cấp loại lính, nhà kho (`Stock`, `deposit`, `reconcile`), AI xây.
  - `Units.swift`: mô phỏng trên bản đồ riêng: lính, Vua, dân, quái, cừu, quái cướp phá (`raider`), vòng phòng thủ.
  - `Europe.swift`, `LocalMap.swift`, `Continent.swift`, `Terrain.swift`: bản đồ châu Âu, thế giới, bản đồ riêng từng nước (dữ liệu JSON trong `Resources/`, chép từ `src/data/` lúc build).
  - `Director.swift`: camera. Camera không tự chuyển nước, chỉ người chơi kéo.
- `App/`:
  - `GameScene.swift`: ghép mọi thứ, xử lý sự kiện trận, HUD, chạm, các hàm `demo*`.
  - `LocalView.swift`: vẽ bản đồ riêng: nhà, lính, trận đánh, nhà kho, hình Goblin.
  - `Art.swift`: nạp ảnh, cắt khung. Có hình quái cho nước Goblin.
  - `Overview.swift`, `WorldDetail.swift`: bản đồ thế giới, 5 mức zoom.
  - `TinySwordsApp.swift`: SwiftUI HUD, các bảng, chế độ `-demo`.
  - `UISkin.swift`: khung gỗ, giấy, ruy băng Tiny Swords.
  - `Updater.swift`: nút Cài đặt và cập nhật.

## 5. Tính năng đã xong (đừng làm lại)

| Bản | PR | Nội dung chính |
|---|---|---|
| 0.2.0 | #5–#8 | Khung SpriteKit, GameCore port từ web, CI, gửi IPA, nút Cài đặt |
| (b3x–4x) | #9–#16 | Xây và thăng cấp nhà, chọn lính và chạm bản đồ để ra lệnh, bản đồ thế giới 5 mức zoom vẽ bằng tile, thành chính có sao, camera đứng yên, HUD gọn kiểu game, ván 30 phút |
| 0.3.0 | #17 | Dời thành, mua lính (thanh trượt), nâng cấp theo loại lính, hào quang Vua |
| 0.4.0 | #18 | Vàng, đá, dân làng chia việc, chế độ chiến tranh |
| 0.5.0 | #19 | Thành cấp 10, lính không giới hạn, chế độ lính (Chiến đấu / Bảo vệ Vua / Tuần tra), qua biên giới |
| 0.7.0 | #20 | 5 bản đồ riêng ghép liền mạch, HUD một hàng, thế trận ⚔️, bảo vệ nước khác (gửi 1/3 lính) |
| 0.7.1 | #21 | Sửa văng trên iPad (nhãn đếm ngược luyện lính rỗng), thêm bài thử iPad trên CI |
| 0.8.0 | #22 | Thắng khi giết Vua và phá nhà chính; Vua dẫn quân; Cướp; Nhà kho; Phòng thủ nhiều vòng; Tuần tra khắp nước |
| 0.9.0 | #23 | Nước Goblin thứ 6 |
| 0.9.1 | #24 | Nhà chính Goblin là nhà quái lớn; nước Goblin không có trại quái hoang |
| 0.10.0 | #26 | Thắng 1 nước = giết Vua + đánh sập mọi nhà trong menu xây dựng (có hiệu ứng sập, cháy); lính đi đánh đi bộ ra/vào mép bản đồ; lưu ván khi thoát app; chỉ Vua to x3; sửa lính giật quanh Vua |
| 0.11.0 | #26 | Sửa ván không kết thúc: nhà bắn ra sập trước, sát thương dư chuyển nhà kế, Vua chết thì bên thủ không xây/luyện được, quá giờ bên thủ bắn yếu dần |
| 0.12.0 | #27 | Tu sĩ (hồi máu) và Pháp sư (lửa trời diện rộng) luyện ở Tu viện |
| 0.13.0 | #27 | Đánh đúng 1 nhà rồi về; thế Tự động (yếu thủ, mạnh đánh); phá từ ngoài vào trong; cả nước dồn về chỗ bị đánh; âm thanh |
| 0.14.0 | AOE | Pháp sư đổi về hình Tu sĩ gốc, có lửa trên đầu; thêm Phù thuỷ (gọi tuyết đóng băng quái, hết băng quái mất máu) |
| 0.15.0 | AOE | Tấn công/cướp kéo 100% lính; sửa đánh 1 nhà đi nhầm vào nhà chính; nhà bị đánh hiện hư hại (tối, khói, lửa, nứt) rồi mới sập; tuần tra xếp hàng vòng quanh thành; Phù thuỷ đóng băng cả lính nước địch khi đánh; Pháp sư lửa thấp hơn; cờ trên thành chính; chế độ Thám hiểm; đổi tên Tự động thành Chiến tranh (công tắc bật/tắt) |
| 0.15.1 | AOE | Pháp sư có 🔥 trên đầu; tuần tra chia đội bảo vệ nhà chính và đội duyệt binh đi hàng dọc theo tuyến quanh nước |
| 0.15.2 | AOE | Đang có trận thì không tua (x1); quân chỉ đi trên đất hai nước đánh nhau; nhà sập thành phế tích; nút 🏡 mở danh sách nhà luyện lính, 🏠 về nước mình |
| 0.15.3 | AOE | Tách nút: 🏠 về nước mình, 🏡 mở danh sách nhà luyện lính |
| 0.15.4 | AOE | Nhà cách nhau ít nhất 2 ô; danh sách nhà đã xây hiện icon nhà như chip lính, chạm để mở bảng luyện lính |
| 0.15.5 | AOE | Danh sách nhà đã xây (🏡) là cột icon dọc giống cột lính, chạm để mở bảng luyện lính |
| 0.15.6 | AOE | Hai công tắc âm thanh riêng (nhạc nền, âm thanh hành động) + tiếng va chạm khi đánh; đội hộ tống Vua giãn cách; bị đánh thì kéo quân về giữ nước, lệnh đánh nhà đã mất bị bỏ; nước máy chậm hơn (9 giây/lượt), người chơi sản lượng dân x1,4 |
| 0.15.7 | AOE | Vua to gấp 2 lần lính thường (trước là 3); lính đi qua không dồn cục quanh Vua |
| 0.15.8 | AOE | Nút 💥 bật Chiến tranh toàn ván (trước chưa có nút); bật là đánh ngay, nghỉ giữa các trận 40 giây; nút 🤖 Tự động cho nước bạn; báo tin khi nước máy đánh nhau |
| 0.15.9 | AOE | Thuộc địa (giai đoạn 1): nước bị thắng thành thuộc địa của nước thắng, đất đổi màu sang nước thắng, nước thắng nhận gỗ và thịt mỗi giây |
| 0.15.10 | AOE | Menu dưới: 9 nút cùng cỡ, khôi phục nút Xây dựng và Cài đặt bị tràn; bỏ 🏠 và 🏡; chạm nhà chính mở danh sách nhà đã xây; menu trên gọn hai dòng (tài nguyên đều cột, dân và lính, nhãn Chiến tranh / Tự động) |
| 0.15.11 | AOE | 5 nước một ván liền biên giới; bản đồ ghép đặt nước giáp nhau sát cạnh; quân không đi qua mép bản đồ khi hai nước không giáp; trận đánh chạy đúng tốc độ bạn chọn (không bị x20 cuối ván); nhà bị đánh sập thành phế tích tới hết ván; thắng thì đoàn quân hành quân về; thuộc địa dựng lại như lúc đầu (thành chính đổi màu nước thắng, 2 nhà dân, bot tự chơi) |
| 0.15.12 | AOE | Bot xây mỗi loại nhà 1 cái trước rồi mới xây đủ số; dân làng chọn chỗ làm (cây, mỏ) gần nhất và giữ chỗ đó tới khi đổi việc, không đi xa bỏ dở |
| 0.15.13 | AOE | Cây rừng đốn 4 lần thì đổ, ô đó thành đất trống xây nhà được (chỉ gỗ; mỏ, ruộng, cừu chưa); hàng chờ luyện chia đều giữa các nhà cùng loại; sương mù Thám hiểm sáng vùng thành khi đang có trận |
| 0.15.14 | AOE | Chỉ số theo loại: phòng thủ kiếm sĩ > kỵ thương > cung > pháp sư > phù thuỷ > tu sĩ; sát thương cung > pháp sư > kỵ thương > phù thuỷ > kiếm sĩ > tu sĩ; cùng loại sao cao hơn thì phòng thủ và sát thương mạnh hơn (+15%/sao); lính hành quân ra mép theo đội hình (phòng thủ cao đi trước); số máu bị trừ bay lên trên đầu |
| 0.15.15 | AOE | Tu sĩ thôi miên: khi bên thủ chưa có lính nào mất máu, mỗi 5 giây một Tu sĩ thôi miên một nhóm lính đánh (nhóm = cấp Tu sĩ) thành lính bên thủ, mỗi con tốn một dân |
| 0.15.16 | AOE | Tu sĩ trở về chỉ hồi máu. Thêm Tiên Tri (hình Tu sĩ, giá 120 gỗ + 120 thịt, nâng cấp cần vàng và đá): mỗi 5 giây một Tiên Tri thôi miên một nhóm lính đánh (nhóm = cấp Tiên Tri) thành lính bên mình, mỗi con tốn một dân; chỉ mua được khi lâu đài đạt 10 sao |
| 0.15.17 | AOE | Thuộc địa: lính thuộc địa luyện xong chuyển về nước thắng ngay (điều khiển, đánh và phòng thủ như lính nước thắng) |
| 0.15.18 | AOE | Mở rộng lãnh thổ: thắng một nước thì toàn bộ gỗ, thịt, vàng, đá, dân và lính của nước thua về nước thắng; nước thua thành thuộc địa (ghi "thuộc địa của X"), nước thắng xây, mua lính và nghiên cứu ở đó bằng kho của mình; bot không tự chơi ở thuộc địa |
| 0.15.19 | AOE | Thuộc địa tự chơi trở lại: bot của thuộc địa xây và luyện bằng kho nước chính; lính luyện ra thuộc nước chính, vào menu lính như bình thường |
| 0.15.20 | AOE | Mỏ vàng, mỏ đá, ruộng cạn: sau 20 lượt khai thác (ruộng 12 lượt) chỗ đó biến mất, ô thành đất trống |
| 0.15.21 | AOE | Cừu cạn theo đàn (săn hết đàn thì đàn mất); đường hành quân nét đứt từ thủ đô tới biên; lệnh xây và luyện áp vào thuộc địa đang xem; báo khi Tiên Tri thôi miên lính |
| 0.15.22 | AOE | Hiện vòng sáng tím và số lính khi Tiên Tri thôi miên |
| 0.15.24 | AOE | Bảng xây dựng và luyện lính khi chọn thuộc địa tính theo thuộc địa đó (hàng chờ, số ô, cấp thành), tiền vẫn lấy từ kho nước chính |
| 0.15.23 | AOE | Lính đóng ở thuộc địa: lính của nước thua và lính luyện ở thuộc địa đứng lại đó, hiện trên bản đồ thuộc địa; thủ đô chỉ hiện phần còn lại. Vẫn tính vào kho chung và huy động khi đánh |
| 0.15.25 | AOE | Tiên Tri bên đánh thôi miên được: Tiên Tri đi trong đoàn quân biến lính thủ thành lính bên đánh (tốn dân bên đánh); sửa lỗi lính bị Tiên Tri bên thủ thôi miên vẫn còn trong kho bên đánh (bị đếm hai lần) |
| 0.15.26 | AOE | Lính bị thôi miên có hình riêng: lính bị kéo sang phe mình hiện ở chỗ quân địch, tím nhấp nháy, có 🌀 trên đầu trong 20 giây; lính mình bị Tiên Tri địch kéo đi thì vài lính tím đi từ cổng sang đoàn quân địch. Thêm test cạn kiệt cây, mỏ vàng, mỏ đá, ruộng, đàn cừu |
| 0.15.27 | AOE | Gọi lính thuộc địa về thủ đô: đang xem thuộc địa của mình, menu lính có nút "🏠 Về thủ đô (N)"; lính đi bộ ra mép bản đồ thuộc địa phía thủ đô rồi vào từ mép bản đồ thủ đô và đi về thành. Lính đóng ở thuộc địa được lưu vào file lưu ván |
| 0.15.28 | AOE | Giao diện: thanh trên cùng gọn một dòng (gỗ, thịt, vàng, đá, dân, lính, 💥/🤖, đồng hồ); khôi phục nút 🏡 về nước mình ở thanh dưới; chạm nhà chính lại mở bảng nâng cấp kèm thống kê quốc gia (tài nguyên, dân, lính, số nhà, thuộc địa) và nút "🏘️ Nhà đã xây" mở danh sách nhà. Thêm `MatchFlow.stationGarrison` (đưa lính từ thủ đô sang đóng ở thuộc địa, chuẩn bị cho cắm cờ) |
| 0.15.29 | AOE | Cắm cờ trên bản đồ thế giới: chọn lính (Quân 🗡️) rồi chạm một nước trên bản đồ thế giới. Nước địch: cắm cờ 🚩 và đánh nước đó bằng đúng loại lính đã chọn (như Tấn công). Thuộc địa của mình: lính loại đã chọn đang ở thủ đô sang đóng ở thuộc địa để bảo vệ |
| 0.15.30 | AOE | Lính đi giữa thủ đô và thuộc địa (gọi về, cắm cờ bảo vệ) đi như kéo quân: ra mép bản đồ nước đi, đoàn quân hành quân trên bản đồ thế giới, vào từ mép bản đồ nước đến. Thêm test phần thưởng đánh bại Goblin tới đúng nước thắng (viewer và nước máy, có nhà kho) để tìm lỗi "báo nhận 10000 mà không cộng" |
| 0.15.31 | AOE | Viết lại cơ chế đánh chiếm: nhà bị đánh phá không biến mất mà chuyển sang trạng thái **sập** (mất chức năng: không luyện lính, không chứa kho, không tính vào bậc/dân; giữ chỗ và cấp). Chủ sửa bằng nút "🔨 Sửa nhà" tốn nửa giá xây (cộng dồn các cấp đã có), sửa xong lại như cũ. Thành chính không sập. Nước bị chiếm thành thuộc địa: nhà cũ giữ nguyên ở trạng thái sập, thành chính dựng lại cấp 1, thêm 2 nhà dân mới; chủ mới sửa dần, bot ưu tiên sửa trước khi xây mới. Bản lưu cũ vẫn đọc được |
| 0.15.32 | AOE | Thưởng đánh bại Goblin là 10000 mỗi loại (gỗ, thịt, vàng, đá), tin báo ghi rõ từng loại. Sửa cắm cờ ở thuộc địa: trước đây báo "không có trong ván" vì thuộc địa không còn trong danh sách nước sống, nay đưa lính sang đóng được. Nhà sập hiện rõ hơn (đậm hơn, ít xẹp hơn) |
| 0.15.33 | AOE | Cắm cờ khi đang xem bản đồ riêng của thuộc địa (hoặc nước khác): chọn lính rồi chạm vào bản đồ đó là cắm cờ (thuộc địa của mình: lính sang đóng; nước địch: đánh). Trước đây chỉ cắm được khi zoom ra hẳn bản đồ thế giới nên chạm thuộc địa không có phản ứng |
| 0.15.34 | AOE | Cắm cờ trên bản đồ thuộc địa hiện lá cờ 🚩 đúng chỗ chạm (tự tắt sau 30 giây). **Tuần tra** đi cả thủ đô và thuộc địa: đang ở Tuần tra, mỗi 40 giây một nửa lính thủ đô đi sang một thuộc địa, lượt sau lính thuộc địa đó về, lần lượt qua từng thuộc địa (`stationGarrison(share:)`). Nhà sập có biển 🏚️ luôn hiện, hình đổ không còn mờ dần, chạm vào để sửa tốn tài nguyên |
| 0.16.0 | AOE | Đợt 1+2 theo đề xuất chuyên gia AoE: **khắc chế lính** (Kỵ thương > Cung thủ > Kiếm sĩ > Kỵ thương, +30% / -20% sức đánh theo tỉ lệ pha trộn); **báo động + 🛡️ Cứu viện** (nước bạn bị đánh: báo và gọi lính mọi thuộc địa về; nước máy tự gọi); **do thám** 🔍 (100 vàng, xem quân/nhà/Vua/thành/kho của nước đang chọn); **ngoại giao** (`Diplomacy.swift`): 🕊️ hòa hoãn 5 phút, 🤝 liên minh (đồng minh gửi 1/4 lính giúp thủ; tự tan khi còn 2 nước), 💰 đòi triều cống 5 phút (nước yếu hơn 30% nộp 5% gỗ/thịt mỗi 10 giây), 💢 hủy hiệp ước (60 giây không đề nghị lại); nước máy tự ký hòa hoãn với nhau mỗi 90 giây; nước có hiệp ước không đánh nhau; **công nghệ** (`Tech.swift`, bảng 🔬 trong panel nhà chính): 7 công nghệ x 3 cấp, cần thành cấp 2/4/6 — Đốn gỗ, Canh tác, Khai khoáng (+10% sản lượng/cấp), Rèn vũ khí (+8% sức đánh), Rèn giáp (-8% thiệt hại), Tường thành (quân đánh -6%, máu thành +15%), Canh gác (phe thủ +10%); nước máy tự nghiên cứu. Tường thành làm bằng công nghệ này thay vì công trình mới; Tháp canh đã có sẵn từ trước; **Kỳ quan** (`Progress.swift`): thành cấp 8, tốn 6000 gỗ, 4500 thịt, 2500 vàng, 2500 đá, giữ thủ đô 5 phút là thắng ván, máy dồn đánh nước đang xây; **nhiệm vụ** (7 nhiệm vụ, tự nhận thưởng một lần) và **thống kê** (hạ/mất lính, thắng/thua trận, khai thác) hiện trong panel nhà chính; **3 ô đội hình** 1-2-3 (chạm ô trống lưu lựa chọn lính, chạm ô có đội để chọn, chạm lần nữa để xóa); **cân bằng**: nước thắng chỉ nhận 60% tài nguyên của nước thua (phần còn lại mất trong chiến tranh) |
| 0.16.1 | AOE | Màn kết thúc ván hiện thống kê của bạn (lính hạ/mất, trận thắng/thua, khai thác) |
| 0.17.0 | AOE | Mỗi ván bốc 5 nước (+Goblin) từ cả thế giới (~125 nước, mọi châu lục), láng giềng theo biên giới/eo biển hẹp. 15 nước châu Âu giữ dữ liệu thật; nước khác dựng bản đồ riêng gần đúng từ bản đồ thế giới (không có độ cao/cầu thật) |
| 0.18.0 | AOE | **Vua điều khiển bằng cờ + vòng vũ khí.** Không chọn gì thì chạm bản đồ = cắm cờ cho Vua: bản đồ nước mình Vua đi tới cờ; bản đồ thế giới hoặc bản đồ nước khác Vua hành quân sang nước đó (👑 chạy trên bản đồ, chạm bản đồ nước mình để gọi về). Nước địch: Vua một mình đánh lính nước đó (sức đánh = Vua + vòng), bị thương nặng (còn 20% máu) thì tự rút về và dưỡng thương 60 giây. Chế độ Chiến đấu của loại Vua bật vòng vũ khí (kiếm / tên / giáo) quay quanh Vua: bán kính 2 ô +0,4 ô mỗi sao (10 sao = 5,6 ô), mỗi 0,4 giây đẩy lùi và gây sát thương quái (kể cả Goblin cướp phá); trong trận đánh nước cộng sức đánh theo diện tích vòng. Nước không Vua (chết hay đi xa) vẫn xây và luyện lính bình thường |
| 0.19.0 | AOE | **Nước máy hung hăng.** Mỗi ván 4 nước máy chia ngẫu nhiên 4 mức sức mạnh (×0,7 / 0,95 / 1,25 / 1,6 sản lượng; mạnh từ 1,3 luyện 2 lính mỗi nhịp) và 4 độ hung hăng (0,35 / 0,6 / 0,85 / 1,0, càng cao càng hay ra quân). Nước máy đánh liên tục sau giờ chuẩn bị (nghỉ 25 giây giữa các trận), không cần bật Chiến tranh; nhắm cả nước bạn, thuộc địa của bạn (thuộc địa ít lính giữ dễ bị chiếm) và thuộc địa nước khác. Thuộc địa bị chiếm thì đổi chủ (lính đóng ở đó lui về nước chủ cũ, nhà sập giữ nguyên); nước chủ bị diệt thì thuộc địa sang nước thắng. Bật bằng `MatchFlow.botAggression` (app bật, bài thử mặc định tắt) |
| 0.20.0 | AOE | **Chế độ Ngẫu nhiên: Goblin cuồng nộ.** Sau giờ chuẩn bị, vào thời điểm ngẫu nhiên (90–420 s, các lần sau cách 240–600 s) quái Goblin ở MỌI nước nhân lên 10–100 lần (hệ số bốc ngẫu nhiên, cơ sở 5 quái/nước) và máu, sức đánh cũng nhân đúng hệ số; kéo dài 45 s, đánh chết lính của từng nước (lính nhà, Vua, trụ sở góp phòng thủ giết bớt quái). Mỗi quái bị hạ cho nước đó 10–100 tài nguyên ngẫu nhiên (một loại). Trên bản đồ vẽ tối đa 60 quái cuồng nộ. Bật bằng `MatchFlow.randomEvents` (app bật, bài thử tắt); `startFrenzy(mult:)` để thử. Khung `Frenzy` có thể thêm sự kiện ngẫu nhiên khác sau này |
| 0.21.0 | AOE | **Tường thành và đất xanh.** Ba công trình phòng thủ mới: Bờ tường (1 ô, mở ở thành cấp 2, tối đa 8 × cấp thành, +2 sức mạnh và +1% máu thành chính mỗi cấp, tổng tối đa +30%), Cổng thành (2×1 ô, thành cấp 3, tối đa cấp thành/3, +20 sức mạnh/cấp), Pháo đài (2×2 ô, thành cấp 7, tối đa cấp thành/3, +60 sức mạnh/cấp, bắn như tháp). Tường và cổng không bị đánh sập khi thua trận (`keptOnWin`) và tự xếp thành vòng cách thành chính ~7 ô; máy chỉ xây tối đa 4 tường. Hình dựng từ tài nguyên có sẵn (đá, tháp Knights, thành). **Đất:** lãnh thổ của mình luôn xanh (núi, đất khô, thảo nguyên, băng, đất cao thành đất xanh thấp; sông hồ giữ nguyên); rừng chỉ còn lác đác, mỗi cây 1 ô; bỏ vùng đệm 2 ô quanh nhà; tìm chỗ xây trên cả lãnh thổ. Mỏ vàng 4 ô, mỏ đá 2 ô như cũ |
| 0.22.0 | AOE | **Sửa theo phản hồi chơi thử.** (1) Hành quân: trên bản đồ thế giới Vua đi đầu (to, có 👑), lính theo sau dàn ba hàng, có cờ ghi `A → B`. (2) Quân chỉ đánh nhau sau khi tới nơi: giờ hành quân cộng thêm `Config.arrivalSeconds`=12 s đi bộ vào thành (`Battle.landing`); quân hiện ở nước bị đánh từ lúc `landing`, Flow chỉ đánh nhà, giết lính khi `fighting`; chế độ chiến đấu của bản đồ cũng chỉ bật khi `fighting`. (3) Số máu bị trừ nổi lên trên đầu (đỏ phe ta, vàng quái; `LocalSim.pops`). (4) Mọi Vua đều có vòng vũ khí quay (`ringForced`: nước máy luôn, nước bạn khi đang có trận). (5) Nhà sập không còn xoay quanh góc bản đồ nên hết bay đi chỗ khác; bốc cháy liên tục tới khi sửa. (6) Chạm/cắm cờ vào thuộc địa của nước khác để đánh chiếm lại được. (7) Thuộc địa: tự vận hành (xây, luyện, nghiên cứu; của bạn chỉ tự chạy khi kho gỗ và thịt > 600), có dân làm việc theo số nhà dân, chạm nhà/lính/dân trên bản đồ thuộc địa như nước chính; thanh điều khiển chuyển sang lính đóng ở thuộc địa, có nút 🏠 Về thủ đô và 🛡 Bảo vệ (`colonyDefend`) |
| 0.23.0 | AOE | **Chọn lính ở thuộc địa, hành quân, tường.** (1) Chọn lính hay ra lệnh ở bản đồ thuộc địa của mình thì camera ở lại đó, không bay về thủ đô nữa. (2) Hành quân có đội hình: trên bản đồ thế giới vẽ vạch đường nét đứt có ⚔️ ở đích, Vua và lính to hơn, lính đi hai hàng sau Vua; ở nước bị đánh quân vào lần lượt từ mép bản đồ (cách nhau tối đa 0,45 s, Vua đi trước) thành hai hàng dọc đường rồi mới vây thành. (3) Bờ tường đổi sang dải tường đá: mỗi tường chiếm 1 ô, các ô nằm cạnh nhau (cả Cổng thành) tự nối thành một dải tường chắn liền, có mặt đá phía dưới (ghép từ ô đá núi `Tilemap_color2`); tường sập thì tối màu; tường mới ưu tiên xếp nối vào tường cũ |

## 6. Luật game đã chốt

**Bắt đầu trận và kinh tế**
- Mỗi nước bắt đầu với 1 thành chính, 2 nhà dân, không lính. 200 gỗ, 120 thịt.
- Mọi nước cùng tốc độ. Mỗi trận người chơi được một nước khác trận trước.
- Dân = tổng cấp nhà dân, tối đa 30. Tài nguyên: gỗ, thịt, vàng, đá. Dân tự chia việc hoặc người chơi chia.
- **Nhà kho:**
  - Dân bỏ tài nguyên vào kho trước, mỗi cấp chứa 2000. Kho đầy mới bỏ vào nhà chính.
  - Tiêu tiền thì rút ở nhà chính trước.
  - Kho bị phá thì mất đúng số đang chứa.

**Công trình**
- Thành chính tối đa cấp 10. Sao tối đa 5; từ 6 sao thì sao đỏ.
- Mỗi cấp thành mở một loại nhà:
  - Cấp 2: Trường bắn
  - Cấp 3: Tháp canh
  - Cấp 4: Tu viện
  - Cấp 5: Đồn gác
- Số nhà mỗi loại bằng cấp thành. Riêng nhà dân bằng cấp thành + 2.
- Nhà mới luôn cấp 1, chạm nhà để thăng cấp. Cấp nhà không bị cấp thành giới hạn.
- Giữ rồi kéo để dời nhà. Phá nhà được hoàn tiền đủ.
- **Tu sĩ (v0.15.16):** chỉ hồi máu như ban đầu, không thôi miên.
- **Tiên Tri (v0.15.16):** lính không đánh, dùng hình Tu sĩ, chỉ luyện được ở tu viện khi lâu đài đạt 10 sao. Khi Tiên Tri bên thủ đang có trong nhà, cứ mỗi 5 giây một Tiên Tri biến một nhóm lính đánh (số = cấp Tiên Tri) thành lính bên thủ, mỗi con tốn một dân. Không cần lính thủ nào bị thương. **Hình lính bị thôi miên (v0.15.26):** lính bị kéo sang phe mình hiện ngay giữa quân địch, tím nhấp nháy, có 🌀 xoay trên đầu trong 20 giây; lính mình bị Tiên Tri địch kéo đi thì vài lính tím màu nước địch đi từ cổng sang nhập đoàn quân địch.
- **Tiên Tri bên đánh (v0.15.25):** Tiên Tri đi trong đoàn quân (Tấn công, Cướp, đánh một nhà) cũng thôi miên: mỗi 5 giây một Tiên Tri biến một nhóm lính thủ đang ở nhà (số = cấp Tiên Tri) thành lính trong đoàn quân bên đánh, mỗi con tốn một dân bên đánh; lính đó về nhà cùng đoàn quân. Tiên Tri không thôi miên Tiên Tri. Lính bị thôi miên (cả hai phía) rời hẳn kho nước cũ. Vòng sáng tím hiện ở thủ đô nước bị đánh.
- **Chỉ số lính (v0.15.14):** phòng thủ và sát thương theo loại (xem bảng trên, hệ số 0.7–1.2 và 0.85–1.25); mỗi sao +15% phòng thủ và +15% sát thương cùng loại.
- **Rừng (v0.15.13):** mỗi cây cần 4 lần đốn; đổ xong ô thành đất trống. Rừng chưa đốn chưa xây nhà được.
- **Hàng chờ luyện (v0.15.13):** lính đang chờ của một loại được chia đều cho các nhà cùng loại.
- **Xây bot (v0.15.12):** bot xây mỗi loại nhà 1 cái trước, rồi mới xây đủ số lượng.
- **Dân làng (v0.15.12):** chọn chỗ làm gần nhất và giữ tới khi đổi việc.
- **Lính đóng ở thuộc địa (v0.15.23):** lính của nước thua và lính luyện ở thuộc địa đứng lại ở thuộc địa đó và hiện trên bản đồ của nó; thủ đô chỉ hiện phần lính còn lại. Tổng lính vẫn là kho chung của nước chính, và khi đánh thì huy động cả lính đóng ở thuộc địa.
- **Nhà sập (v0.15.31):** trận đánh phá nhà (theo thứ tự: lính ở nhà, Vua, từng nhà, thành chính) đặt `Building.ruined = true` thay vì xóa. Nhà sập: không luyện lính, kho sập mất cả đồ chứa (bị cướp lấy đi), không tính vào `levels`/dân/bậc, vẫn chiếm ô và tính vào giới hạn số nhà. Sửa = `perform(.upgrade(id))` trên nhà sập, giá `Town.repairCost` (nửa giá xây các cấp đã có, `Kingdom.repairFraction`). Đánh chiếm xong: nước thua là thuộc địa (`Town.asColony`), nhà cũ giữ sập, thành chính cấp 1, thêm 2 nhà dân.
- **Tuần tra (v0.15.34):** stance Tuần tra của nước bạn cũng luân phiên đưa nửa lính thủ đô sang từng thuộc địa rồi gọi về (mỗi 40 giây, không làm khi đang có trận).
- **Cắm cờ (v0.15.29):** trên bản đồ thế giới, khi đã chọn lính, chạm một nước để cắm cờ 🚩 (một cờ, tự tắt sau 30 giây). Nước địch: đánh nước đó bằng loại lính đã chọn (giống Tấn công: giết Vua, phá nhà chính). Thuộc địa của mình: lính loại đã chọn ở thủ đô sang đóng ở thuộc địa (`stationGarrison`), nút "🏠 Về thủ đô" gọi về. Cờ chỉ chọn theo nước, chưa chọn điểm đánh cụ thể trong nước.
- **Gọi lính thuộc địa về (v0.15.27):** khi xem thuộc địa của mình có lính đóng, menu lính 🗡️ có nút "🏠 Về thủ đô (N)". Bấm thì toàn bộ lính đóng ở đó về thủ đô: đi bộ ra mép bản đồ thuộc địa phía thủ đô (đường nét đứt mờ dần), rồi vào từ mép bản đồ thủ đô phía thuộc địa và đi về thành. Hai nước không giáp nhau thì lính đi vào thành thuộc địa rồi hiện ở mép thủ đô. Lính vẫn trong kho chung, chỉ đổi chỗ đứng. Lính đóng ở thuộc địa được lưu khi thoát app.
- **Xây ở thuộc địa (v0.15.24):** khi chọn thuộc địa của mình, bảng xây và luyện lính là của thuộc địa (công trình, hàng chờ, cấp thành của nó); tiền, gỗ, thịt, lính vẫn là kho nước chính.
- **Thôi miên (v0.15.22):** khi Tiên Tri thôi miên lính, vòng sáng tím toả ra ở thủ đô của nước đó, kèm số lính bị thôi miên.
- **Hành quân (v0.15.21):** khi đưa quân đi đánh, bản đồ nước vẽ đường nét đứt từ thủ đô tới mép bản đồ phía địch; quân đi bộ theo đường đó, quân về thì đường mờ đi.
- **Xây ở thuộc địa (v0.15.21):** khi đang xem thuộc địa của mình thì lệnh xây và luyện áp vào thuộc địa đó, trừ tiền và cộng lính vào kho nước chính.
- **Cạn kiệt (v0.15.20):** cây đổ sau 4 lượt đốn. Mỏ vàng và mỏ đá cạn sau 20 lượt khai thác, ruộng bù nhìn (2 chỗ làm) cạn sau 12 lượt mỗi chỗ; khi cạn thì hình mờ đi và ô thành đất trống, dân chuyển sang chỗ khác. Đàn cừu (3–5 con) cạn khi bị săn hết; đàn cạn thì biến mất.
- **Mở rộng lãnh thổ (v0.15.18):** thắng một nước thì nước thua thành thuộc địa của nước thắng: toàn bộ tài nguyên, dân và lính của nước thua về nước thắng. Nước thắng xây, mua lính và nghiên cứu trong thuộc địa bằng kho của mình. Bot của thuộc địa tự xây, nghiên cứu và luyện lính bằng kho nước chính; lính luyện ra cộng vào kho nước chính và hiện trong menu lính như lính nước chính. Thuộc địa vẫn đem gỗ và thịt về nước thắng mỗi giây. Trên bản đồ thuộc địa ghi "thuộc địa của X".
- **Thuộc địa (v0.15.11):** nước bị thắng dựng lại như lúc đầu ván (thành chính + 2 nhà dân, kho trống), thành chính đổi màu sang nước thắng, bot của thuộc địa tự xây và luyện lính; tài nguyên thuộc địa về nước thắng mỗi giây. **Từ v0.15.17:** lính thuộc địa luyện xong thuộc về nước thắng ngay: vào kho nước thắng, đánh và phòng thủ cùng lính nước thắng, hiện trên bản đồ nước thắng.
- **Trận và tốc độ (v0.15.11):** đang có trận chạy đúng tốc độ bạn chọn (tối đa x1); tua x20 cuối ván không áp dụng cho trận.
- **Ghép bản đồ (v0.15.11):** 5 nước bốc liền biên giới; bản đồ riêng ghép theo đúng cạnh giáp. Quân đi bộ qua mép chỉ khi hai nước giáp nhau; không giáp thì đi bộ về thành mình.
- **Danh sách nhà đã xây (v0.15.10):** chạm thành chính của mình để mở/đóng cột icon nhà đã xây bên trái; chạm một nhà trong cột để mở bảng luyện lính. Không còn nút 🏠 hay 🏡. Về nước mình: chạm chấm vàng của nước bạn trên bản đồ nhỏ. Chạm thành chính vẫn nâng cấp được qua nút Xây dựng.

**Lính**
- Kiếm sĩ, Cung thủ, Kỵ thương, **Tu sĩ, Pháp sư, Phù thuỷ** (v0.12.0, Phù thuỷ v0.14.0). Không giới hạn số lính.
- **Tu viện** luyện Tu sĩ; từ Tu viện cấp 2 luyện thêm Pháp sư và Phù thuỷ. Tu viện vẫn cộng sức mạnh như cũ.
  - **Tu sĩ:** không đánh. Thấy quân mình (lính, Vua, dân) bị thương gần đó thì tới gần, mỗi 1,8 giây hồi 22% máu cho mọi quân mình trong bán kính 2,6 ô (có vòng sáng xanh và hiệu ứng hồi máu). Trong trận đánh nước: mỗi Tu sĩ làm quân bên mình chết chậm đi 8% (tối đa gấp đôi).
  - **Pháp sư:** dùng đúng hình Tu sĩ gốc (không nhuộm màu) và có biểu tượng 🔥 trên đầu (cùng chỗ với ❄️ của Phù thuỷ) để khác Tu sĩ. Đứng xa 3,2 ô, mỗi 2,4 giây gọi lửa từ trời rơi xuống, nổ và cháy, trúng mọi quái trong bán kính 1,6 ô. Trong trận đánh nước: sức đánh 1,6 lính chuẩn.
  - **Phù thuỷ:** dùng đúng hình Tu sĩ gốc, có bông ❄️ trên đầu. Đứng xa 3,2 ô, mỗi 3 giây gọi tuyết rơi xuống chỗ quái, mọi quái trong bán kính 1,8 ô bị **đóng băng 4 giây**: đứng yên, không đánh. Hết băng, quái mất 30% máu tối đa (có thể chết và tính là hạ quái). Phù thuỷ không gây sát thương trực tiếp. Trong trận đánh nước: sức đánh 1,2 lính chuẩn; mỗi phù thuỷ làm sức đánh của bên địch giảm theo tỉ lệ số quái (tối đa giảm 60%), và lính địch đứng trong tầm tuyết mất máu dần.
  - Giá: Tu sĩ 60 gỗ, 80 thịt; Pháp sư 90 gỗ, 70 thịt; Phù thuỷ 80 gỗ, 90 thịt. Nâng cấp bằng vàng, đá như các loại khác.
  - Thanh chọn quân chỉ hiện ô Tu sĩ, Pháp sư, Phù thuỷ khi đã có.
- **Kỵ binh cưỡi quái Goblin:** đã ghép thử hình, người dùng chọn **bỏ** (02/12/2026).
- Nâng cấp theo loại (như nghiên cứu), dùng vàng và đá.
- Chế độ mỗi loại: Chiến đấu / Bảo vệ Vua / Tuần tra.
- Sao lính tối đa 3. Vua tối đa 10 sao.
- **Vua to gấp 2 lần lính thường (v0.15.7, trước là 3).** Chỉ Vua, các loại lính khác giữ nguyên cỡ.
- **Lính không dồn cục (v0.15.7):** lính đứng sát nhau hoặc sát Vua thì dạt ra một chút; Vua đứng yên làm mốc; lính đang đánh nhau không bị đẩy.
- Lính quanh Vua không giật qua lại: có vùng trễ khi đuổi theo và đổi vị trí.

**Chiến tranh (v0.8.0)**
- **Một nước chỉ bị loại khi bị giết Vua VÀ đánh sập hết công trình trong menu xây dựng** (mọi nhà, kể cả nhà lính, nhà dân, nhà kho, tháp; không trừ loại nào). Thứ tự trận: lính thủ, rồi Vua, rồi lần lượt từng nhà, cuối cùng là thành chính. Mỗi nhà bị sập có hiệu ứng đổ, nổ và cháy. Thành Trì là công trình sẽ làm sau; khi có sẽ thêm vào danh sách (`Kingdom.keptOnWin` hiện rỗng). Đánh không lại thì bị đánh lui, không ai bị loại. Trận đánh nước không hết giờ (chỉ cướp mới có giới hạn 150 giây); lui khi hết quân.
  - **Thứ tự đánh sập:** từ ngoài vào trong (v0.13.0, xem dưới). Không biết vị trí nhà (kiểm thử) thì như v0.11.0: nhà bắn ra sập trước, thành chính cuối cùng. Sát thương dư khi một nhà sập chuyển ngay sang nhà kế tiếp.
  - **Vua bên thủ đã chết thì nước đó không xây, nâng cấp, luyện lính được nữa** cho tới hết trận đó (thắng hay bị đánh lui).
  - Quá 30 phút: bên đánh mạnh dần lên (mỗi 5 phút game thêm 1 lần sức), và bên thủ bắn hạ quân đánh chậm dần theo cùng hệ số, để ván chắc chắn kết thúc.
- **Nước Goblin không áp luật này:** vẫn bị đánh bại theo luật Goblin ở dưới.
- **Hành quân:** lính đi đánh rời nước đi bộ ra mép bản đồ phía nước địch. Lính sống sót sau trận đi bộ về nhà. Bản đồ thế giới vẽ đúng số lính thật (tối đa 30 hình).
- **Tấn công:** Vua dẫn quân.
  - Không chọn lính thì kéo 100% lính.
  - Chọn lính rồi chạm nhà nước khác thì đánh (hoặc cướp) với 100% các loại lính đó.
  - **Đánh 1 nhà (v0.13.0, sửa v0.15.0):** chạm một nhà **không phải nhà chính** của nước khác → "Đánh nhà này": quân đánh lính thủ rồi chỉ đánh sập **đúng nhà đó** (không đi tới Vua hay thành chính), xong kéo quân về và trở lại Tuần tra. Nước kia không bị loại. Giới hạn 150 giây như cướp.
  - **Chỉ khi chạm nhà chính** và chọn Tấn công mới là đánh chiếm cả nước (luật bị loại ở trên).
  - Quân đi theo đường đi thật trên bản đồ (né nước, nhà), không đi xuyên.
  - **Bị đánh (v0.15.6):** nước mình đang bị đánh thì lệnh Tấn công/Cướp đang chạy được huỷ, quân kéo về Tuần tra giữ nước. Lệnh đánh một nhà mà nhà đó đã mất cũng bị bỏ.
  - **Đường hành quân (v0.15.2):** quân chỉ đi trên đất của hai nước đang đánh nhau (từ thủ đô bên tấn công tới thủ đô bên thủ), không đi xuyên nước thứ ba.
- **Đánh từ ngoài vào trong (v0.13.0):** khi chiếm cả nước, nhà xa thành chính nhất sập trước, thành chính cuối cùng (thay cho thứ tự "nhà bắn ra trước").
- **Bị tấn công thì cả nước dồn về (v0.13.0):** mọi lính ở nhà và Vua của nước bị đánh kéo tới chỗ đang bị đánh, đánh tới chết hoặc tới khi đuổi được giặc. Không còn hình lính thủ giả.
- **Chiến tranh (đổi tên từ Tự động, v0.15.0):** mặc định của mọi nước máy. Người chơi chọn được Chiến tranh (🤖) trong nút thế trận; mặc định người chơi vẫn là Tuần tra.
  - **Công tắc Chiến tranh toàn ván** (nút ⚔️ trên thanh): tắt thì không nước nào đánh nhau mới; bật thì các nước ở thế Chiến tranh đánh phá lẫn nhau.
  - Khi bật: đánh từ **ngoài vào trong**, phá các công trình gần biên giới trước rồi mới đến nhà trung tâm.
  - Nước yếu (sức mạnh dưới 95% trung bình các nước thường còn sống) thì Phòng thủ; nước mạnh thì đi đánh chiếm nước khác.
- **Cướp:** phá nhà kho nước kia, mang toàn bộ tài nguyên trong kho về.
- **Phòng thủ:** lính đứng nhiều vòng quanh thành, thủ +25%.
- **Tuần tra (v0.15.0, sửa v0.15.1):** lính tuần tra chia hai nhóm.
  - **Đội bảo vệ nhà chính:** 1/3 lính tuần tra (tối đa 4) đứng quanh thành chính, không đi đâu.
  - **Đội duyệt binh:** phần còn lại đi thành một hàng dọc, cách nhau khoảng 0,9 ô, theo một tuyến vòng qua các điểm xa nhất của đất nước (8 hướng từ thành). Không phải vòng tròn quanh thành.
  - Không đủ đường để nối tuyến thì quay về kiểu tuần tra ngẫu nhiên cũ.
- **Hư hại công trình (v0.15.0):** nhà đang bị đánh tối dần, có khói, lửa và vết nứt tăng dần, rồi mới sập.
- **Nhà sập thành phế tích (v0.15.2):** nhà bị đánh sập trong trận không biến mất: nằm lại thành phế tích (tối, xẹp, mờ) tới hết ván. Thành chính sập vẫn đổ bẹp như cũ.
- **Đang có trận thì không tua (v0.15.2):** khi có trận đánh, tốc độ tối đa x1 để xem đánh nhau cho rõ. Hết trận thì nút tốc độ trở lại như cũ.
- **Cờ và công trình (v0.15.0):** mỗi thành chính có cờ đội vẫy trên mái để nhận ra nước trên bản đồ.
- Chạm nhà chính nước khác để chọn Tấn công / Cướp / Bảo vệ (gửi 1/3 lính sang).

**Nước Goblin (v0.9.0)**
- Toàn hình quái:
  - Kiếm sĩ là quái đuốc.
  - Cung thủ là quái ném thuốc nổ.
  - Kỵ thương là quái thùng thuốc nổ.
  - Nhà là nhà quái và tháp gỗ.
  - Nhà chính là nhà quái lớn.
- Xây, ra lính như máy thường. **Không đi chiếm nước khác.** Người chơi không bao giờ là nước Goblin.
- **Bị đánh bại:** bên thắng nhận 4000 gỗ, 3000 thịt, 1500 vàng, 1500 đá. Nước Goblin xây lại từ đầu tới hết trận.
- **Không tính thắng thua:** còn 1 nước thường là hết trận. Máy hay nhắm vào nước Goblin để lấy tài nguyên.
- **Toán quái:** từ phút 2, cứ 45 giây gửi một toán (nửa số quái ở nhà, tối đa 8) sang một nước, đánh lính ở nhà nước đó 60 giây. Mỗi lính quái giết được thì nước Goblin thêm 1 quái.
- Nước Goblin không có trại quái hoang. 5 nước kia vẫn có 2 trại, lính săn quái lấy thịt.

**Âm thanh (v0.13.0)**
- Nhạc nền môi trường (gió, chim) lặp lại; tiếng kiếm, tên bắn, lửa rơi, nổ, hồi máu, nhà sập, xây nhà, lên cấp, tù và khi chiến tranh/bị đánh, thắng/thua.
- Âm tự tạo bằng `ios/scripts/make-sounds.py` → `ios/Sounds/*.wav` (không dùng gói ngoài). Chỉ phát tiếng ở nước đang xem. Bật/tắt trong Cài đặt → "Âm thanh". Không chặn nhạc của máy (chế độ ambient).

**Thám hiểm (v0.15.0)**
- Bản đồ nước và bản đồ thế giới mặc định bị phủ tối nhẹ. Lính hoặc dân đi tới đâu thì vùng đó sáng lên và giữ sáng.
- Nước của người chơi sáng sẵn. Bật/tắt trong Cài đặt → "Thám hiểm" (mặc định bật). Tắt thì sáng hết.
- Hiện chỉ lưu trong ván đang chơi; chưa lưu vào file lưu.

**Lưu ván**
- Chỉ lưu khi thoát app (chuyển ra nền hoặc tắt). Mở lại thì chạy tiếp đúng chỗ đang dừng (kể cả trận đang đánh).
- Ván đã kết thúc thì xoá file lưu. File: `Application Support/tiny-swords-aoe-save.json`.

**Thuộc địa (v0.15.9, giai đoạn 1)**
- Nước B bị thắng (không phải Goblin) thành thuộc địa của nước A: B vẫn hiện trên bản đồ thế giới với màu của A, không còn chơi như một nước.
- Mỗi thuộc địa đem về cho A 6 gỗ và 6 thịt mỗi giây.
- Chưa làm: nhà thuộc địa do bot A xây trên đất B, và bản đồ nước B hiện cho A. Đây là giai đoạn sau.

**Chiến tranh và Tự động (v0.15.8)**
- Nút 💥 bật/tắt Chiến tranh toàn ván. Bật là các nước máy đánh nhau ngay, không chờ hết 10 phút chuẩn bị; nghỉ giữa hai trận 40 giây.
- Nút 🤖 Tự động: nước bạn tự xây, luyện lính và đánh như nước máy. Bạn vẫn chạm tay để can thiệp.
- Khi nước máy đánh nhau có dòng báo "A đánh B".

**Âm thanh (v0.15.6)**
- Hai công tắc trong Cài đặt: Nhạc nền (gió, chim hót) và Âm thanh hành động (đánh nhau, bắn tên, xây, nhà sập). Tắt cái nào thì cái đó im.
- Trúng đòn có tiếng va chạm.

**Kinh tế nước máy (v0.15.6)**
- Nước máy xây hoặc luyện lính mỗi 9 giây game (trước là 4 giây).
- Nước người chơi có sản lượng dân x1,4 để kịp mua nhà và lính.

**Giao diện**
- Nút 🗡️ mở menu lính (chọn, ra lệnh, thế trận). Nút 🏡 (v0.15.2) mở danh sách nhà đã xây có luyện lính (doanh trại, trường bắn, tu viện) để mua lính tiếp; mỗi nhà là một icon xếp dọc ở cột như cột lính (v0.15.5), chạm vào để mở bảng luyện lính của nhà đó. Nút 🏠 về nước mình.
- **Khoảng cách nhà (v0.15.4):** mỗi nhà chiếm vùng đệm 2 ô quanh chân, nên hai nhà không đặt sát nhau.
- Camera không tự chuyển nước. HUD gọn, kiểu game pixel (dùng ảnh UI Tiny Swords, không dùng bảng hệ thống).
- Đồng hồ đếm lên. Nút quà để thử (cộng tài nguyên).

## 7. Việc còn mở / đang chờ

0. **Chờ người dùng xác nhận trên máy thật (v0.15.0):**
   - Vị trí ngọn lửa Pháp sư và bông ❄️ Phù thuỷ trên đầu có đẹp không.
   - Hư hại nhà (tối, khói, lửa, nứt) có đủ rõ và đúng nhà đang bị đánh không.
   - Lính tuần tra có xếp hàng vòng quanh thành không.
   - Sương Thám hiểm có khớp với bản đồ không, và có muốn tăng/giảm cỡ vùng sáng.
   - Chế độ Chiến tranh toàn ván có cân bằng không.
   - Cảm giác "quốc gia" (biên giới, cờ, dân và lính) đã đủ chưa; nếu chưa, nói cụ thể muốn thêm gì.
0b. **Chờ người dùng xác nhận trên máy thật (v0.10.0 + v0.11.0):**
   - Nhà sập có hiệu ứng đổ, nổ, cháy đủ rõ chưa.
   - Lính có đi bộ ra/vào mép bản đồ thay vì biến mất không.
   - Lính quanh Vua còn giật không.
   - Thoát app rồi mở lại có chạy tiếp đúng ván không.
1. **Chờ người dùng xác nhận trên máy thật (v0.9.1):**
   - Nhà chính Goblin to vừa chưa: ảnh CI bị hiệu ứng lên cấp che.
   - Quái cướp phá trông thế nào: chúng vào từ rìa đất nước, ảnh CI chưa bắt được.
   - Quái có quá mạnh không: trong ảnh thử, 8 quái giết hết 6 lính trong khoảng 20 giây. Muốn chỉnh thì sửa `Config.goblin*`.
2. **Bản web** chưa chuyển các tính năng iOS (từ 0.2.0 trở đi). Làm theo đợt khi người dùng muốn.
3. **Bản đồ thế giới đợt 2:** thêm nước chơi được ngoài châu Âu (mỗi nước cần bản đồ riêng). Chưa bắt đầu.
4. **Chế độ Online / 1v1, 2v2, 3v3, menu đăng nhập** (ý tưởng cũ trong `docs/PLAN-huong-moi.md`): chưa làm, chưa chốt.
5. **License Tiny Swords:** được dùng trong game thương mại, không được phân phối lại asset. Repo hiện đang **public** để CI macOS miễn phí; người dùng đã chọn vậy. Nhắc lại nếu sắp phát hành.

## 8. Prompt để tiếp tục ở tài khoản / phiên khác

> Tôi đang làm game Tiny-Swords-AOE (iOS, Swift + SpriteKit), repo GitHub `WilliamPham0702/Tiny-Swords-AOE`, nhánh làm việc `AOE`. Đọc `CLAUDE.md` và `docs/STATUS.md` trên nhánh `AOE` trước khi làm gì. Trả lời bằng tiếng Việt. Không bao giờ sửa nhánh `Live`. Làm xong phần nào thì tự đẩy lên `AOE`, chờ CI xanh, tạo PR vào `main` và tự merge, rồi gửi IPA có ghi version/build. Thẻ câu hỏi luôn có lựa chọn cuối "Khác (tôi tự nhập)".
