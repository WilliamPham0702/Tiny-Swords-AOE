// Thông số trận lấy từ docs/PLAN.md mục 3 và 4. Đây là giá trị khởi đầu để thử nghiệm.

/** Số nước tham gia mỗi trận, bốc ngẫu nhiên từ 15 nước chơi được trong src/map/europe.ts. */
export const MATCH_COUNTRIES = 5;

/** Các mức Tốc độ (%), mỗi trận gán ngẫu nhiên cho 5 nước. */
export const SPEED_LEVELS = [90, 95, 100, 105, 110] as const;

/** Thời lượng một trận (giây, theo giờ game). */
export const MATCH_SECONDS = 10 * 60;

/** Giai đoạn chuẩn bị đầu trận: các nước gom tài nguyên, xây dựng, chưa đánh nhau. */
export const PREP_SECONDS = 5 * 60;

/** Khi nước của người xem bị loại, game chạy nhanh lên bấy nhiêu lần để kết thúc sớm. */
export const LOSE_SPEEDUP = 20;

/** Quân đi bao nhiêu ô mỗi giây ở Tốc độ 100%. */
export const MARCH_TILES_PER_SEC = 4;

/** Thời gian giao chiến khi quân tới nơi (giây). */
export const FIGHT_SECONDS = 25;

/** Sức mạnh khởi đầu và mức tăng mỗi giây chuẩn bị (nhân với Tốc độ %). */
export const BASE_STRENGTH = 100;
export const STRENGTH_PER_SEC = 1;

/** Kinh tế mỗi nước (giây game, Tốc độ 100%): thợ ban đầu, giây có thêm một thợ, sản lượng mỗi thợ mỗi giây. */
export const START_WORKERS = 4;
export const MAX_WORKERS = 30;
export const WORKER_EVERY = 15;
export const YIELD_PER_WORKER = { wood: 0.5, meat: 0.35, gold: 0.15 } as const;
/** Lính gác ban đầu, và cứ bấy nhiêu sức mạnh thêm thì có thêm một lính (tối đa MAX_SOLDIERS). */
export const START_SOLDIERS = 5;
export const STRENGTH_PER_SOLDIER = 25;
export const MAX_SOLDIERS = 16;
/** Gỗ cho mỗi căn nhà mới. */
export const WOOD_PER_HOUSE = 120;

/** Sau trận đánh, bên thắng mất bấy nhiêu phần sức mạnh của bên thua. */
export const BATTLE_ATTRITION = 0.35;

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
