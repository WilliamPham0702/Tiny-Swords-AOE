import { MATCH_COUNTRIES, SPEED_LEVELS, TEAM_COLORS, type TeamColor } from './config';
import { mulberry32, shuffle } from './rng';

export interface MatchCountry {
  /** Mã ADM0_A3 của nước thật. */
  code: string;
  color: TeamColor;
  /** Tốc độ (%). */
  speed: number;
}

export interface MatchSetup {
  seed: number;
  /** Các nước tham gia trận, theo thứ tự màu. */
  countries: MatchCountry[];
  /** Mã nước nhận tương tác của người xem. */
  viewer: string;
}

/**
 * Tạo một trận: bốc ngẫu nhiên MATCH_COUNTRIES nước từ danh sách chơi được, gán màu,
 * xáo các mức Tốc độ và chọn 1 nước cho người xem (khác nước của trận trước, PLAN mục 3).
 */
export function createMatch(seed: number, playableCodes: readonly string[], previousViewer?: string): MatchSetup {
  const rand = mulberry32(seed);
  const pool = shuffle(playableCodes, rand);
  // Đảm bảo có ít nhất một nước khác nước người xem trận trước.
  const picked = pool.slice(0, MATCH_COUNTRIES);
  const speeds = shuffle(SPEED_LEVELS, rand);
  const countries = picked.map((code, i) => ({ code, color: TEAM_COLORS[i], speed: speeds[i] }));
  const choices = picked.filter((c) => c !== previousViewer);
  const viewer = choices[Math.floor(rand() * choices.length)];
  return { seed, countries, viewer };
}
