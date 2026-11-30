// Lính, quái, thú trên bản đồ riêng của một nước (PLAN mục 7). Không phụ thuộc Phaser để kiểm thử được.
//
// - Lính tuần tra khắp lãnh thổ nước mình, không đứng một chỗ, không đi sang nước khác.
// - Thấy nguy hiểm (quái trong tầm nhìn) thì bật chế độ chiến đấu (PK): đuổi đánh, khi đó được
//   đuổi qua biên giới nhưng không quá xa thành. Hết nguy hiểm thì tắt PK, quay về tuần tra.
// - Có chiến tranh (nước mình đang đánh hoặc bị đánh) thì tập hợp trước thành chính.
// - Quái (goblin) quanh trại của nó, thấy lính thì đánh. Thú (cừu) chỉ đi lang thang, không đánh ai.
// Tọa độ tính theo ô (số thực), ô (c, r) có tâm ở (c + 0.5, r + 0.5).

export type UnitKind = 'soldier' | 'goblin' | 'sheep';
export type SoldierType = 'Warrior' | 'Archer' | 'Lancer';
export type UnitState = 'patrol' | 'rest' | 'fight' | 'gather' | 'dead';

export interface SimUnit {
  id: number;
  kind: UnitKind;
  type: SoldierType | null;
  x: number;
  y: number;
  hp: number;
  maxHp: number;
  state: UnitState;
  /** Chế độ chiến đấu: đang đánh, được đi ra khỏi lãnh thổ. */
  pk: boolean;
  /** Đơn vị đang đánh (id). */
  target: number | null;
  /** Các điểm còn phải đi (tọa độ tâm ô). */
  path: Array<{ x: number; y: number }>;
  /** Giây còn nghỉ (rest) hoặc chờ hồi sinh (dead). */
  wait: number;
  /** Giây tới cú đánh kế tiếp. */
  cooldown: number;
  /** Giây còn lại của động tác đánh (để vẽ). */
  swing: number;
  /** Hướng nhìn: true = sang trái. */
  faceLeft: boolean;
  moving: boolean;
  /** Nhà: trại quái, chỗ thả cừu, hoặc thành (lính). */
  home: { x: number; y: number };
}

export interface SimGrid {
  cols: number;
  rows: number;
  /** Đi được từ ô này sang ô kề. */
  step(c: number, r: number, c2: number, r2: number): boolean;
  /** Ô thuộc lãnh thổ nước mình (lính tuần tra được). */
  own(c: number, r: number): boolean;
}

/** Thông số (đơn vị ô, giây). */
export const SIM = {
  soldierSpeed: 1.3,
  chaseSpeed: 1.8,
  goblinSpeed: 1.1,
  sheepSpeed: 0.45,
  /** Tầm nhìn của lính: thấy quái trong tầm này thì bật PK. */
  sight: 3.5,
  goblinSight: 2.5,
  reach: 0.75,
  archerReach: 2.6,
  /** Lính PK được đuổi xa thành tối đa bấy nhiêu ô. */
  leash: 9,
  goblinLeash: 5,
  soldierHp: 100,
  goblinHp: 60,
  soldierHit: 12,
  goblinHit: 9,
  hitEvery: 0.9,
  regen: 4,
  soldierRespawn: 15,
  goblinRespawn: 25,
} as const;

const dist = (a: { x: number; y: number }, b: { x: number; y: number }) => Math.hypot(a.x - b.x, a.y - b.y);
const cell = (v: number) => Math.floor(v);

export class LocalSim {
  units: SimUnit[] = [];
  /** Tổng số quái lính đã hạ (để hiện thông báo). */
  kills = 0;
  private nextId = 1;
  private ownCells: Array<{ c: number; r: number }> = [];

  constructor(
    private readonly grid: SimGrid,
    /** Ô trước cửa thành chính. */
    readonly castle: { col: number; row: number },
    private readonly rand: () => number,
  ) {
    for (let r = 0; r < grid.rows; r++) for (let c = 0; c < grid.cols; c++) if (grid.own(c, r)) this.ownCells.push({ c, r });
  }

  get soldiers(): SimUnit[] {
    return this.units.filter((u) => u.kind === 'soldier');
  }

  private make(kind: UnitKind, type: SoldierType | null, x: number, y: number, hp: number): SimUnit {
    const u: SimUnit = {
      id: this.nextId++,
      kind,
      type,
      x,
      y,
      hp,
      maxHp: hp,
      state: 'rest',
      pk: false,
      target: null,
      path: [],
      wait: this.rand() * 2,
      cooldown: 0,
      swing: 0,
      faceLeft: false,
      moving: false,
      home: { x, y },
    };
    this.units.push(u);
    return u;
  }

  addSoldier(type: SoldierType): SimUnit {
    const a = this.rand() * Math.PI * 2;
    const u = this.make('soldier', type, this.castle.col + 0.5 + Math.cos(a) * 1.5, this.castle.row + 1.5 + Math.sin(a) * 0.8, SIM.soldierHp);
    u.home = { x: this.castle.col + 0.5, y: this.castle.row + 1.5 };
    return u;
  }

  /** Bớt một lính (khi nước mất lính). */
  removeSoldier(): void {
    const i = this.units.findIndex((u) => u.kind === 'soldier');
    if (i >= 0) this.units.splice(i, 1);
  }

  addGoblin(col: number, row: number): SimUnit {
    return this.make('goblin', null, col + 0.5 + (this.rand() - 0.5), row + 0.5 + (this.rand() - 0.5), SIM.goblinHp);
  }

  addSheep(col: number, row: number): SimUnit {
    return this.make('sheep', null, col + 0.5 + (this.rand() - 0.5) * 1.5, row + 0.5 + (this.rand() - 0.5), 1);
  }

  /** Bước mô phỏng. `war`: nước này đang trong một lượt đánh (tập hợp trước thành). */
  step(dt: number, war: boolean): void {
    for (const u of this.units) {
      u.swing = Math.max(0, u.swing - dt);
      u.cooldown = Math.max(0, u.cooldown - dt);
      u.moving = false;
      if (u.state === 'dead') {
        u.wait -= dt;
        if (u.wait <= 0) this.respawn(u);
        continue;
      }
      if (u.kind === 'sheep') this.stepSheep(u, dt);
      else if (u.kind === 'goblin') this.stepGoblin(u, dt);
      else this.stepSoldier(u, dt, war);
    }
  }

  private byId(id: number | null): SimUnit | undefined {
    return id == null ? undefined : this.units.find((u) => u.id === id && u.state !== 'dead');
  }

  private nearest(u: SimUnit, kind: UnitKind, range: number): SimUnit | undefined {
    let best: SimUnit | undefined;
    let bd = range;
    for (const o of this.units) {
      if (o.kind !== kind || o.state === 'dead') continue;
      const d = dist(u, o);
      if (d <= bd) {
        bd = d;
        best = o;
      }
    }
    return best;
  }

  private respawn(u: SimUnit): void {
    u.hp = u.maxHp;
    u.state = 'rest';
    u.wait = 1;
    u.pk = false;
    u.target = null;
    u.path = [];
    u.x = u.home.x;
    u.y = u.home.y;
  }

  /** Đi thẳng về phía p; trả về true nếu tới nơi. Không bước vào ô không đi được. */
  private moveTo(u: SimUnit, p: { x: number; y: number }, speed: number, dt: number, free = false): boolean {
    const d = dist(u, p);
    if (d < 0.05) return true;
    const s = Math.min(d, speed * dt);
    const nx = u.x + ((p.x - u.x) / d) * s;
    const ny = u.y + ((p.y - u.y) / d) * s;
    const c0 = cell(u.x);
    const r0 = cell(u.y);
    const c1 = cell(nx);
    const r1 = cell(ny);
    const ok =
      free ||
      (c0 === c1 && r0 === r1) ||
      (Math.abs(c1 - c0) + Math.abs(r1 - r0) === 1 && this.grid.step(c0, r0, c1, r1)) ||
      (Math.abs(c1 - c0) === 1 && Math.abs(r1 - r0) === 1 && this.grid.step(c0, r0, c1, r0) && this.grid.step(c1, r0, c1, r1));
    if (!ok) return true;
    if (Math.abs(nx - u.x) > 0.001) u.faceLeft = nx < u.x;
    u.x = nx;
    u.y = ny;
    u.moving = true;
    return s >= d - 1e-6;
  }

  private followPath(u: SimUnit, speed: number, dt: number): boolean {
    if (!u.path.length) return true;
    if (this.moveTo(u, u.path[0], speed, dt)) u.path.shift();
    return u.path.length === 0;
  }

  /** Đường đi theo ô (BFS) tới ô đích; rỗng nếu không tới được. */
  findPath(from: { x: number; y: number }, to: { c: number; r: number }): Array<{ x: number; y: number }> {
    const { cols, rows } = this.grid;
    const s = cell(from.y) * cols + cell(from.x);
    const g = to.r * cols + to.c;
    if (s === g) return [{ x: to.c + 0.5, y: to.r + 0.5 }];
    const prev = new Int32Array(cols * rows).fill(-1);
    prev[s] = s;
    const q = [s];
    for (let h = 0; h < q.length; h++) {
      const i = q[h];
      if (i === g) break;
      const c = i % cols;
      const r = (i - c) / cols;
      for (const [dc, dr] of [
        [1, 0],
        [-1, 0],
        [0, 1],
        [0, -1],
      ]) {
        const c2 = c + dc;
        const r2 = r + dr;
        if (c2 < 0 || r2 < 0 || c2 >= cols || r2 >= rows) continue;
        const j = r2 * cols + c2;
        if (prev[j] >= 0 || !this.grid.step(c, r, c2, r2)) continue;
        prev[j] = i;
        q.push(j);
      }
    }
    if (prev[g] < 0) return [];
    const out: Array<{ x: number; y: number }> = [];
    for (let i = g; i !== s; i = prev[i]) out.push({ x: (i % cols) + 0.5, y: Math.floor(i / cols) + 0.5 });
    return out.reverse();
  }

  private stepSheep(u: SimUnit, dt: number): void {
    if (u.path.length) {
      this.followPath(u, SIM.sheepSpeed, dt);
      return;
    }
    u.wait -= dt;
    if (u.wait > 0) return;
    u.wait = 2 + this.rand() * 4;
    const p = { x: u.home.x + (this.rand() - 0.5) * 3, y: u.home.y + (this.rand() - 0.5) * 2 };
    if (this.grid.step(cell(p.x), cell(p.y), cell(p.x), cell(p.y))) u.path = [p];
  }

  private attack(u: SimUnit, t: SimUnit, hit: number): void {
    if (u.cooldown > 0) return;
    u.cooldown = SIM.hitEvery;
    u.swing = 0.5;
    u.faceLeft = t.x < u.x;
    t.hp -= hit;
    if (t.hp <= 0) {
      t.hp = 0;
      t.state = 'dead';
      t.target = null;
      t.path = [];
      t.wait = t.kind === 'goblin' ? SIM.goblinRespawn : SIM.soldierRespawn;
      if (t.kind === 'goblin') this.kills++;
      u.target = null;
    }
  }

  private stepGoblin(u: SimUnit, dt: number): void {
    let t = this.byId(u.target);
    if (t && (dist(t, u.home) > SIM.goblinLeash + 2 || dist(u, u.home) > SIM.goblinLeash + 2)) t = undefined;
    if (!t) {
      const seen = this.nearest(u, 'soldier', SIM.goblinSight);
      if (seen && dist(seen, u.home) <= SIM.goblinLeash) t = seen;
    }
    u.target = t?.id ?? null;
    if (t) {
      u.state = 'fight';
      u.path = [];
      if (dist(u, t) > SIM.reach) this.moveTo(u, t, SIM.goblinSpeed, dt, true);
      else this.attack(u, t, SIM.goblinHit);
      return;
    }
    // Lang thang quanh trại.
    if (u.state === 'fight') {
      u.state = 'patrol';
      u.path = [u.home];
    }
    if (u.path.length) {
      this.followPath(u, SIM.goblinSpeed * 0.6, dt);
      return;
    }
    u.state = 'rest';
    u.wait -= dt;
    if (u.wait > 0) return;
    u.wait = 1.5 + this.rand() * 3;
    const p = { x: u.home.x + (this.rand() - 0.5) * 4, y: u.home.y + (this.rand() - 0.5) * 3 };
    if (this.grid.step(cell(p.x), cell(p.y), cell(p.x), cell(p.y))) {
      u.path = [p];
      u.state = 'patrol';
    }
  }

  private stepSoldier(u: SimUnit, dt: number, war: boolean): void {
    // Hồi máu khi không đánh.
    if (!u.pk) u.hp = Math.min(u.maxHp, u.hp + SIM.regen * dt);

    // Thấy nguy hiểm: bật PK.
    let t = this.byId(u.target);
    const castle = { x: this.castle.col + 0.5, y: this.castle.row + 1.5 };
    if (t && dist(t, castle) > SIM.leash) t = undefined;
    if (!t) {
      const seen = this.nearest(u, 'goblin', SIM.sight);
      if (seen && dist(seen, castle) <= SIM.leash) t = seen;
    }
    if (t) {
      u.pk = true;
      u.target = t.id;
      u.state = 'fight';
      u.path = [];
      const reach = u.type === 'Archer' ? SIM.archerReach : SIM.reach;
      if (dist(u, t) > reach) this.moveTo(u, t, SIM.chaseSpeed, dt, true);
      else this.attack(u, t, SIM.soldierHit);
      return;
    }
    if (u.pk) {
      // Hết nguy hiểm: tắt PK, về lãnh thổ.
      u.pk = false;
      u.target = null;
      u.state = 'rest';
      u.wait = 0.5;
      u.path = [];
    }

    // Chiến tranh: tập hợp trước thành.
    if (war) {
      if (u.state !== 'gather') {
        u.state = 'gather';
        const slot = this.soldiers.indexOf(u);
        const row = Math.floor(slot / 6);
        const col = (slot % 6) - 2.5;
        const spot = { c: Math.max(0, Math.min(this.grid.cols - 1, cell(castle.x + col))), r: Math.min(this.grid.rows - 1, cell(castle.y + 1 + row)) };
        u.path = this.findPath(u, spot);
      }
      this.followPath(u, SIM.soldierSpeed * 1.4, dt);
      if (!u.path.length) u.faceLeft = false;
      return;
    }
    if (u.state === 'gather') {
      u.state = 'rest';
      u.wait = this.rand() * 2;
    }

    // Tuần tra: đi tới một ô ngẫu nhiên trong lãnh thổ, nghỉ chốc lát rồi đi tiếp.
    if (u.state === 'patrol') {
      if (this.followPath(u, SIM.soldierSpeed, dt)) {
        u.state = 'rest';
        u.wait = 1 + this.rand() * 2.5;
      }
      return;
    }
    u.wait -= dt;
    if (u.wait > 0) return;
    // Về lãnh thổ nếu đang ở ngoài (sau khi đuổi quái).
    for (let tries = 0; tries < 6; tries++) {
      const goal = this.patrolGoal(u);
      if (!goal) break;
      const path = this.findPath(u, goal);
      if (path.length && path.every((p) => this.grid.own(cell(p.x), cell(p.y)) || !this.grid.own(cell(u.x), cell(u.y)))) {
        u.path = path;
        u.state = 'patrol';
        return;
      }
    }
    u.wait = 1;
  }

  /** Ô tuần tra kế tiếp: trong lãnh thổ, cách chỗ đang đứng 3-9 ô. */
  private patrolGoal(u: SimUnit): { c: number; r: number } | null {
    if (!this.ownCells.length) return null;
    for (let i = 0; i < 20; i++) {
      const p = this.ownCells[Math.floor(this.rand() * this.ownCells.length)];
      const d = Math.hypot(p.c + 0.5 - u.x, p.r + 0.5 - u.y);
      if (d >= 3 && d <= 9) return p;
    }
    return this.ownCells[Math.floor(this.rand() * this.ownCells.length)];
  }
}
