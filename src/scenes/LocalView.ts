// Bản đồ riêng của một nước trong trận: vùng lãnh thổ thật quanh thủ đô, có thành chính, nhà cửa,
// công trình, rừng, mỏ vàng, cừu, và vài người dân đi khai thác gỗ.

import Phaser from 'phaser';
import { BUILDINGS, TILE, attackKey, buildingKey, castleKey, houseKey, unitKey } from '../assets';
import { TEAM_TINT, type TeamColor } from '../game/config';
import { mulberry32 } from '../game/rng';
import { LocalSim, type SimUnit, type SoldierType } from '../game/units';
import { Terrain } from '../map/europe';
import {
  Owner,
  getLocalMap,
  Height,
  localBuildable,
  localHeightAt,
  localIsGround,
  localOwnerAt,
  localStep,
  localTerrainAt,
  localWalkable,
  type LocalMap,
} from '../map/local';
import { drawTerrainGrid, edgeBits } from './terrain';

type Obj = Phaser.GameObjects.GameObject & Phaser.GameObjects.Components.Visible;

/** Kích thước chân công trình (ô) để không đặt chồng lên nhau. */
const FOOTPRINT: Record<string, [number, number]> = {
  castle: [5, 3],
  house: [2, 2],
  Barracks: [3, 2],
  Archery: [3, 2],
  Tower: [2, 2],
  Monastery: [3, 3],
};

export interface LocalViewOptions {
  code: string;
  name: string;
  color: TeamColor;
  speed: number;
  viewer: boolean;
  /** Góc trên trái của bản đồ này trong thế giới (px). */
  ox: number;
  oy: number;
  /**
   * Ảnh dùng chung để vẽ sẵn cây, đá, bụi tĩnh của bản đồ đang xem (chỉ một bản đồ hiện một lúc).
   * Vẽ sẵn thành một ảnh thì mỗi khung hình chỉ vẽ một lần thay cho hơn nghìn cây, nhẹ cho iPhone.
   */
  staticLayer: Phaser.GameObjects.RenderTexture;
}

export class LocalView {
  readonly map: LocalMap;
  readonly ox: number;
  readonly oy: number;
  readonly code: string;
  private objects: Obj[] = [];
  /** Cây, đá, bụi tĩnh (không nằm trong danh sách vẽ, được vẽ sẵn vào staticLayer). */
  private statics: Phaser.GameObjects.Image[] = [];
  private castle!: Phaser.GameObjects.Image;
  private label!: Phaser.GameObjects.Text;
  private used = new Set<number>();
  private visible = true;
  /** Lính tuần tra, quái, cừu (logic ở src/game/units.ts). */
  readonly sim: LocalSim;
  private unitSprites = new Map<number, Phaser.GameObjects.Sprite>();
  private hpBars!: Phaser.GameObjects.Graphics;
  private eliminated = false;

  constructor(
    private readonly scene: Phaser.Scene,
    private readonly opts: LocalViewOptions,
  ) {
    this.code = opts.code;
    this.map = getLocalMap(opts.code);
    this.ox = opts.ox;
    this.oy = opts.oy;
    const seed = [...opts.code].reduce((a, ch) => a * 31 + ch.charCodeAt(0), 7);
    const m = this.map;
    this.sim = new LocalSim(
      {
        cols: m.cols,
        rows: m.rows,
        step: (c, r, c2, r2) => localStep(m, c, r, c2, r2),
        own: (c, r) => localOwnerAt(m, c, r) === Owner.Own && localWalkable(m, c, r),
      },
      m.capital,
      mulberry32(seed + 9),
    );
    this.drawGround(seed);
    this.drawTown(mulberry32(seed + 1));
    this.drawNature(mulberry32(seed + 2));
    this.addWorkers(mulberry32(seed + 3));
    this.addGoblinCamps(mulberry32(seed + 4));
    this.hpBars = this.add(this.scene.add.graphics().setDepth(9.4e5));
    this.setSoldiers(5);
    this.setVisible(false);
  }

  get width(): number {
    return this.map.cols * TILE;
  }

  get height(): number {
    return this.map.rows * TILE;
  }

  get center(): { x: number; y: number } {
    return { x: this.ox + this.width / 2, y: this.oy + this.height / 2 };
  }

  /** Chân thành chính (px thế giới). */
  get castlePos(): { x: number; y: number } {
    return { x: this.castle.x, y: this.castle.y };
  }

  private tileXY(c: number, r: number): { x: number; y: number } {
    return { x: this.ox + c * TILE + TILE / 2, y: this.oy + r * TILE + TILE / 2 };
  }

  private add<T extends Obj>(o: T): T {
    this.objects.push(o);
    return o;
  }

  /** Ảnh tĩnh: không thêm vào danh sách vẽ, chỉ vẽ sẵn vào staticLayer khi bản đồ hiện ra. */
  private still(x: number, y: number, key: string, frame?: number): Phaser.GameObjects.Image {
    // Tọa độ trong ảnh vẽ sẵn (tính từ góc bản đồ), vì RenderTexture.draw không cộng độ lệch cho game object.
    const img = this.scene.make.image({ x: x - this.ox, y: y - this.oy, key, frame }, false);
    this.statics.push(img);
    return img;
  }

  // ---------------- Mặt đất, biên giới ----------------

  private drawGround(seed: number): void {
    const m = this.map;
    const drawn = drawTerrainGrid(
      this.scene,
      {
        cols: m.cols,
        rows: m.rows,
        terrainAt: (c, r) => localTerrainAt(m, c, r),
        ground: (c, r) => localIsGround(m, c, r),
        bridges: m.bridges,
        heightAt: (c, r) => localHeightAt(m, c, r),
      },
      this.ox,
      this.oy,
      seed,
    );
    for (const l of drawn.layers) this.add(l);
    for (const f of drawn.foam) this.add(f.sprite);
    for (const b of drawn.bridges) this.add(b);
    for (const e of drawn.extras) this.add(e as Obj);

    // Đất nước khác: phủ tối. Viền nước mình theo màu đội.
    const tm = this.scene.make.tilemap({ tileWidth: TILE, tileHeight: TILE, width: m.cols, height: m.rows });
    const solid = tm.addTilesetImage('solid', 'solid', TILE, TILE, 0, 0)!;
    const edges = tm.addTilesetImage('edges', 'edges', TILE, TILE, 0, 0)!;
    const shade = this.add(tm.createBlankLayer('shade', solid, this.ox, this.oy)!.setDepth(-14).setAlpha(0.45));
    const border = this.add(tm.createBlankLayer('border', edges, this.ox, this.oy)!.setDepth(-12.5));
    const tint = TEAM_TINT[this.opts.color];
    const own = (c: number, r: number) => localOwnerAt(m, c, r) === Owner.Own;
    for (let r = 0; r < m.rows; r++)
      for (let c = 0; c < m.cols; c++) {
        if (!localIsGround(m, c, r)) continue;
        if (!own(c, r)) {
          shade.putTileAt(solid.firstgid, c, r).tint = 0x18222b;
          continue;
        }
        const bits = edgeBits(c, r, (x, y) => localIsGround(m, x, y) && !own(x, y));
        if (bits) border.putTileAt(edges.firstgid + bits, c, r).tint = tint;
      }
  }

  // ---------------- Thành và công trình ----------------

  private fits(col: number, row: number, w: number, h: number): boolean {
    // (col, row) là ô giữa hàng dưới cùng của chân công trình.
    const c0 = col - Math.floor(w / 2);
    const level = localHeightAt(this.map, col, row);
    for (let r = row - h + 1; r <= row; r++)
      for (let c = c0; c < c0 + w; c++) {
        if (localHeightAt(this.map, c, r) !== level) return false;
        if (!localBuildable(this.map, c, r) || this.map.bridgeAt.has(r * this.map.cols + c)) return false;
        if (localTerrainAt(this.map, c, r) === Terrain.River) return false;
        if (this.used.has(r * this.map.cols + c)) return false;
      }
    return true;
  }

  private claim(col: number, row: number, w: number, h: number, pad = 0): void {
    const c0 = col - Math.floor(w / 2);
    for (let r = row - h + 1 - pad; r <= row + pad; r++)
      for (let c = c0 - pad; c < c0 + w + pad; c++) this.used.add(r * this.map.cols + c);
  }

  /** Bóng đổ dẹt dưới chân công trình (2,5D), lệch về phía nam-đông như nắng chiếu từ tây bắc. */
  private dropShadow(x: number, y: number, widthTiles: number): void {
    this.still(x + 14, y - 6, 'shadow').setScale((widthTiles * TILE) / 150, 0.32).setAlpha(0.75);
  }

  /** Chỗ trống gần thành nhất cho chân công trình w x h. */
  private findSpot(w: number, h: number, rand: () => number): { col: number; row: number } | null {
    const cap = this.map.capital;
    let best: { col: number; row: number; d: number } | null = null;
    for (let row = cap.row - 7; row <= cap.row + 8; row++)
      for (let col = cap.col - 8; col <= cap.col + 8; col++) {
        if (!this.fits(col, row, w, h)) continue;
        const d = Math.hypot(col - cap.col, (row - cap.row) * 1.2) + rand() * 1.5;
        if (!best || d < best.d) best = { col, row, d };
      }
    return best;
  }

  private drawTown(rand: () => number): void {
    const { color } = this.opts;
    const cap = this.map.capital;
    const at = (col: number, row: number) => ({ x: this.ox + col * TILE + TILE / 2, y: this.oy + (row + 1) * TILE });

    const [cw, ch] = FOOTPRINT.castle;
    this.claim(cap.col, cap.row, cw, ch, 1);
    const p = at(cap.col, cap.row);
    this.dropShadow(p.x, p.y, cw);
    this.castle = this.add(this.scene.add.image(p.x, p.y, castleKey(color)).setOrigin(0.5, 0.9).setDepth(p.y));

    const plan: Array<{ key: string; fp: [number, number] }> = [
      { key: houseKey(color, 1), fp: FOOTPRINT.house },
      { key: buildingKey(color, 'Barracks'), fp: FOOTPRINT.Barracks },
      { key: houseKey(color, 2), fp: FOOTPRINT.house },
      { key: buildingKey(color, 'Archery'), fp: FOOTPRINT.Archery },
      { key: houseKey(color, 3), fp: FOOTPRINT.house },
      { key: buildingKey(color, 'Tower'), fp: FOOTPRINT.Tower },
      { key: buildingKey(color, 'Monastery'), fp: FOOTPRINT.Monastery },
      { key: houseKey(color, 1), fp: FOOTPRINT.house },
      { key: houseKey(color, 2), fp: FOOTPRINT.house },
    ];
    void BUILDINGS;
    for (const b of plan) {
      const spot = this.findSpot(b.fp[0], b.fp[1], rand);
      if (!spot) continue;
      this.claim(spot.col, spot.row, b.fp[0], b.fp[1], 1);
      const q = at(spot.col, spot.row);
      this.dropShadow(q.x, q.y, b.fp[0]);
      this.add(this.scene.add.image(q.x, q.y, b.key).setOrigin(0.5, 0.92).setDepth(q.y));
    }

    const star = this.opts.viewer ? '★ ' : '';
    this.label = this.add(
      this.scene.add
        .text(p.x, p.y - 230, `${star}${this.opts.name}`, {
          fontFamily: 'sans-serif',
          fontStyle: 'bold',
          fontSize: '44px',
          color: this.opts.viewer ? '#ffe066' : '#ffffff',
          stroke: '#1b1b1b',
          strokeThickness: 8,
        })
        .setOrigin(0.5, 1)
        .setDepth(9e5),
    );
  }

  // ---------------- Thiên nhiên và tài nguyên (theo dữ liệu thật) ----------------

  private drawNature(rand: () => number): void {
    const m = this.map;
    const tree = (x: number, y: number, scale: number) => {
      const i = 1 + Math.floor(rand() * 4);
      const frame = Math.floor(rand() * 6);
      // Một phần cây đung đưa, còn lại là ảnh tĩnh để nhẹ máy.
      // Một ít cây đung đưa, còn lại là ảnh tĩnh vẽ sẵn để nhẹ máy.
      if (rand() < 0.08)
        this.add(this.scene.add.sprite(x, y, `tree${i}`).play({ key: `tree${i}`, startFrame: frame }).setOrigin(0.5, 0.9).setScale(scale).setDepth(y));
      else this.still(x, y, `tree${i}`, frame).setOrigin(0.5, 0.9).setScale(scale).setDepth(y);
    };
    for (let r = 0; r < m.rows; r++)
      for (let c = 0; c < m.cols; c++) {
        const i = r * m.cols + c;
        if (this.used.has(i) || m.bridgeAt.has(i)) continue;
        if (m.height[i] === Height.Cliff || m.height[i] === Height.Stairs) continue;
        const t = m.terrain[i];
        if (t === Terrain.Sea || t === Terrain.Lake || t === Terrain.River || t === Terrain.Foreign) continue;
        const { x, y } = this.tileXY(c, r);
        const jitter = () => (rand() - 0.5) * 44;
        const density = m.trees[i];
        if (t === Terrain.Forest) {
          const n = 1 + Math.round(density / 3);
          for (let k = 0; k < n; k++) tree(x + jitter(), y + jitter(), 0.5 + rand() * 0.15);
          continue;
        }
        if (t === Terrain.Mountain) {
          const roll = rand();
          if (roll < 0.12) this.still(x, y, `gold${1 + Math.floor(rand() * 6)}`).setScale(0.55).setDepth(y + 10);
          else if (roll < 0.45) this.still(x + jitter(), y + jitter(), `rock${1 + Math.floor(rand() * 4)}`).setDepth(y);
          if (rand() < density / 12) tree(x + jitter(), y + jitter(), 0.45);
          continue;
        }
        // Đồng bằng, thảo nguyên, vùng khô để trống làm mặt bằng xây dựng; chỉ lác đác vài viên đá ở vùng khô.
        if (t === Terrain.Dry && rand() < 0.03) this.still(x + jitter(), y + jitter(), `rock${1 + Math.floor(rand() * 4)}`).setDepth(y);
      }
    this.addHerds(rand);
  }

  /** Vài đàn cừu thả trên đồng cỏ, cách xa thành. */
  private addHerds(rand: () => number): void {
    const m = this.map;
    const cap = m.capital;
    const spots: Array<{ c: number; r: number }> = [];
    for (let r = 1; r < m.rows - 1; r++)
      for (let c = 1; c < m.cols - 1; c++) {
        const i = r * m.cols + c;
        const t = m.terrain[i];
        if (this.used.has(i) || (t !== Terrain.Plain && t !== Terrain.Steppe) || !localBuildable(m, c, r)) continue;
        if (Math.hypot(c - cap.col, r - cap.row) < 6) continue;
        spots.push({ c, r });
      }
    const herds: Array<{ c: number; r: number }> = [];
    for (let tries = 0; tries < 200 && herds.length < 4 && spots.length; tries++) {
      const s = spots[Math.floor(rand() * spots.length)];
      if (herds.some((h) => Math.hypot(h.c - s.c, h.r - s.r) < 6)) continue;
      herds.push(s);
    }
    for (const h of herds) {
      const n = 3 + Math.floor(rand() * 3);
      for (let k = 0; k < n; k++) this.sim.addSheep(h.c, h.r);
    }
  }

  /** Hai trại quái (goblin) ở rìa lãnh thổ, xa thành, mỗi trại vài con. */
  private addGoblinCamps(rand: () => number): void {
    const m = this.map;
    const cap = m.capital;
    const spots: Array<{ c: number; r: number; score: number }> = [];
    for (let r = 2; r < m.rows - 1; r++)
      for (let c = 1; c < m.cols - 1; c++) {
        const i = r * m.cols + c;
        if (this.used.has(i) || !localBuildable(m, c, r) || m.terrain[i] === Terrain.Forest) continue;
        const d = Math.hypot(c - cap.col, r - cap.row);
        if (d < 7 || d > 13) continue;
        // Không đặt trại giữa màn hình mặc định (phần đất trống để xây).
        if (Math.abs(c - cap.col) <= 5 && r - cap.row >= -6 && r - cap.row <= 8) continue;
        let forest = 0;
        for (let dr = -2; dr <= 2; dr++) for (let dc = -2; dc <= 2; dc++) if (localTerrainAt(m, c + dc, r + dr) === Terrain.Forest) forest++;
        spots.push({ c, r, score: forest + rand() * 3 });
      }
    spots.sort((a, b) => b.score - a.score);
    const camps: Array<{ c: number; r: number }> = [];
    for (const s of spots) {
      if (camps.length >= 2) break;
      if (camps.some((k) => Math.hypot(k.c - s.c, k.r - s.r) < 8)) continue;
      camps.push(s);
    }
    for (const k of camps) {
      const { x, y } = this.tileXY(k.c, k.r);
      this.still(x, y + TILE / 2, 'goblin-house').setOrigin(0.5, 0.9).setDepth(y + TILE / 2);
      this.used.add(k.r * m.cols + k.c);
      for (let i = 0; i < 3; i++) this.sim.addGoblin(k.c, k.r + 1);
    }
  }

  /** Số lính tuần tra theo kinh tế của nước (thêm dần khi mạnh lên). */
  setSoldiers(n: number): void {
    if (this.eliminated) n = 0;
    const types: SoldierType[] = ['Warrior', 'Archer', 'Lancer'];
    while (this.sim.soldiers.length < n) this.sim.addSoldier(types[this.sim.soldiers.length % 3]);
    while (this.sim.soldiers.length > n) this.sim.removeSoldier();
  }

  /** Chạy mô phỏng lính, quái, thú; vẽ lại nếu bản đồ đang hiện. */
  update(dt: number, war: boolean): void {
    this.sim.step(dt, war);
    const alive = new Set<number>();
    for (const u of this.sim.units) {
      alive.add(u.id);
      let sp = this.unitSprites.get(u.id);
      if (!sp) {
        sp = this.add(this.scene.add.sprite(0, 0, 'sheep').setVisible(this.visible));
        sp.setData('anim', '');
        this.unitSprites.set(u.id, sp);
      }
      if (!this.visible) continue;
      this.drawUnit(sp, u);
    }
    for (const [id, sp] of this.unitSprites)
      if (!alive.has(id)) {
        sp.destroy();
        this.objects = this.objects.filter((o) => o !== sp);
        this.unitSprites.delete(id);
      }
    if (this.visible) this.drawHpBars();
  }

  private drawUnit(sp: Phaser.GameObjects.Sprite, u: SimUnit): void {
    const x = this.ox + u.x * TILE;
    const y = this.oy + u.y * TILE;
    const color = this.opts.color;
    let key: string;
    let scale = 0.9;
    if (u.kind === 'sheep') {
      key = u.moving ? 'sheep-move' : 'sheep';
      scale = 0.6;
    } else if (u.kind === 'goblin') {
      key = u.swing > 0 ? 'goblin-attack' : u.moving ? 'goblin-run' : 'goblin-idle';
      scale = 0.85;
    } else {
      const t = u.type!;
      key = u.swing > 0 ? attackKey(color, t) : unitKey(color, t, u.moving ? 'run' : 'idle');
      if (t === 'Lancer') scale = 0.55;
    }
    const dead = u.state === 'dead';
    sp.setVisible(!dead);
    if (dead) return;
    if (sp.getData('anim') !== key) {
      sp.setData('anim', key);
      sp.play({ key, startFrame: 0 });
    }
    sp.setScale(scale).setPosition(x, y).setDepth(y).setFlipX(u.faceLeft);
  }

  /** Thanh máu nhỏ trên đầu lính, quái đang bị thương. */
  private drawHpBars(): void {
    const g = this.hpBars.clear();
    for (const u of this.sim.units) {
      if (u.kind === 'sheep' || u.state === 'dead' || u.hp >= u.maxHp) continue;
      const x = this.ox + u.x * TILE - 22;
      const y = this.oy + u.y * TILE - 62;
      g.fillStyle(0x111111, 0.8).fillRect(x, y, 44, 7);
      g.fillStyle(u.kind === 'goblin' ? 0xe2504c : 0x6ad35a, 1).fillRect(x + 1, y + 1, 42 * (u.hp / u.maxHp), 5);
    }
    // Lính đang bật chế độ chiến đấu: dấu ⚔ nhỏ (vẽ bằng hai gạch chéo).
    for (const u of this.sim.units) {
      if (u.kind !== 'soldier' || !u.pk || u.state === 'dead') continue;
      const x = this.ox + u.x * TILE;
      const y = this.oy + u.y * TILE - 78;
      g.lineStyle(4, 0xffe066, 1).lineBetween(x - 8, y - 8, x + 8, y + 8).lineBetween(x + 8, y - 8, x - 8, y + 8);
    }
  }

  /** Vài người dân đi chặt gỗ ở khu rừng gần thành rồi mang về. */
  private addWorkers(rand: () => number): void {
    const m = this.map;
    const cap = this.map.capital;
    const forests: Array<{ c: number; r: number; d: number }> = [];
    for (let r = 0; r < m.rows; r++)
      for (let c = 0; c < m.cols; c++)
        if (m.trees[r * m.cols + c] >= 4 && localOwnerAt(m, c, r) === Owner.Own && localWalkable(m, c, r))
          forests.push({ c, r, d: Math.hypot(c - cap.col, r - cap.row) });
    forests.sort((a, b) => a.d - b.d);
    const home = this.castlePos;
    for (let k = 0; k < 4 && forests.length; k++) {
      const f = forests[Math.min(forests.length - 1, k * 2)];
      const site = this.tileXY(f.c, f.r);
      const key = unitKey(this.opts.color, 'Pawn', 'run');
      const pawn = this.add(this.scene.add.sprite(home.x, home.y + 30, key).setScale(0.8).play({ key, startFrame: k }));
      const go = (toSite: boolean) => {
        if (!pawn.scene) return;
        const to = toSite ? { x: site.x + (rand() - 0.5) * 40, y: site.y + 30 } : { x: home.x + (rand() - 0.5) * 120, y: home.y + 40 };
        pawn.setFlipX(to.x < pawn.x).play({ key, startFrame: 0 });
        const dist = Phaser.Math.Distance.Between(pawn.x, pawn.y, to.x, to.y);
        this.scene.tweens.add({
          targets: pawn,
          x: to.x,
          y: to.y,
          duration: Math.max(600, (dist / 110) * 1000),
          onUpdate: () => pawn.setDepth(pawn.y),
          onComplete: () => {
            if (!pawn.scene) return;
            pawn.play({ key: unitKey(this.opts.color, 'Pawn', 'idle'), startFrame: 0 });
            this.scene.time.delayedCall(1200 + rand() * 1500, () => go(!toSite));
          },
        });
      };
      this.scene.time.delayedCall(k * 900, () => go(true));
    }
  }

  // ---------------- Trận đánh ----------------

  /** Chỗ quân địch tiến vào: mép bản đồ theo hướng tới nước đánh mình, trên đất đi được. */
  entryPoint(dirX: number, dirY: number): { x: number; y: number } {
    const m = this.map;
    const len = Math.hypot(dirX, dirY) || 1;
    const dx = dirX / len;
    const dy = dirY / len;
    const cap = m.capital;
    let best = { c: cap.col, r: cap.row };
    for (let s = 0; s < 60; s += 0.5) {
      const c = Math.round(cap.col + dx * s);
      const r = Math.round(cap.row + dy * s);
      if (c < 0 || r < 0 || c >= m.cols || r >= m.rows) break;
      if (localWalkable(m, c, r)) best = { c, r };
    }
    return this.tileXY(best.c, best.r);
  }

  eliminate(): void {
    this.eliminated = true;
    this.setSoldiers(0);
    this.castle.setTint(0x666666);
    this.label.setText(`✗ ${this.opts.name} · Bị loại`).setColor('#b0b0b0');
  }

  setVisible(v: boolean): void {
    if (this.visible === v) return;
    this.visible = v;
    for (const o of this.objects) {
      o.setVisible(v);
      o.setActive(v);
    }
    if (v) {
      const rt = this.opts.staticLayer;
      this.statics.sort((a, b) => a.depth - b.depth);
      rt.setPosition(this.ox, this.oy).clear();
      rt.draw(this.statics);
    }
  }

  destroy(): void {
    for (const o of this.objects) {
      this.scene.tweens.killTweensOf(o);
      o.destroy();
    }
    for (const o of this.statics) o.destroy();
    this.objects = [];
    this.statics = [];
  }
}
