import { describe, expect, it } from 'vitest';
import { LOSE_SPEEDUP, MATCH_SECONDS } from '../src/game/config';
import { MatchFlow, type FlowEvent } from '../src/game/flow';
import { createMatch } from '../src/game/match';
import { mulberry32 } from '../src/game/rng';
import { PLAYABLE } from '../src/map/europe';

const codes = PLAYABLE.map((p) => p.code);

function run(seed: number, tiles = 60) {
  const setup = createMatch(seed, codes);
  const flow = new MatchFlow(setup, () => tiles, mulberry32(seed + 1));
  const events: FlowEvent[] = [];
  let real = 0;
  while (flow.phase !== 'over' && real < 4 * MATCH_SECONDS) {
    events.push(...flow.advance(1 / 30));
    real += 1 / 30;
  }
  return { setup, flow, events, real };
}

describe('diễn biến trận', () => {
  it('chỉ đánh nhau sau giai đoạn chuẩn bị, từng lượt một', () => {
    const { flow, events } = run(7);
    expect(flow.phase).toBe('over');
    const ends = events.filter((e) => e.type === 'battle-end');
    expect(ends).toHaveLength(4);
    let open = 0;
    for (const e of events) {
      if (e.type === 'battle') {
        expect(open).toBe(0);
        expect(e.battle.attacker).not.toBe(e.battle.defender);
        open++;
      }
      if (e.type === 'battle-end') open--;
    }
    expect(events[0].type).toBe('war');
    expect(flow.alive).toEqual([flow.winner]);
    expect(flow.eliminated).toHaveLength(4);
  });

  it('người xem thua thì game tăng tốc, thắng khi là nước cuối cùng', () => {
    let sawLoss = false;
    let sawWin = false;
    for (let seed = 1; seed < 60 && !(sawLoss && sawWin); seed++) {
      const { setup, flow, events, real } = run(seed);
      const over = events.find((e) => e.type === 'over');
      expect(over && over.type === 'over' && over.viewerWon).toBe(flow.winner === setup.viewer);
      const lostAt = flow.eliminated.indexOf(setup.viewer);
      if (lostAt >= 0 && lostAt < 3) {
        sawLoss = true;
        expect(events.some((e) => e.type === 'speedup' && e.factor === LOSE_SPEEDUP)).toBe(true);
        expect(flow.timeScale).toBe(LOSE_SPEEDUP);
        expect(real).toBeLessThan(MATCH_SECONDS);
      }
      if (flow.winner === setup.viewer) {
        sawWin = true;
        expect(flow.timeScale).toBe(1);
      }
    }
    expect(sawLoss && sawWin).toBe(true);
  });

  it('hết giờ mà còn nhiều nước thì tua nhanh, đánh tiếp tới khi còn 1 nước', () => {
    let sawOvertime = false;
    for (let seed = 1; seed <= 8; seed++) {
      const { flow, events } = run(seed, 800);
      if (events.some((e) => e.type === 'speedup' && e.reason === 'overtime')) sawOvertime = true;
      expect(flow.phase).toBe('over');
      expect(flow.time).toBeGreaterThan(MATCH_SECONDS);
      const speedups = events.filter((e) => e.type === 'speedup');
      // Chỉ tăng tốc một lần: do người xem thua trước, hoặc do hết giờ.
      expect(speedups).toHaveLength(1);
      expect(flow.timeScale).toBe(LOSE_SPEEDUP);
      expect(flow.alive).toEqual([flow.winner]);
      expect(flow.eliminated).toHaveLength(4);
    }
    expect(sawOvertime).toBe(true);
  });

  it('tài nguyên, thợ, nhà, lính tăng dần trong giai đoạn chuẩn bị, nước nhanh hơn có nhiều hơn', () => {
    const flow = new MatchFlow(createMatch(7, codes), () => 60, mulberry32(8));
    flow.advance(299);
    const list = flow.setup.countries.map((c) => ({ speed: c.speed, e: flow.economy[c.code] }));
    for (const { e } of list) {
      expect(e.wood).toBeGreaterThan(100);
      expect(e.workers).toBeGreaterThan(4);
      expect(e.houses).toBeGreaterThan(1);
      expect(e.soldiers).toBeGreaterThan(5);
    }
    const slow = list.reduce((a, b) => (b.speed < a.speed ? b : a));
    const fast = list.reduce((a, b) => (b.speed > a.speed ? b : a));
    expect(fast.e.wood).toBeGreaterThan(slow.e.wood);
  });
});
