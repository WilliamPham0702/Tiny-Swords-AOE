// Thông số trận lấy từ docs/PLAN.md mục 3 và 4. Đây là giá trị khởi đầu để thử nghiệm.

/** Số nước tham gia mỗi trận (bốc từ danh sách chơi được trong src/map/europe.ts). Chờ chốt. */
export const MATCH_COUNTRIES = 5;

/** Các mức Tốc độ (%), mỗi trận gán ngẫu nhiên cho 5 nước. */
export const SPEED_LEVELS = [90, 95, 100, 105, 110] as const;

/** Thời lượng một trận (giây). */
export const MATCH_SECONDS = 10 * 60;

/** Mỗi like cộng bao nhiêu % Tốc độ, và cộng tối đa bao nhiêu. */
export const LIKE_SPEED_STEP = 0.1;
export const LIKE_SPEED_CAP = 10;

/** Gói tài nguyên. */
export const RESOURCE_PACK = { gold: 500, wood: 500, meat: 500 } as const;

/** Số lính mỗi gói donate. */
export const UNIT_PACK_SIZE = 10;
export const DONATABLE_UNITS = ['Warrior', 'Archer', 'Lancer', 'Monk'] as const;

/** Màu Tiny Swords gán cho 5 nước theo thứ tự id. */
export const TEAM_COLORS = ['Blue', 'Red', 'Yellow', 'Purple', 'Black'] as const;
export type TeamColor = (typeof TEAM_COLORS)[number];

/** Màu hiển thị (HUD, viền) tương ứng. */
export const TEAM_TINT: Record<TeamColor, number> = {
  Blue: 0x4a8fe7,
  Red: 0xe2504c,
  Yellow: 0xf2c14e,
  Purple: 0x9b6bd6,
  Black: 0x3b3b46,
};
