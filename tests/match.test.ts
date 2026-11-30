import { describe, expect, it } from 'vitest';
import { MATCH_COUNTRIES, SPEED_LEVELS } from '../src/game/config';
import { createMatch } from '../src/game/match';

const CODES = ['FRA', 'ESP', 'GBR', 'DEU', 'ITA', 'POL', 'SWE', 'UKR', 'ROU', 'GRC'];

describe('thiết lập trận', () => {
  it('bốc đủ số nước, không trùng, mỗi mức Tốc độ đúng một nước', () => {
    for (let seed = 1; seed < 50; seed++) {
      const m = createMatch(seed, CODES);
      expect(m.countries).toHaveLength(MATCH_COUNTRIES);
      expect(new Set(m.countries.map((c) => c.code)).size).toBe(MATCH_COUNTRIES);
      expect(m.countries.map((c) => c.speed).sort((a, b) => a - b)).toEqual([...SPEED_LEVELS]);
      expect(m.countries.map((c) => c.code)).toContain(m.viewer);
    }
  });

  it('lượt sau chuyển sang nước khác', () => {
    for (let seed = 1; seed < 200; seed++) {
      const prev = CODES[seed % CODES.length];
      expect(createMatch(seed, CODES, prev).viewer).not.toBe(prev);
    }
  });

  it('cùng seed cho cùng kết quả', () => {
    expect(createMatch(42, CODES)).toEqual(createMatch(42, CODES));
  });
});
