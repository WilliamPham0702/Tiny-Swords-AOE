import { describe, expect, it } from 'vitest';
import { MATCH_COUNTRIES, SPEED_LEVELS } from '../src/game/config';
import { createMatch, type MatchGeo } from '../src/game/match';
import { PLAYABLE, buildEuropeMap, playableNeighbors } from '../src/map/europe';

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

  it('5 nước trong trận là các nước gần nhau, phần lớn giáp biên giới', () => {
    const map = buildEuropeMap();
    const nb = playableNeighbors(map);
    const cap = new Map(map.playable.map((p) => [p.code, p.capitalTile]));
    const geo: MatchGeo = {
      adjacent: (a, b) => nb.get(a)!.has(b),
      distance: (a, b) => Math.hypot(cap.get(a)!.col - cap.get(b)!.col, cap.get(a)!.row - cap.get(b)!.row),
    };
    const all = PLAYABLE.map((p) => p.code);
    for (let seed = 1; seed < 100; seed++) {
      const codes = createMatch(seed, all, undefined, geo).countries.map((c) => c.code);
      expect(new Set(codes).size).toBe(MATCH_COUNTRIES);
      // Nước nào cũng giáp ít nhất một nước khác trong trận, trừ nhóm Bắc Âu (chỉ có 3 nước giáp nhau).
      const lonely = codes.filter((c) => !codes.some((o) => geo.adjacent(c, o)));
      expect(lonely.length, codes.join(',')).toBeLessThanOrEqual(1);
      // Không có hai nước xa nhau quá nửa châu Âu.
      for (const a of codes) for (const b of codes) expect(geo.distance(a, b), `${a}-${b}`).toBeLessThan(90);
    }
  });
});
