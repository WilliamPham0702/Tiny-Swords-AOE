import { describe, expect, it } from 'vitest';
import { mulberry32 } from '../src/game/rng';
import { LocalSim, type SimGrid } from '../src/game/units';

// Lưới 24x20: nửa trái (cột < 12) là nước mình, nửa phải là nước láng giềng, đi được hết.
const grid: SimGrid = {
  cols: 24,
  rows: 20,
  step: (c, r, c2, r2) => c >= 0 && r >= 0 && c2 >= 0 && r2 >= 0 && c < 24 && c2 < 24 && r < 20 && r2 < 20,
  own: (c, r) => c >= 0 && c < 12 && r >= 0 && r < 20,
};
const castle = { col: 5, row: 8 };

function run(sim: LocalSim, seconds: number, war = false, each?: () => void) {
  for (let t = 0; t < seconds; t += 0.1) {
    sim.step(0.1, war);
    each?.();
  }
}

describe('lính, quái, thú trên bản đồ riêng', () => {
  it('lính tuần tra khắp lãnh thổ, không đứng một chỗ, không sang nước khác', () => {
    const sim = new LocalSim(grid, castle, mulberry32(3));
    for (let i = 0; i < 6; i++) sim.addSoldier(i % 2 ? 'Archer' : 'Warrior');
    const start = sim.soldiers.map((u) => ({ x: u.x, y: u.y }));
    let outside = 0;
    run(sim, 90, false, () => {
      for (const u of sim.soldiers) if (u.x >= 12) outside++;
    });
    expect(outside).toBe(0);
    const moved = sim.soldiers.filter((u, i) => Math.hypot(u.x - start[i].x, u.y - start[i].y) > 2).length;
    expect(moved).toBeGreaterThanOrEqual(4);
  });

  it('thấy quái thì bật chế độ chiến đấu và hạ quái', () => {
    const sim = new LocalSim(grid, castle, mulberry32(5));
    for (let i = 0; i < 4; i++) sim.addSoldier('Warrior');
    sim.addGoblin(7, 9);
    let sawPk = false;
    run(sim, 20, false, () => {
      if (sim.soldiers.some((u) => u.pk)) sawPk = true;
    });
    expect(sawPk).toBe(true);
    expect(sim.kills).toBeGreaterThanOrEqual(1);
  });

  it('quái đánh lính làm lính mất máu; cừu không đánh ai', () => {
    const sim = new LocalSim(grid, castle, mulberry32(9));
    const s = sim.addSoldier('Warrior');
    for (let i = 0; i < 6; i++) sim.addSheep(5, 9);
    run(sim, 30);
    expect(s.hp).toBe(s.maxHp);
    sim.addGoblin(Math.floor(s.x), Math.floor(s.y));
    let minHp = s.hp;
    run(sim, 5, false, () => (minHp = Math.min(minHp, s.hp)));
    expect(minHp).toBeLessThan(s.maxHp);
  });

  it('có chiến tranh thì lính tập hợp trước thành', () => {
    const sim = new LocalSim(grid, castle, mulberry32(11));
    for (let i = 0; i < 8; i++) sim.addSoldier('Lancer');
    run(sim, 40);
    run(sim, 20, true);
    for (const u of sim.soldiers) {
      expect(u.state).toBe('gather');
      expect(Math.hypot(u.x - (castle.col + 0.5), u.y - (castle.row + 2))).toBeLessThan(5);
    }
  });
});
