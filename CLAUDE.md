# Hướng dẫn cho Claude (đọc trước khi làm)

- Dự án: game Tiny-Swords-AOE cho iOS (Swift + SpriteKit) trong `ios/`. Bản web cũ (Phaser) ở `src/`, đang tạm dừng.
- **Đọc `docs/STATUS.md` trước tiên:** trạng thái thật, luật game đã chốt, quy tắc làm việc, việc còn mở. `docs/PLAN.md` phần lớn là lịch sử thời bản web/TikTok LIVE.
- Trả lời người dùng bằng **tiếng Việt**.
- Nhánh làm việc `AOE`. **Không bao giờ sửa nhánh `Live`.** `main` chỉ đổi qua PR từ `AOE`.
- Xong mỗi phần:
  1. Tăng `MARKETING_VERSION` trong `ios/project.yml`.
  2. Commit, rồi đẩy lên `AOE`.
  3. Chờ CI `iOS` xanh.
  4. Xem ảnh trên nhánh `ci-screens`.
  5. Tạo PR `AOE` → `main` bằng `gh api` và tự merge.
  6. Gửi IPA tên `TinySwordsAOE-v<version>-b<build>.ipa`, lấy version và build từ `update.json` trên `ci-screens`.
- Máy Claude không có Swift/Xcode: mọi build và `swift test` chạy trên GitHub Actions macOS.
- Khi thêm hoặc đổi luật game, cập nhật `docs/STATUS.md` trong cùng commit.
