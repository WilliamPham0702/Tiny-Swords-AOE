// Diễn biến một trận (PLAN mục 3), không phụ thuộc Phaser để kiểm thử được.
//
// 1. Chuẩn bị (PREP_SECONDS): 5 nước tự gom tài nguyên, xây dựng; sức mạnh tăng theo Tốc độ.
// 2. Chiến tranh: mỗi lượt bốc ngẫu nhiên 1 nước còn sống đi đánh 1 nước còn sống khác.
//    Quân hành quân tới thủ đô bên kia rồi giao chiến; bên thua bị loại. Xong lượt này mới tới lượt sau.
// 3. Hết trận khi chỉ còn 1 nước. Người xem thắng nếu nước của họ là nước cuối cùng.
//    Nếu nước người xem bị loại, game chạy nhanh LOSE_SPEEDUP lần để kết thúc sớm.
// 4. Hết MATCH_SECONDS mà còn nhiều nước: tua nhanh LOSE_SPEEDUP lần, đánh tiếp tới khi còn 1 nước.

import {
  BASE_STRENGTH,
  BATTLE_ATTRITION,
  FIGHT_SECONDS,
  LOSE_SPEEDUP,
  MAX_SOLDIERS,
  MAX_WORKERS,
  START_SOLDIERS,
  START_WORKERS,
  STRENGTH_PER_SOLDIER,
  WOOD_PER_HOUSE,
  WORKER_EVERY,
  YIELD_PER_WORKER,
  MARCH_TILES_PER_SEC,
  MATCH_SECONDS,
  PREP_SECONDS,
  STRENGTH_PER_SEC,
} from './config';
import type { MatchSetup } from './match';

export type Phase = 'prep' | 'war' | 'over';

/** Tài nguyên và dân số của một nước (hiện trên HUD khi xem nước đó). */
export interface Economy {
  wood: number;
  meat: number;
  gold: number;
  workers: number;
  houses: number;
  soldiers: number;
}

/** Nghỉ giữa hai lượt đánh (giây game). */
export const BATTLE_GAP = 3;

export interface Battle {
  attacker: string;
  defender: string;
  /** Số ô quân phải đi. */
  tiles: number;
  marchSeconds: number;
  fightSeconds: number;
  /** Giây game đã trôi qua kể từ lúc xuất quân. */
  elapsed: number;
}

export type FlowEvent =
  | { type: 'war' }
  | { type: 'battle'; battle: Battle }
  | { type: 'battle-end'; battle: Battle; winner: string; loser: string }
  | { type: 'speedup'; factor: number; reason: 'viewer-lost' | 'overtime' }
  | { type: 'over'; winner: string; viewerWon: boolean };

export class MatchFlow {
  phase: Phase = 'prep';
  /** Giây game đã trôi qua. */
  time = 0;
  /** Hệ số tốc độ game (1, hoặc LOSE_SPEEDUP khi người xem đã thua). */
  timeScale = 1;
  alive: string[];
  strength: Record<string, number> = {};
  economy: Record<string, Economy> = {};
  battle: Battle | null = null;
  winner: string | null = null;
  /** Thứ tự bị loại. */
  eliminated: string[] = [];
  private gap = 0;
  private speeds: Record<string, number> = {};

  constructor(
    readonly setup: MatchSetup,
    /** Số ô đường bộ giữa thủ đô hai nước. */
    private readonly travelTiles: (from: string, to: string) => number,
    private readonly rand: () => number,
  ) {
    this.alive = setup.countries.map((c) => c.code);
    for (const c of setup.countries) {
      this.strength[c.code] = BASE_STRENGTH;
      this.speeds[c.code] = c.speed;
      this.economy[c.code] = { wood: 0, meat: 0, gold: 0, workers: START_WORKERS, houses: 1, soldiers: START_SOLDIERS };
    }
  }

  get remaining(): number {
    return Math.max(0, MATCH_SECONDS - this.time);
  }

  /** Giây còn lại của giai đoạn chuẩn bị. */
  get prepRemaining(): number {
    return Math.max(0, PREP_SECONDS - this.time);
  }

  get viewerAlive(): boolean {
    return this.alive.includes(this.setup.viewer);
  }

  /** Chạy tiếp `realSeconds` giây thật (nhân với timeScale). */
  advance(realSeconds: number): FlowEvent[] {
    const events: FlowEvent[] = [];
    let left = realSeconds * this.timeScale;
    // Chia nhỏ bước để lúc tua nhanh vẫn không bỏ sót mốc.
    while (left > 0 && this.phase !== 'over') {
      const dt = Math.min(left, 0.25);
      left -= dt;
      this.step(dt, events); // hệ số tốc độ mới (nếu có) áp dụng từ lần gọi sau
    }
    return events;
  }

  private step(dt: number, events: FlowEvent[]): void {
    this.time += dt;
    for (const code of this.alive) {
      const k = this.speeds[code] / 100;
      this.strength[code] += STRENGTH_PER_SEC * k * dt;
      const e = this.economy[code];
      e.wood += e.workers * YIELD_PER_WORKER.wood * k * dt;
      e.meat += e.workers * YIELD_PER_WORKER.meat * k * dt;
      e.gold += e.workers * YIELD_PER_WORKER.gold * k * dt;
      e.workers = Math.min(MAX_WORKERS, START_WORKERS + Math.floor((this.time * k) / WORKER_EVERY));
      e.houses = 1 + Math.floor(e.wood / WOOD_PER_HOUSE);
      e.soldiers = Math.min(MAX_SOLDIERS, START_SOLDIERS + Math.floor((this.strength[code] - BASE_STRENGTH) / STRENGTH_PER_SOLDIER));
    }

    if (this.phase === 'prep') {
      if (this.time >= PREP_SECONDS) {
        this.phase = 'war';
        this.gap = BATTLE_GAP;
        events.push({ type: 'war' });
      }
      return;
    }

    if (this.time >= MATCH_SECONDS && this.timeScale === 1) {
      this.timeScale = LOSE_SPEEDUP;
      events.push({ type: 'speedup', factor: LOSE_SPEEDUP, reason: 'overtime' });
    }

    if (this.battle) {
      this.battle.elapsed += dt;
      if (this.battle.elapsed >= this.battle.marchSeconds + this.battle.fightSeconds) this.resolveBattle(events);
      return;
    }

    this.gap -= dt;
    if (this.gap <= 0) this.startBattle(events);
  }

  private pick<T>(list: readonly T[]): T {
    return list[Math.floor(this.rand() * list.length)];
  }

  private startBattle(events: FlowEvent[]): void {
    const attacker = this.pick(this.alive);
    const defender = this.pick(this.alive.filter((c) => c !== attacker));
    const tiles = this.travelTiles(attacker, defender);
    const marchSeconds = tiles / (MARCH_TILES_PER_SEC * (this.speeds[attacker] / 100));
    this.battle = { attacker, defender, tiles, marchSeconds, fightSeconds: FIGHT_SECONDS, elapsed: 0 };
    events.push({ type: 'battle', battle: this.battle });
  }

  private resolveBattle(events: FlowEvent[]): void {
    const b = this.battle!;
    this.battle = null;
    const sa = this.strength[b.attacker];
    const sd = this.strength[b.defender];
    const attackerWins = this.rand() < sa / (sa + sd);
    const winner = attackerWins ? b.attacker : b.defender;
    const loser = attackerWins ? b.defender : b.attacker;
    this.strength[winner] = Math.max(BASE_STRENGTH * 0.5, this.strength[winner] - this.strength[loser] * BATTLE_ATTRITION);
    this.alive = this.alive.filter((c) => c !== loser);
    this.economy[loser].soldiers = 0;
    this.eliminated.push(loser);
    this.gap = BATTLE_GAP;
    events.push({ type: 'battle-end', battle: b, winner, loser });

    if (this.alive.length === 1) {
      this.finish(this.alive[0], events);
      return;
    }
    if (loser === this.setup.viewer && this.timeScale === 1) {
      this.timeScale = LOSE_SPEEDUP;
      events.push({ type: 'speedup', factor: LOSE_SPEEDUP, reason: 'viewer-lost' });
    }
  }

  private finish(winner: string, events: FlowEvent[]): void {
    this.phase = 'over';
    this.winner = winner;
    this.battle = null;
    events.push({ type: 'over', winner, viewerWon: winner === this.setup.viewer });
  }
}
