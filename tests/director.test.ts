import { describe, expect, it } from 'vitest';
import { CameraDirector, MANUAL_HOLD, VISIT_EVERY, VISIT_FOR } from '../src/game/director';
import { MatchFlow } from '../src/game/flow';
import { createMatch } from '../src/game/match';
import { mulberry32 } from '../src/game/rng';
import { PLAYABLE } from '../src/map/europe';

const setup = createMatch(11, PLAYABLE.map((p) => p.code));
const newFlow = () => new MatchFlow(setup, () => 40, mulberry32(5));

describe('camera tự động', () => {
  it('bám nước người xem, định kỳ lướt sang 4 nước kia rồi quay về', () => {
    const flow = newFlow();
    const d = new CameraDirector();
    const seen = new Set<string>();
    let homeAfterVisit = false;
    let wasAway = false;
    for (let t = 0; t < VISIT_EVERY * 4 + VISIT_FOR + 1; t += 0.5) {
      flow.advance(0.5);
      const target = d.update(0.5, flow)!;
      expect(target.kind).toBe('country');
      if (target.kind !== 'country') continue;
      seen.add(target.code);
      if (target.code !== setup.viewer) wasAway = true;
      else if (wasAway) homeAfterVisit = true;
    }
    expect(seen.size).toBe(5);
    expect(homeAfterVisit).toBe(true);
  });

  it('chạm thẻ thì giữ nước đó một lúc rồi tự động lại', () => {
    const flow = newFlow();
    const d = new CameraDirector();
    const other = setup.countries.find((c) => c.code !== setup.viewer)!.code;
    d.takeManual({ kind: 'country', code: other });
    expect(d.update(1, flow)).toEqual({ kind: 'country', code: other });
    expect(d.update(MANUAL_HOLD, flow)).toEqual({ kind: 'country', code: setup.viewer });
  });

  it('nước người xem bị đánh thì camera theo trận đánh', () => {
    const flow = newFlow();
    const d = new CameraDirector();
    while (flow.phase === 'prep') flow.advance(1);
    for (let i = 0; i < 200 && !(flow.battle && flow.battle.defender === setup.viewer); i++) flow.advance(0.5);
    if (flow.battle?.defender === setup.viewer) expect(d.update(0.1, flow)).toEqual({ kind: 'battle' });
  });
});
