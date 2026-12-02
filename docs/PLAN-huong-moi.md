# Kế hoạch hướng mới (từ nhánh main, 30/11/2026)

> Lịch sử (30/11/2026). Trạng thái hiện tại: xem `docs/STATUS.md`.

> Ghi chú: file này là kế hoạch một phiên khác đã ghi lên `main` lúc 21:45 ngày 30/11/2026, khi tưởng đã mất mã nguồn. Mã nguồn đầy đủ thực ra nằm ở nhánh `Live`/`AOE` (thư mục `src/`). Kế hoạch chính vẫn là `docs/PLAN.md`.

Cập nhật: 30/11/2026

## Hiện trạng
- Bản Europe-map Phaser đã khôi phục dạng build tại `recovered/` (mất source gốc).
- Luật đọc được từ code: 5 nước (Blue, Red, Yellow, Purple, Black); chuẩn bị 300s rồi chiến tranh, tổng 600s; kinh tế gỗ 50% / thịt 35% / vàng 15%; công nhân tối đa 30, lính tối đa 16; trận đấu cặp ngẫu nhiên (hành quân + đánh 25s), thắng thua theo tỉ lệ sức mạnh, bên thua bị loại; hết 600s thì tăng tốc x20; có minimap, goblin, nút tua x1 / Toàn cảnh / Ván mới.
- Hướng ban đầu (TikTok LIVE: tim, quà) đã bỏ. Hướng hiện tại: game thường, Online (người với người) hoặc Offline (vs bot), chế độ 1v1/2v2/3v3, điều khiển điện thoại bằng menu loại quân.
- Bản tay (De-Che-Tiny_BACKUP_2026-11-30.html) là bản gốc để làm nền, thêm tính năng từng bước có duyệt.

## Nguyên tắc
- Mọi thứ phải nằm trên GitHub; không để code chỉ nằm trong chat/artifact.
- Thêm tính năng từng bước, mỗi bước user duyệt; giữ bản gốc nguyên vẹn.
- Giữ những gì đã làm (tường, pháo đài, thợ xây, bot), chỉ bỏ phần live (quà, tim, người xem).

## Việc cần làm
1. [ ] Chốt nền: tiếp tục từ bản Europe-map (cần source) hay bản backup De-Che-Tiny. User quyết.
2. [ ] Tìm lại source Europe-map (chat/phiên Claude Code cũ, máy user) và đẩy lên repo; nếu không có thì tách từ `recovered/game-code-only.min.js` thành source đọc được (prettier + đặt tên lại).
3. [ ] Dựng project Vite + TypeScript + Phaser trong repo (`src/`, `package.json`), asset giải nén từ `Resources/`.
4. [ ] Menu: đăng nhập, chọn Online/Offline, chế độ 1v1/2v2/3v3.
5. [ ] Offline vs bot (bản đầu tiên chạy được).
6. [ ] Điều khiển điện thoại: menu chọn loại quân hoặc chọn tất cả.
7. [ ] Đóng gói iOS: bọc web thành app, build IPA không ký, cài qua SideStore, giao diện sắc nét.
8. [ ] Online: server Cloudflare (làm sau).
9. [ ] Mỗi mốc: commit + push, ghi vào file này.
