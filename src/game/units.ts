// Lính, quái, thú trên bản đồ riêng của một nước (PLAN mục 7). Không phụ thuộc Phaser để kiểm thử được.
//
// - Lính tuần tra khắp lãnh thổ nước mình, không đứng một chỗ, không đi sang nước khác.
// - Thấy nguy hiểm (quái trong tầm nhìn) thì bật chế độ chiến đấu (PK): đuổi đánh, khi đó được
//   đuổi qua biên giới nhưng không quá xa thành. Hết nguy hiểm thì tắt PK, quay về tuần tra.
// - Có chiến tranh (nước mình đang đánh hoặc bị đánh) thì tập hợp trước thành chính.
// - Quái (goblin) quanh trại của nó, thấy lính thì đánh. Thú (cừu) chỉ đi lang thang, không đánh ai.
// - Mỗi nước có một Vua (một loại lính, vẽ to gấp đôi). Máu và sức mạnh bằng sức mạnh cả nước. Vua đi
//   quanh thành, có lúc đứng trước cổng, có lúc lên tường thành. Lính thường đi gần Vua thì theo hộ tống.
// Tọa độ tính theo ô (số thực), ô (c, r) có tâm ở (c + 0.5, r + 0.5).

export type UnitKind = 'soldier' | 'goblin' | 'sheep' | 'king';
export type SoldierType = 'Warrior' | 'Archer' | 'Lancer';
export type UnitState = 'patrol' | 'rest' | 'fight' | 'gather' | 'escort' | 'dead';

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
  /** Lính: giây còn phải chờ trước khi được hộ tống Vua lần nữa. */
  escortCd: number;
  /** Vua: đang đứng trên tường thành (vẽ đè lên thành). */
  onWall: boolean;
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
  kingSpeed: 0.7,
  /** Máu Vua = sức mạnh nước x hệ số này; sát thương mỗi đòn = sức mạnh x kingHitPerStrength. */
  kingHpPerStrength: 10,
  kingHitPerStrength: 0.3,
  /** Vua chỉ đi trong bán kính này quanh cổng thành, đánh quái trong tầm này. */
  kingRoam: 3,
  kingSight: 3,
  /** Lính cách Vua dưới khoảng này thì theo hộ tống, tối đa escortMax lính, mỗi lượt escortFor giây. */
  escortRange: 2.5,
  escortMax: 6,
  escortFor: 25,
  escortCooldown: 20,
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
      escortCd: 0,
      onWall: false,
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

  /** Vua hiện tại (null khi chưa có hoặc nước đã bị loại). */
  get king(): SimUnit | undefined {
    return this.units.find((u) => u.kind === 'king');
  }

  /** Cổng thành: ô ngay trước thành. */
  private get gate(): { x: number; y: number } {
    return { x: this.castle.col + 0.5, y: this.castle.row + 1.5 };
  }

  /** Thêm Vua đứng trước cổng thành; máu và sức mạnh theo sức mạnh nước. */
  addKing(type: SoldierType, strength: number): SimUnit {
    const g = this.gate;
    const u = this.make('king', type, g.x, g.y + 0.3, Math.max(1, strength * SIM.kingHpPerStrength));
    u.home = { x: g.x, y: g.y + 0.3 };
    return u;
  }

  /** Cập nhật sức mạnh Vua theo sức mạnh nước (giữ nguyên tỉ lệ máu còn lại). */
  setKingStrength(strength: number): void {
    const k = this.king;
    if (!k) return;
    const max = Math.max(1, strength * SIM.kingHpPerStrength);
    k.hp = k.state === 'dead' ? 0 : (k.hp / k.maxHp) * max;
    k.maxHp = max;
  }

  /** Nước bị loại: Vua mất. */
  removeKing(): void {
    this.units = this.units.filter((u) => u.kind !== 'king');
    for (const u of this.units) if (u.state === 'escort') u.state = 'rest';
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
      else if (u.kind === 'king') this.stepKing(u, dt, war);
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
      t.onWall = false;
      if (t.kind === 'goblin') this.kills++;
      u.target = null;
    }
  }

  private stepGoblin(u: SimUnit, dt: number): void {
    let t = this.byId(u.target);
    if (t && (dist(t, u.home) > SIM.goblinLeash + 2 || dist(u, u.home) > SIM.goblinLeash + 2)) t = undefined;
    if (!t) {
      const seen = this.nearest(u, 'soldier', SIM.goblinSight) ?? this.nearest(u, 'king', SIM.goblinSight);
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

    // Hộ tống Vua: đi theo, đứng thành vòng quanh Vua (Vua trên tường thì đứng gác ở cổng).
    u.escortCd = Math.max(0, u.escortCd - dt);
    const king = this.king;
    const kingUp = king && king.state !== 'dead';
    if (u.state === 'escort') {
      u.wait -= dt;
      if (!kingUp || u.wait <= 0) {
        u.state = 'rest';
        u.wait = 0.5;
        u.escortCd = SIM.escortCooldown;
        u.path = [];
      } else {
        const guards = this.units.filter((o) => o.state === 'escort');
        const i = guards.indexOf(u);
        const a = (i / Math.max(1, guards.length)) * Math.PI * 2 + Math.PI / 2;
        const base = king!.onWall ? this.gate : king!;
        const r = king!.onWall ? 1.2 : 1.3;
        const slot = { x: base.x + Math.cos(a) * r, y: base.y + 0.4 + Math.sin(a) * r * 0.6 };
        if (dist(u, slot) > 0.15) this.moveTo(u, slot, dist(u, slot) > 2 ? SIM.soldierSpeed * 1.3 : SIM.soldierSpeed, dt, dist(u, base) < 3);
        else u.faceLeft = king!.faceLeft;
        return;
      }
    } else if (
      kingUp &&
      u.escortCd <= 0 &&
      dist(u, king!.onWall ? this.gate : king!) < SIM.escortRange &&
      this.units.filter((o) => o.state === 'escort').length < SIM.escortMax
    ) {
      u.state = 'escort';
      u.wait = SIM.escortFor;
      u.path = [];
      return;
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

  /**
   * Vua: đánh quái tới gần thành; chiến tranh thì đứng trước cổng chỉ huy; lúc thường đi dạo quanh cổng
   * hoặc lên tường thành đứng nhìn.
   */
  private stepKing(u: SimUnit, dt: number, war: boolean): void {
    u.hp = Math.min(u.maxHp, u.hp + u.maxHp * 0.01 * dt);
    const g = this.gate;
    let t = this.byId(u.target);
    if (t && dist(t, g) > SIM.kingRoam + 2) t = undefined;
    if (!t) {
      const seen = this.nearest(u, 'goblin', SIM.kingSight);
      if (seen && dist(seen, g) <= SIM.kingRoam + 2) t = seen;
    }
    if (t) {
      u.target = t.id;
      u.state = 'fight';
      u.path = [];
      u.onWall = false;
      const reach = u.type === 'Archer' ? SIM.archerReach : SIM.reach * 1.5;
      if (dist(u, t) > reach) this.moveTo(u, t, SIM.kingSpeed * 1.5, dt, true);
      else this.attack(u, t, (u.maxHp / SIM.kingHpPerStrength) * SIM.kingHitPerStrength);
      return;
    }
    u.target = null;
    if (u.state === 'fight') {
      u.state = 'rest';
      u.wait = 1;
    }
    if (war && !u.path.length && (u.onWall || dist(u, g) > 0.8)) u.path = this.kingRoute(u, { x: g.x, y: g.y + 0.4 });
    if (u.path.length) {
      u.state = 'patrol';
      const p = u.path[0];
      // Bước lên/xuống tường thành đi xuyên qua cổng (không theo ô đất).
      if (this.moveTo(u, p, SIM.kingSpeed, dt, true)) u.path.shift();
      u.onWall = u.y < this.castle.row + 0.95 && Math.abs(u.x - g.x) < 1.4;
      if (!u.path.length) {
        u.state = 'rest';
        u.wait = 3 + this.rand() * 5;
        u.faceLeft = this.rand() < 0.5;
      }
      return;
    }
    if (war) return;
    u.wait -= dt;
    if (u.wait > 0) return;
    // 1/3 số lần lên tường thành, còn lại đi dạo trước cổng.
    let goal: { x: number; y: number };
    if (this.rand() < 0.34) goal = { x: g.x + (this.rand() - 0.5) * 1.8, y: this.castle.row + 0.2 };
    else {
      goal = { x: g.x, y: g.y };
      for (let i = 0; i < 10; i++) {
        const a = this.rand() * Math.PI;
        const r = 0.8 + this.rand() * (SIM.kingRoam - 0.8);
        const p = { x: g.x + Math.cos(a) * r * 1.3, y: g.y + 0.2 + Math.sin(a) * r * 0.7 };
        if (this.grid.step(cell(p.x), cell(p.y), cell(p.x), cell(p.y))) {
          goal = p;
          break;
        }
      }
    }
    u.path = this.kingRoute(u, goal);
  }

  /** Đường đi của Vua: lên hay xuống tường thành thì đi qua cổng. */
  private kingRoute(u: SimUnit, goal: { x: number; y: number }): Array<{ x: number; y: number }> {
    const g = this.gate;
    const goalUp = goal.y < this.castle.row + 0.95;
    if (u.onWall === goalUp) return [goal];
    return [{ x: g.x, y: g.y - 0.1 }, goal];
  }
}
