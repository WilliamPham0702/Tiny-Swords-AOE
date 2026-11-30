import { describe, expect, it } from 'vitest';
import { buildEuropeMap, isWalkable, landCounts, ownerAt } from '../src/map/europe';

describe('bản đồ châu Âu', () => {
  const map = buildEuropeMap();

  it('có đủ 5 nước, nước nào cũng có đất', () => {
    const counts = landCounts(map);
    expect(counts).toHaveLength(5);
    for (const n of counts) expect(n).toBeGreaterThan(100);
  });

  it('có Anh và Ireland nối vào đất liền bằng cầu', () => {
    expect(map.bridges.length).toBeGreaterThan(0);
    for (const b of map.bridges) expect(ownerAt(map, b.col, b.row)).toBe(-1);
  });

  it('nước lớn nhất không quá 2,5 lần nước nhỏ nhất', () => {
    const counts = landCounts(map);
    expect(Math.max(...counts) / Math.min(...counts)).toBeLessThan(2.5);
  });

  it('thủ đô nằm trên đất của chính nước đó', () => {
    for (const c of map.countries) expect(ownerAt(map, c.capital.col, c.capital.row)).toBe(c.id);
  });

  it('mọi ô đất nối liền nhau qua đất hoặc cầu (lính đi bộ tới được mọi nơi)', () => {
    const start = map.countries[0].capital;
    const seen = new Set<number>([start.row * map.cols + start.col]);
    const stack = [start];
    while (stack.length) {
      const { col, row } = stack.pop()!;
      for (const [dc, dr] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
        const c = col + dc;
        const r = row + dr;
        const k = r * map.cols + c;
        if (isWalkable(map, c, r) && !seen.has(k)) {
          seen.add(k);
          stack.push({ col: c, row: r });
        }
      }
    }
    const total = landCounts(map).reduce((a, b) => a + b, 0) + map.bridges.length;
    expect(seen.size).toBe(total);
  });

  it('mỗi nước giáp ít nhất một nước khác', () => {
    const neighbours = map.countries.map(() => new Set<number>());
    for (let r = 0; r < map.rows; r++)
      for (let c = 0; c < map.cols; c++) {
        const o = ownerAt(map, c, r);
        if (o < 0) continue;
        for (const [nc, nr] of [[c + 1, r], [c, r + 1]]) {
          const n = ownerAt(map, nc, nr);
          if (n >= 0 && n !== o) {
            neighbours[o].add(n);
            neighbours[n].add(o);
          }
        }
      }
    for (const s of neighbours) expect(s.size).toBeGreaterThan(0);
  });
});
