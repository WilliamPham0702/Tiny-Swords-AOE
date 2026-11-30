import { describe, expect, it } from 'vitest';
import { SPEED_LEVELS } from '../src/game/config';
import { createMatch } from '../src/game/match';

describe('thiết lập trận', () => {
  it('gán đủ 5 mức Tốc độ, mỗi mức đúng một nước', () => {
    for (let seed = 1; seed < 50; seed++) {
      const m = createMatch(seed);
      expect([...m.speeds].sort((a, b) => a - b)).toEqual([...SPEED_LEVELS]);
      expect(m.viewerCountry).toBeGreaterThanOrEqual(0);
      expect(m.viewerCountry).toBeLessThan(5);
    }
  });

  it('lượt sau chuyển sang nước khác', () => {
    for (let seed = 1; seed < 200; seed++) {
      const prev = seed % 5;
      expect(createMatch(seed, prev).viewerCountry).not.toBe(prev);
    }
  });

  it('cùng seed cho cùng kết quả', () => {
    expect(createMatch(42)).toEqual(createMatch(42));
  });
});
