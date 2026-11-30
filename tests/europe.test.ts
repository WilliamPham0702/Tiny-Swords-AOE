import { describe, expect, it } from 'vitest';
import { LAYOUT_PORTRAIT_MAP } from './helpers';
import { buildEuropeMap, countryAt, findPath, isBuildable, isWalkable, PLAYABLE, Terrain } from '../src/map/europe';

describe('bản đồ châu Âu (Natural Earth)', () => {
  const map = buildEuropeMap();

  it('có 10 đến 15 nước chơi được, nước nào cũng có đất và thủ đô xây được', () => {
    expect(map.playable).toHaveLength(PLAYABLE.length);
    for (const c of map.playable) {
      expect(c.tiles).toBeGreaterThan(80);
      expect(countryAt(map, c.capitalTile.col, c.capitalTile.row)).toBe(c.index);
      expect(isBuildable(map, c.capitalTile.col, c.capitalTile.row)).toBe(true);
    }
  });

  it('có đủ các loại địa hình', () => {
    const seen = new Set(map.terrain);
    for (const t of [Terrain.Plain, Terrain.Forest, Terrain.Mountain, Terrain.River, Terrain.Lake, Terrain.Steppe, Terrain.Dry])
      expect(seen.has(t)).toBe(true);
  });

  it('mọi ô đi được nối liền nhau qua đất hoặc cầu', () => {
    const start = map.playable[0].capitalTile;
    const seen = new Uint8Array(map.cols * map.rows);
    const stack = [start];
    seen[start.row * map.cols + start.col] = 1;
    let count = 1;
    while (stack.length) {
      const { col, row } = stack.pop()!;
      for (const [dc, dr] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
        const c = col + dc;
        const r = row + dr;
        if (!isWalkable(map, c, r) || seen[r * map.cols + c]) continue;
        seen[r * map.cols + c] = 1;
        count++;
        stack.push({ col: c, row: r });
      }
    }
    let total = 0;
    for (let r = 0; r < map.rows; r++) for (let c = 0; c < map.cols; c++) if (isWalkable(map, c, r)) total++;
    expect(count).toBe(total);
  });

  it('mỗi nước chơi được vừa một màn hình iPhone mà lính vẫn đủ lớn', () => {
    for (const c of map.playable) {
      const w = (c.bounds.col1 - c.bounds.col0 + 3) * 64;
      const h = (c.bounds.row1 - c.bounds.row0 + 3) * 64;
      const zoom = Math.min(LAYOUT_PORTRAIT_MAP.w / w, LAYOUT_PORTRAIT_MAP.h / h);
      // Khung lính 192px; ở zoom 0,15 thân lính còn khoảng 10px trên màn 720px.
      expect(zoom, c.code).toBeGreaterThan(0.15);
    }
  });
});

describe('tìm đường', () => {
  const map = buildEuropeMap();
  it('quân đi bộ được giữa thủ đô mọi cặp nước chơi được', () => {
    const caps = map.playable;
    for (let i = 0; i < caps.length; i++)
      for (let j = i + 1; j < caps.length; j++) {
        const path = findPath(map, caps[i].capitalTile, caps[j].capitalTile);
        expect(path, `${caps[i].code}-${caps[j].code}`).not.toBeNull();
        for (const t of path!) expect(isWalkable(map, t.col, t.row)).toBe(true);
      }
  });
});
