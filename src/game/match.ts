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

/** Vị trí địa lý giữa các nước, để mỗi trận bốc các nước gần nhau. */
export interface MatchGeo {
  /** Hai nước giáp biên giới (hoặc cách một eo biển hẹp). */
  adjacent(a: string, b: string): boolean;
  /** Khoảng cách giữa hai thủ đô (đơn vị tùy ý). */
  distance(a: string, b: string): number;
}

/**
 * Bốc `n` nước gần nhau: bắt đầu từ một nước ngẫu nhiên, mỗi lần thêm một nước giáp biên giới
 * với nhóm đã chọn; hết nước giáp thì thêm nước có thủ đô gần nhóm nhất.
 */
export function pickNeighbors(pool: readonly string[], n: number, geo: MatchGeo, rand: () => number): string[] {
  const picked = [pool[Math.floor(rand() * pool.length)]];
  while (picked.length < n) {
    const rest = pool.filter((c) => !picked.includes(c));
    const touching = rest.filter((c) => picked.some((p) => geo.adjacent(p, c)));
    if (touching.length) {
      picked.push(touching[Math.floor(rand() * touching.length)]);
      continue;
    }
    const gap = (c: string) => Math.min(...picked.map((p) => geo.distance(p, c)));
    picked.push(rest.reduce((a, b) => (gap(b) < gap(a) ? b : a)));
  }
  return picked;
}

/**
 * Tạo một trận: bốc MATCH_COUNTRIES nước (gần nhau nếu có `geo`) từ danh sách chơi được, gán màu,
 * xáo các mức Tốc độ và chọn 1 nước cho người xem (khác nước của trận trước, PLAN mục 3).
 */
export function createMatch(seed: number, playableCodes: readonly string[], previousViewer?: string, geo?: MatchGeo): MatchSetup {
  const rand = mulberry32(seed);
  const pool = shuffle(playableCodes, rand);
  const picked = geo ? pickNeighbors(pool, MATCH_COUNTRIES, geo, rand) : pool.slice(0, MATCH_COUNTRIES);
  const speeds = shuffle(SPEED_LEVELS, rand);
  const countries = picked.map((code, i) => ({ code, color: TEAM_COLORS[i], speed: speeds[i] }));
  const choices = picked.filter((c) => c !== previousViewer);
  const viewer = choices[Math.floor(rand() * choices.length)];
  return { seed, countries, viewer };
}
