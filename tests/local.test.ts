import { describe, expect, it } from 'vitest';
import { PLAYABLE, Terrain } from '../src/map/europe';
import { Height, Owner, getLocalMap, hasLocalMap, localBuildable, localOwnerAt, localStep } from '../src/map/local';

describe('bản đồ riêng từng nước', () => {
  it('nước chơi được nào cũng có bản đồ riêng 24x32 ô', () => {
    for (const p of PLAYABLE) {
      expect(hasLocalMap(p.code), p.code).toBe(true);
      const m = getLocalMap(p.code);
      expect([m.cols, m.rows]).toEqual([24, 32]);
    }
  });

  it('thành chính nằm trên đất nước mình, có đủ chỗ quanh thành để xây', () => {
    for (const p of PLAYABLE) {
      const m = getLocalMap(p.code);
      const { col, row } = m.capital;
      expect(localBuildable(m, col, row), p.code).toBe(true);
      let room = 0;
      for (let r = row - 4; r <= row + 4; r++) for (let c = col - 5; c <= col + 5; c++) if (localBuildable(m, c, r)) room++;
      expect(room, p.code).toBeGreaterThan(45);
    }
  });

  it('phần lớn khung là đất của nước mình, có rừng và tài nguyên', () => {
    for (const p of PLAYABLE) {
      const m = getLocalMap(p.code);
      let own = 0;
      let forest = 0;
      for (let r = 0; r < m.rows; r++)
        for (let c = 0; c < m.cols; c++) {
          if (localOwnerAt(m, c, r) === Owner.Own) own++;
          if (m.terrain[r * m.cols + c] === Terrain.Forest) forest++;
        }
      expect(own, p.code).toBeGreaterThan(m.cols * m.rows * 0.5);
      expect(forest, p.code).toBeGreaterThan(20);
    }
  });

  it('ít nhất 80% đất liền của nước mình là đất bằng để xây, còn lại là rừng, núi, sông hồ', () => {
    for (const p of PLAYABLE) {
      const m = getLocalMap(p.code);
      let land = 0;
      let flat = 0;
      for (let r = 0; r < m.rows; r++)
        for (let c = 0; c < m.cols; c++) {
          const t = m.terrain[r * m.cols + c];
          if (localOwnerAt(m, c, r) !== Owner.Own || t === Terrain.Sea) continue;
          land++;
          const h = m.height[r * m.cols + c];
          if ((t === Terrain.Plain || t === Terrain.Dry || t === Terrain.Steppe) && (h === Height.Low || h === Height.High)) flat++;
        }
      expect(flat / land, p.code).toBeGreaterThanOrEqual(0.8);
      expect(flat / land, p.code).toBeLessThan(0.95);
    }
  });

  it('2,5D: có cao nguyên, mỗi cao nguyên có bậc thang, vách đá nằm ngay dưới mép cao nguyên', () => {
    for (const p of PLAYABLE) {
      const m = getLocalMap(p.code);
      let high = 0;
      let stairs = 0;
      for (let r = 0; r < m.rows; r++)
        for (let c = 0; c < m.cols; c++) {
          const h = m.height[r * m.cols + c];
          if (h === Height.High) high++;
          if (h === Height.Stairs) stairs++;
          if (h === Height.Cliff || h === Height.Stairs) expect(m.height[(r - 1) * m.cols + c], `${p.code} ${c},${r}`).toBe(Height.High);
        }
      expect(high, p.code).toBeGreaterThan(8);
      expect(stairs, p.code).toBeGreaterThan(0);
    }
  });

  it('đất liền của nước mình nối về thành chính (qua cầu nếu có sông)', () => {
    for (const p of PLAYABLE) {
      const m = getLocalMap(p.code);
      const seen = new Uint8Array(m.cols * m.rows);
      const stack = [m.capital];
      seen[m.capital.row * m.cols + m.capital.col] = 1;
      while (stack.length) {
        const { col, row } = stack.pop()!;
        for (const [dc, dr] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
          const c = col + dc;
          const r = row + dr;
          if (!localStep(m, col, row, c, r) || seen[r * m.cols + c]) continue;
          seen[r * m.cols + c] = 1;
          stack.push({ col: c, row: r });
        }
      }
      let own = 0;
      let reached = 0;
      for (let r = 0; r < m.rows; r++)
        for (let c = 0; c < m.cols; c++)
          if (localBuildable(m, c, r)) {
            own++;
            if (seen[r * m.cols + c]) reached++;
          }
      // Đảo nhỏ ngoài biển được phép tách riêng.
      expect(reached / own, p.code).toBeGreaterThan(0.85);
    }
  });
});

describe('màn hình mặc định của bản đồ nước', () => {
  it('giữa màn hình (quanh thành) là đất trống để xây: không rừng, núi, cao nguyên', () => {
    for (const p of PLAYABLE) {
      const m = getLocalMap(p.code);
      const { col, row } = m.capital;
      let bad = 0;
      let total = 0;
      for (let r = row - 6; r <= row + 8; r++)
        for (let c = col - 5; c <= col + 5; c++) {
          total++;
          const t = m.terrain[r * m.cols + c];
          if (t === Terrain.Forest || t === Terrain.Mountain || m.height[r * m.cols + c] !== Height.Low) bad++;
        }
      expect(bad, p.code).toBe(0);
      expect(total).toBe(165);
    }
  });
});
