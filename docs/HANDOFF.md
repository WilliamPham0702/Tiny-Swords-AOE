# Bàn giao dự án Tiny-Swords-AOE

Dành cho bất kỳ ai (người hoặc AI) làm tiếp dự án. Đọc file này trước, rồi `docs/STATUS.md` (luật game và lịch sử phiên bản). `docs/PLAN.md` chủ yếu là lịch sử thời bản web/TikTok LIVE, đã cũ.

Cập nhật lần cuối: 12/12/2026. Phiên bản mới nhất trên `AOE`: **0.23.0**.

## 1. Dự án là gì

- Game chiến thuật kiểu Age of Empires cho iPhone/iPad, viết bằng **Swift + SpriteKit**, nằm trong `ios/`.
- Người chơi điều khiển một nước đánh các nước máy. Mỗi ván có 5 nước châu Âu cùng 1 nước Goblin.
- Bản web cũ (Phaser/TypeScript trong `src/`) đang tạm dừng. Đã bỏ hẳn TikTok LIVE.
- Người dùng chơi bằng IPA chưa ký, cài qua LiveContainer hoặc SideStore.

## 2. Quy tắc bắt buộc

- **Trả lời người dùng bằng tiếng Việt.**
- **Nhánh:**
  - `AOE` là nhánh làm việc. Mọi commit đi vào đây.
  - `main` chỉ đổi qua PR từ `AOE`. Không đẩy thẳng lên `main`.
  - **`Live` là bản backup đứng yên. Không bao giờ sửa.**
  - `update-game-plan`, `m0-foundation` là nhánh cũ thời web.
- **Khi thay đổi luật game:** cập nhật `docs/STATUS.md` trong cùng commit.
- **Quy trình mỗi phần làm xong:**
  1. Tăng `MARKETING_VERSION` trong `ios/project.yml`. Chỉ tăng khi có thay đổi game, không tăng cho sửa tài liệu.
  2. Commit rồi đẩy lên `AOE`.
  3. Chờ CI `iOS` xanh (xem mục 4).
  4. Xem ảnh chụp trên nhánh `ci-screens`.
  5. Tạo PR `AOE` → `main` rồi tự merge.
  6. Gửi IPA tên `TinySwordsAOE-v<version>-b<build>.ipa`. Lấy `version` và `build` trong `update.json` trên `ci-screens`, và kiểm tra đúng run của commit vừa đẩy.
- **Máy làm việc không có Swift/Xcode.** Mọi build và `swift test` chạy trên GitHub Actions macOS.
- **Thẻ câu hỏi bấm chọn:** luôn có lựa chọn "Khác (tôi tự nhập)" và hỏi tới khi chốt.

## 3. Bản đồ mã nguồn

- `ios/GameCore/`: logic thuần, có test.
  - `Config.swift`: mọi thông số (thời gian, năng suất, máu, thưởng Goblin…).
  - `Match.swift`: tạo ván (5 nước gần nhau và 1 Goblin).
  - `Flow.swift`: diễn biến ván. Kinh tế, máy xây, trận đánh, thôi miên, thuộc địa (`colonyOf`, `garrison`), bot.
  - `Kingdom.swift`: công trình, cấp thành, luyện lính, nâng cấp loại lính, bảng xây (`offers`).
  - `Units.swift`: đơn vị (`SimUnit`, `LocalSim`), loại lính `SoldierType` (gồm Tiên Tri), cây rừng, mỏ, ruộng, cừu.
  - `Europe.swift`, `LocalMap.swift`, `Continent.swift`: bản đồ.
  - `Tests/GameCoreTests/GameRulesTests.swift`: test luật chính, ví dụ `testColonySoldiersBelongToConqueror`, `testProphetNeedsTenCastleStars`.
- `ios/App/`: giao diện SpriteKit và SwiftUI.
  - `GameScene.swift`: vòng cập nhật mỗi khung hình, xử lý sự kiện từ `Flow`, `buildTarget` và `focusCode` (nước đang chọn).
  - `LocalView.swift`: bản đồ từng nước, đơn vị, công trình, đường hành quân, hiệu ứng thôi miên.
  - `TinySwordsApp.swift`: HUD SwiftUI, chip lính, bảng xây.
  - `Overview.swift`, `WorldDetail.swift`: bản đồ thế giới.
  - `Updater.swift`: kiểm tra bản mới.
- `ios/scripts/prepare.sh`: giải nén ảnh từ `Resources/*.zip` vào `ios/Assets`.
- `.github/workflows/ios.yml`: CI.

## 4. CI và cách đọc kết quả

- Workflow `iOS` chạy khi đẩy lên `AOE` hoặc `main`. Các bước chính: test `GameCore`, build cho simulator, chụp ảnh các chế độ `-demo`, build IPA chưa ký, bài thử trên iPad giả lập.
- Đẩy commit mới sẽ hủy run cũ hơn của cùng nhánh.
- Tìm run theo commit:
  `gh api "repos/WilliamPham0702/tiny-swords-aoe/actions/runs?branch=AOE&per_page=10"` rồi lọc theo `head_sha`.
- Log của job: `gh api repos/.../actions/jobs/<id>/logs`.
- Ảnh và IPA đọc qua nhánh `ci-screens`:
  - `gh api "repos/.../contents/update.json?ref=ci-screens" -H "Accept: application/vnd.github.raw"`
  - `gh api "repos/.../contents/TinySwordsAOE-unsigned.ipa?ref=ci-screens" -H "Accept: application/vnd.github.raw" > file.ipa`
- `gh pr` có thể không chạy. Dùng REST:
  - Tạo PR: `gh api -X POST repos/.../pulls -f title=... -f head=AOE -f base=main -f body=...`
  - Merge: `gh api -X PUT repos/.../pulls/<N>/merge -f merge_method=merge`
- Lệnh shell có giới hạn 120 giây. Khi chờ CI, dùng vòng hỏi ngắn (dưới 2 phút mỗi lần).
- Nếu CI hỏng ngay mà không có log, xem annotations. Có thể do giới hạn chi tiêu của GitHub.

## 5. Lỗi hay gặp

- **Cảnh báo "commit chưa đẩy" sai:** ref `origin/AOE` cũ. Kiểm tra bằng:
  `git fetch -q origin '+refs/heads/AOE:refs/remotes/origin/AOE'`, rồi so `git rev-list --count origin/AOE..HEAD` và `git ls-remote origin AOE`.
- **Test `testOrderedSoldiersGoToTappedSpotAndStay`** lặp qua `SoldierType.allCases`. Phù thủy (`.witch`) và Tiên Tri (`.prophet`) được loại trừ ở vòng lặp đó (`where t != .witch && t != .prophet`). Loại lính mới không đánh phải được thêm vào đây.
- **Lỗi biên dịch chỉ thấy trên CI.** Khi thêm `@discardableResult` hay đổi kiểu, nhớ kiểm tra lại vị trí thuộc tính.
- **Tên repo** trên GitHub có lúc viết hoa (`Tiny-Swords-AOE`). Git vẫn đẩy được, chỉ có thông báo chuyển hướng.

## 6. Trạng thái hiện tại

Đã làm (chi tiết và số phiên bản trong `docs/STATUS.md`):
- Tiên Tri thôi miên lính địch, mở ở tu viện khi lâu đài đạt 10 sao.
- Mở rộng lãnh thổ: thắng một nước thì nước thua thành thuộc địa, tài nguyên và lính về nước thắng.
- Thuộc địa tự xây và luyện lính bằng bot, dùng kho nước chính.
- Lính đóng ở thuộc địa (v0.15.23). Bảng xây theo thuộc địa đang chọn (v0.15.24).
- Tiên Tri bên đánh thôi miên lính thủ; lính bị thôi miên rời hẳn kho nước cũ (v0.15.25).
- Hình lính bị thôi miên (tím, 🌀); test cạn kiệt `testTreeFallsAfterFourChops`, `testMinesAndFarmsRunOut`, `testSheepHerdRunsOut` (v0.15.26).
- Gọi lính thuộc địa về thủ đô (nút trong menu lính khi xem thuộc địa), `MatchFlow.recallGarrison`; lính đóng ở thuộc địa được lưu (v0.15.27).
- Thanh trên một dòng, nút 🏡, bảng nhà chính có thống kê và nút "Nhà đã xây" (v0.15.28).
- Cắm cờ trên bản đồ thế giới (v0.15.29). **Còn mở:** cờ mới chọn theo nước, chưa chọn điểm cụ thể để đánh quanh cờ; (đã sửa v0.15.30: lính đi như kéo quân).
- **Lỗi người dùng báo:** đánh bại Goblin báo nhận 10000 nhưng tài nguyên không cộng vào nước thắng. Chưa tìm ra nguyên nhân bằng đọc mã; test `testGoblinRewardReachesWinner` (v0.15.30) kiểm tra cả viewer và nước máy.
- Nhà sập thay vì biến mất, thuộc địa giữ nhà sập, sửa bằng nửa giá (v0.15.31).
- Cạn kiệt cây rừng, mỏ, ruộng, cừu.
- Đường hành quân trên bản đồ thế giới.

Còn mở:
- Khi đi đánh, lính đóng ở thuộc địa được huy động (tính vào quân) nhưng trên bản đồ thuộc địa vẫn đứng yên, chưa đi ra mép.
- Bot (nước máy có thuộc địa) chưa tự gọi lính thuộc địa về khi thủ đô bị đánh.
- **Chưa kiểm tra trên máy thật.** Hình ảnh và cảm giác chơi chưa được xác nhận.

## 7. Cách bắt đầu một phiên làm việc mới

1. Đọc file này và `docs/STATUS.md`.
2. `git fetch` và chuyển sang `AOE`. Kiểm tra `git status` và `ios/project.yml` để biết phiên bản hiện tại.
3. Hỏi người dùng việc cần làm. Nếu là thay đổi game: làm đủ quy trình mục 2, gồm cả cập nhật `STATUS.md`.
4. Tài liệu thuần (như file này) có thể đẩy thẳng lên `AOE` mà không tăng phiên bản.

## Cả thế giới (0.17.0)
- `worldCountries` (WorldLocal.swift) là danh sách nước ngoài 15 nước châu Âu; `EuropeMap.pool` = 15 nước + các nước này (chỉ bản đồ thế giới). `playable` vẫn là 15 nước (test dùng).
- `LocalMaps.map(for:)`: dữ liệu thật nếu có, không thì `generate` từ world-grid (24x32, độ cao thấp hết, không cầu, sông → đất).
- Muốn bản đồ thật cho nước mới: mở rộng scripts/build_local_maps.py (cần mạng).

## Vua và vòng vũ khí (0.18.0)
- `KingTrip`/`sendKing`/`recallKing`/`kingTripStep` (cuối Flow.swift): chỉ Vua người chơi đi xa; `kingAway` đã gồm cả đi xa. `ringOn` do app gán mỗi khung hình từ `LocalSim.ringEnabled`.
- Vòng: `LocalSim.ringStep` (Units.swift) đánh quái; `MatchFlow.ringBonus` cộng sức đánh trong trận; hình vẽ ở `App/Ring.swift` (`RingFX`), Vua ghé bản đồ khác chỉ là hình (`LocalView.guest`).
- Chạm bản đồ khi không chọn gì: `GameScene.kingFlagTap`. `canBuild` không còn chặn khi Vua chết (theo yêu cầu).

## Nước máy hung hăng (0.19.0)
- `botAggression` (Flow.swift) mặc định tắt; app bật trong `startMatch`. `traits` tính từ `setup.seed` (không dùng `rand`).
- Trận đánh thuộc địa: `defender` là mã thuộc địa; `kill` trừ vào kho nước chủ và `garrison`; `endBattle` đổi `colonyOf`. App đồng bộ cờ bằng `syncColonies`.

## Chế độ Ngẫu nhiên (0.20.0)
- `Flow.swift`: `randomEventStep` (hẹn giờ bằng `eventRand` riêng, không đụng dãy `rand`), `Frenzy`, `startFrenzy`, sự kiện `.frenzyStart/.frenzyEnd`. Hằng số trong `Config` (`eventFirst`, `eventGap`, `frenzy*`).
- Số liệu tính ở MatchFlow cho mọi nước; hình trên bản đồ do `LocalSim.addFrenzy` (quái `might` = hệ số, máu nhân) và `clearFrenzy`. `trimRaiders` bỏ qua quái cuồng nộ.
- "Robin" trong yêu cầu của người dùng được hiểu là quái Goblin. Chưa chơi thử trên máy thật: cân bằng (45 s, cơ sở 5 quái) có thể phải chỉnh.

## Tường thành và đất xanh (0.21.0)
- `Kingdom.swift`: `BuildingKind.wall/gate/fortress` (giá, mở khóa, `maxCount`, `wallHPFactor`, thưởng sức mạnh). `Flow.swift`: máu thành chính cộng `wallHPFactor`; Pháo đài thuộc `shooters`.
- `WorldLocal.swift`: `LocalMap.greened()` được `LocalMaps.map(for:)` áp dụng cho mọi bản đồ (kể cả bản đồ thật 15 nước).
- `LocalView.swift`: bỏ `pad: 2`, `findSpot` quét cả bản đồ (tường/cổng dùng điểm vòng cách thành ~7 ô và nối nhau qua `wallCells`), `drawDefence` vẽ tường (đá), cổng (hai tháp + cửa gỗ), pháo đài (thành thu nhỏ). Chưa xem ảnh trên máy thật: nên kiểm tra hình tường/cổng và mật độ cây.

## Sửa theo phản hồi chơi thử (0.22.0)
- Nhà sập: nút nhà là `SKNode` ở (0,0) với hình đặt theo toạ độ bản đồ, nên xoay/xẹp cả nút làm nhà "bay". Dùng `topSprites` để xoay từng hình. Quy tắc: không bao giờ xoay hay scale nút công trình.
- Trận: `Battle.landing` = `marchSeconds - arrivalSeconds`. Thế giới và LocalView dùng `landing` để hiện quân; luật đánh dùng `fighting`.
- Thuộc địa: `buildTarget`/`controlCode` trong GameScene quyết định bản đồ nào bạn điều khiển; HUD ghi đè `army`, `villagers` bằng lính đóng và dân thuộc địa khi `onColony`.
- Chưa chơi thử trên máy thật: nên xem hành quân (Vua đi đầu), số máu nổi, vòng vũ khí của Vua nước máy, tự vận hành thuộc địa.

## 0.23.0
- Bờ tường không còn là công trình có hình riêng: `LocalView.syncWalls` vẽ lại cả dải mỗi khi tập ô tường đổi (chữ ký `wallSignature`), tự nối ô cạnh nhau bằng `landTileIndex`/`cliffTileIndex` của `Tilemap_color2`. Cổng thành tính là ô nối liền.
- Hành quân: `LocalBattle.t0` + giãn cách xuất hiện; `Overview.marchLine` là vạch đường. Chưa xem trên máy thật, có thể cần chỉnh cỡ lính và khoảng cách.
