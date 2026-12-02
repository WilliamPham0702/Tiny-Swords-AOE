# Kế hoạch bản Swift (iOS) kèm web

> Lịch sử (30/11/2026). Trạng thái hiện tại: xem `docs/STATUS.md`.

Cập nhật: 30/11/2026 22:00. Nhánh làm việc: `AOE`. Bản cũ (Phaser, chơi kiểu TikTok live) đứng yên ở nhánh `Live`.

## Quyết định đã chốt
- Game thật sự, **bỏ hoàn toàn** cơ chế TikTok live (người xem, tim, quà, donate, nước của người xem).
- Nền tảng chính: **iOS, viết lại bằng Swift**, đồ hoạ cực đẹp và nét. Có thêm bản **web** để chơi kèm.
- Mọi thay đổi đẩy lên GitHub sau mỗi phần; PR tự merge vào `main`; không đụng `Live`.

## Công nghệ (đề xuất)
- Swift 6 + **SpriteKit** (2D, có sẵn trong iOS, mượt 60/120 Hz trên iPhone ProMotion) + SwiftUI cho menu, cài đặt.
- Dự án tạo bằng **XcodeGen** (`project.yml`) để không phải sửa file `.xcodeproj` bằng tay; build bằng `xcodebuild`.
- Tách 2 phần:
  - `GameCore` (Swift Package, logic thuần: bản đồ, kinh tế, lính, Vua, quái, AI, trận đấu). Không phụ thuộc giao diện, có kiểm thử `swift test`. Port từ `src/game/*.ts` và `src/map/*.ts` của bản Live.
  - `TinySwordsAOE` (app iOS): SpriteKit vẽ, điều khiển cảm ứng, âm thanh, rung.
- Bản web: giữ bản Phaser/TypeScript làm bản web, dùng chung dữ liệu bản đồ (`src/data/*.json`) và cùng luật chơi; luật mới viết ở `GameCore` thì chuyển sang TypeScript tương ứng (có kiểm thử đối chiếu cùng kết quả với cùng seed).

## Đồ hoạ nét
- Pixel art Tiny Swords vẽ theo **bội số nguyên** của điểm ảnh màn hình (iPhone @3x): ô 64 px ảnh gốc hiện 1:1 hoặc 2:1 điểm ảnh thật, không kéo giãn lẻ.
- `SKTexture.filteringMode = .nearest` cho mọi texture, gom ảnh thành **texture atlas** (ít lần vẽ, nhẹ máy).
- Camera chỉ dừng ở các mức phóng to làm tròn theo điểm ảnh; vị trí sprite làm tròn theo điểm ảnh để không rung, không nhòe.
- Hiệu ứng: `SKEmitterNode` (lửa, khói, lấp lánh), ánh sáng `SKLightNode` cho đuốc ban đêm, rung nhẹ (haptics) khi đánh.
- Khung an toàn tai thỏ, Dynamic Island; dọc là chính, hỗ trợ iPad.

## Cách chơi (đề xuất, chờ duyệt)
- Người chơi điều khiển **một nước**: xây nhà, gom tài nguyên, xuất lính, ra lệnh tấn công. Đối thủ là bot (Offline). Online người với người làm sau.
- Chế độ: 1v1, 2v2, 3v3 (từ kế hoạch `docs/PLAN-huong-moi.md`).
- Điều khiển điện thoại: chạm chọn công trình, menu chọn loại quân hoặc chọn tất cả, kéo để di chuyển camera.
- Giữ những gì đã có ở bản Live: bản đồ châu Âu thật, bản đồ riêng 2,5D từng nước, Vua, lính tuần tra/PK, quái, thú, tài nguyên.

## Build và thử
- Máy chủ của Claude chạy Linux, không có Xcode. Build iOS cần macOS: **GitHub Actions macOS** hoặc máy Mac của người dùng (đang chờ chọn).
- Mỗi lần đẩy: build, chạy `swift test` cho `GameCore`, chạy app trên **iOS Simulator** và chụp ảnh màn hình, xuất **IPA không ký** để cài bằng SideStore.
- Lên App Store / TestFlight cần tài khoản Apple Developer (99 USD/năm).

## Các bước
1. [ ] Chốt nơi build (GitHub Actions hay Mac).
2. [ ] Khung dự án: `project.yml`, app SpriteKit trống hiện bản đồ một nước bằng Tiny Swords, nét @3x. CI build + ảnh Simulator.
3. [ ] Port `GameCore` từ TypeScript (bản đồ, kinh tế, trận, lính, Vua) + kiểm thử.
4. [ ] Cảnh trận: bản đồ riêng 2,5D, công trình, lính, Vua, hiệu ứng.
5. [ ] Điều khiển của người chơi + bot.
6. [ ] Menu SwiftUI: chọn nước, chế độ, cài đặt.
7. [ ] Bản web tương ứng (Phaser) dùng chung dữ liệu và luật.
8. [ ] Online (server, làm sau).
