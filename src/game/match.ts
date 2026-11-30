import { SPEED_LEVELS } from './config';
import { mulberry32, shuffle } from './rng';

export interface MatchSetup {
  seed: number;
  /** Tốc độ (%) của nước theo id 0..4. */
  speeds: number[];
  /** Nước nhận tương tác của người xem. */
  viewerCountry: number;
}

/**
 * Tạo thiết lập một trận: xáo 5 mức Tốc độ cho 5 nước và chọn ngẫu nhiên 1 nước cho người xem.
 * `previousViewer` để lượt sau chuyển sang nước khác (PLAN mục 3).
 */
export function createMatch(seed: number, previousViewer?: number): MatchSetup {
  const rand = mulberry32(seed);
  const speeds = shuffle(SPEED_LEVELS, rand);
  const choices = [0, 1, 2, 3, 4].filter((id) => id !== previousViewer);
  const viewerCountry = choices[Math.floor(rand() * choices.length)];
  return { seed, speeds, viewerCountry };
}
