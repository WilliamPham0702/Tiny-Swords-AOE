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
  castle: [3, 2],
  // Nhà dân 2 ô + 1 ô bên phải làm khu bếp.
  house: [3, 2],
  Barracks: [2, 2],
  Archery: [2, 2],
  Tower: [1, 1],
  Monastery: [2, 2],
};
/** Tỉ lệ vẽ: thành chính còn một nửa, các công trình khác nhỏ theo để thành vẫn nổi bật. */
const CASTLE_SCALE = 0.5;
/** Chiều cao, rộng phần có hình (px ảnh gốc) của từng công trình, để tính cỡ vẽ. */
const VISIBLE: Record<string, [number, number]> = {
  Castle: [312, 208],
  House1: [112, 157],
  House2: [128, 155],
  House3: [122, 135],
  Barracks: [184, 187],
  Archery: [183, 179],
  Tower: [120, 184],
  Monastery: [160, 265],
};
/**
 * Cỡ vẽ của công trình: không bao giờ cao hay rộng hơn thành chính. Công trình quân sự tối đa 90%
 * chiều cao thành, nhà dân 80%.
 */
function buildingScale(key: string): number {
  const name = key.slice(key.indexOf('-') + 1);
  const [cw, ch] = VISIBLE.Castle.map((v) => v * CASTLE_SCALE);
  const [w, h] = VISIBLE[name] ?? [192, 256];
  const cap = name.startsWith('House') ? 0.8 : 0.9;
  return Math.min((cap * ch) / h, (cap * cw) / w);
}
/** Vùng giữa màn hình mặc định quanh thành (cột ±5, hàng -6..+8) để trống cho xây dựng. */
const inCore = (dc: number, dr: number) => Math.abs(dc) <= 5 && dr >= -6 && dr <= 8;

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
  /** Vương miện xoay tròn trên đầu Vua. */
  private crown!: Phaser.GameObjects.Image;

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
    // Vua: chọn ngẫu nhiên một loại lính chiến, sức mạnh cập nhật theo nước (setStrength).
    const kingTypes: SoldierType[] = ['Warrior', 'Archer', 'Lancer'];
    this.sim.addKing(kingTypes[Math.floor(mulberry32(seed + 5)() * kingTypes.length)], 100);
    this.crown = this.add(this.scene.add.image(0, 0, 'crown').setDepth(9.5e5));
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
    // Sân trước cổng thành để trống cho Vua đi dạo và lính hộ tống (rộng 7 ô, sâu 3 ô).
    for (let r = cap.row + 1; r <= cap.row + 3; r++) for (let c = cap.col - 3; c <= cap.col + 3; c++) this.used.add(r * this.map.cols + c);
    const p = at(cap.col, cap.row);
    this.dropShadow(p.x, p.y, cw);
    this.castleEffects(p.x, p.y);
    this.castle = this.add(
      this.scene.add.image(p.x, p.y, castleKey(color)).setOrigin(0.5, 0.9).setScale(CASTLE_SCALE).setDepth(p.y),
    );
    this.castleTorches(p.x, p.y);

    const plan: Array<{ key: string; fp: [number, number]; house?: boolean }> = [
      { key: houseKey(color, 1), fp: FOOTPRINT.house, house: true },
      { key: buildingKey(color, 'Barracks'), fp: FOOTPRINT.Barracks },
      { key: houseKey(color, 2), fp: FOOTPRINT.house, house: true },
      { key: buildingKey(color, 'Archery'), fp: FOOTPRINT.Archery },
      { key: houseKey(color, 3), fp: FOOTPRINT.house, house: true },
      { key: buildingKey(color, 'Tower'), fp: FOOTPRINT.Tower },
      { key: buildingKey(color, 'Monastery'), fp: FOOTPRINT.Monastery },
      { key: houseKey(color, 1), fp: FOOTPRINT.house, house: true },
      { key: houseKey(color, 2), fp: FOOTPRINT.house, house: true },
    ];
    void BUILDINGS;
    for (const b of plan) {
      const spot = this.findSpot(b.fp[0], b.fp[1], rand);
      if (!spot) continue;
      this.claim(spot.col, spot.row, b.fp[0], b.fp[1], 1);
      const q = at(spot.col, spot.row);
      if (b.house) {
        // Nhà ở hai ô bên trái, ô bên phải là bếp.
        const hx = q.x - TILE / 2;
        this.dropShadow(hx, q.y, 1.5);
        this.add(this.scene.add.image(hx, q.y, b.key).setOrigin(0.5, 0.92).setScale(buildingScale(b.key)).setDepth(q.y));
        this.kitchen(hx, q.x + TILE * 0.7, q.y, rand);
        continue;
      }
      this.dropShadow(q.x, q.y, b.fp[0]);
      this.add(this.scene.add.image(q.x, q.y, b.key).setOrigin(0.5, 0.92).setScale(buildingScale(b.key)).setDepth(q.y));
    }

    const star = this.opts.viewer ? '★ ' : '';
    this.label = this.add(
      this.scene.add
        .text(p.x, p.y - 215, `${star}${this.opts.name}`, {
          fontFamily: 'sans-serif',
          fontStyle: 'bold',
          fontSize: '34px',
          color: this.opts.viewer ? '#ffe066' : '#ffffff',
          stroke: '#1b1b1b',
          strokeThickness: 7,
        })
        .setOrigin(0.5, 1)
        .setDepth(9e5),
    );
  }

  /** Quầng sáng màu đội nhấp nháy dưới thành và hạt lấp lánh bay lên quanh thành. */
  private castleEffects(x: number, y: number): void {
    const tint = TEAM_TINT[this.opts.color];
    const glow = this.add(
      this.scene.add
        .image(x, y - 20, 'glow')
        .setTint(tint)
        .setScale(1.25, 0.6)
        .setAlpha(0.55)
        .setBlendMode(Phaser.BlendModes.ADD)
        .setDepth(-11),
    );
    this.scene.tweens.add({ targets: glow, alpha: 0.25, scaleX: 1.45, scaleY: 0.7, duration: 1400, yoyo: true, repeat: -1, ease: 'Sine.easeInOut' });
    const sparks = this.scene.add
      .particles(x, y - 30, 'spark', {
        x: { min: -110, max: 110 },
        y: { min: -20, max: 30 },
        lifespan: { min: 1600, max: 2600 },
        speedY: { min: -42, max: -18 },
        speedX: { min: -8, max: 8 },
        scale: { start: 0.9, end: 0.1 },
        alpha: { start: 0.95, end: 0 },
        tint: [0xfff3b0, 0xffe066, tint],
        frequency: 140,
        blendMode: Phaser.BlendModes.ADD,
      })
      .setDepth(y + 5);
    this.add(sparks);
  }

  /**
   * Hai đuốc lửa gắn trên tường sát hai bên cổng thành. Cổng ở giữa ảnh thành, rộng khoảng 60 px ảnh gốc,
   * chân cổng cách đáy ảnh khoảng 20 px; (x, y) là chân thành (gốc ảnh 0.5, 0.9).
   */
  private castleTorches(x: number, y: number): void {
    const s = CASTLE_SCALE;
    for (const side of [-1, 1]) {
      this.add(
        this.scene.add
          .sprite(x + side * 42 * s, y - 14 * s, 'fire')
          .play({ key: 'fire', startFrame: side < 0 ? 0 : 3 })
          .setOrigin(0.5, 0.9)
          .setScale(0.2)
          .setDepth(y + 6),
      );
    }
  }

  /** Khu bếp cạnh nhà dân: bếp lửa, đống thịt (hoặc gỗ), khói bốc lên từ mái nhà. */
  private kitchen(houseX: number, x: number, y: number, rand: () => number): void {
    const fy = y - TILE * 0.35;
    this.still(x - 6, fy - 4, rand() < 0.6 ? 'pile-meat' : 'pile-wood').setScale(0.42).setDepth(fy - 4);
    this.still(x + 18, y - 8, 'deco12').setDepth(y - 8); // bí ngô
    this.add(
      this.scene.add
        .sprite(x + 2, y + 2, 'fire')
        .play({ key: 'fire', startFrame: Math.floor(rand() * 7) })
        .setOrigin(0.5, 0.9)
        .setScale(0.26)
        .setDepth(y + 2),
    );
    // Khói bếp: bay lên từ mái rồi tan, lặp lại.
    const sy = y - 108;
    const smoke = this.add(
      this.scene.add
        .sprite(houseX + 14, sy, 'smoke')
        .play({ key: 'smoke', startFrame: Math.floor(rand() * 8) })
        .setScale(0.7)
        .setAlpha(0.85)
        .setDepth(y + 1),
    );
    this.scene.tweens.add({
      targets: smoke,
      y: sy - 46,
      alpha: 0,
      scale: 1.2,
      duration: 2200,
      delay: rand() * 1500,
      repeat: -1,
    });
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
    this.drawResources(rand);
    this.addHerds(rand);
  }

  /** Ô trống đất bằng ngoài vùng giữa màn hình (để trống cho xây), thỏa điều kiện thêm. */
  private freeSpots(ok: (c: number, r: number) => boolean): Array<{ c: number; r: number }> {
    const m = this.map;
    const cap = m.capital;
    const out: Array<{ c: number; r: number }> = [];
    for (let r = 1; r < m.rows - 1; r++)
      for (let c = 1; c < m.cols - 1; c++) {
        const i = r * m.cols + c;
        if (this.used.has(i) || m.bridgeAt.has(i) || !localBuildable(m, c, r)) continue;
        const t = m.terrain[i];
        if (t !== Terrain.Plain && t !== Terrain.Steppe && t !== Terrain.Dry) continue;
        if (inCore(c - cap.col, r - cap.row)) continue;
        if (ok(c, r)) out.push({ c, r });
      }
    return out;
  }

  /** Lấy tối đa n chỗ ngẫu nhiên, cách nhau ít nhất gap ô. */
  private pick(spots: Array<{ c: number; r: number }>, n: number, gap: number, rand: () => number) {
    const out: Array<{ c: number; r: number }> = [];
    for (let tries = 0; tries < 300 && out.length < n && spots.length; tries++) {
      const s = spots[Math.floor(rand() * spots.length)];
      if (out.some((o) => Math.hypot(o.c - s.c, o.r - s.r) < gap)) continue;
      out.push(s);
    }
    return out;
  }

  /**
   * Đủ loại tài nguyên trên bản đồ: mỏ vàng (kèm đá vàng, túi vàng), gỗ (gốc cây, đống gỗ ở bìa rừng),
   * thịt (đống thịt ở đồng cỏ), ruộng bí có bù nhìn, và trang trí nhỏ (nấm, bụi, đá, biển chỉ đường).
   * Ưu tiên dải trên và dưới thành (vẫn thấy trong màn hình mặc định) nhưng không lấn vùng giữa để xây.
   */
  private drawResources(rand: () => number): void {
    const m = this.map;
    const cap = m.capital;
    const near = (c: number, r: number, t: number, d: number) => {
      for (let dr = -d; dr <= d; dr++) for (let dc = -d; dc <= d; dc++) if (localTerrainAt(m, c + dc, r + dr) === t) return true;
      return false;
    };
    const view = (c: number, r: number) => Math.abs(c - cap.col) <= 6 && r - cap.row >= -11 && r - cap.row <= 13;
    const put = (c: number, r: number, key: string, scale = 1, dx = 0, dy = 0) => {
      const { x, y } = this.tileXY(c, r);
      this.still(x + dx, y + dy, key).setScale(scale).setOrigin(0.5, 0.8).setDepth(y + dy);
    };

    // Mỏ vàng: 2 mỏ, một mỏ trong khung nhìn mặc định nếu được, gần núi càng tốt.
    const mineOk = (c: number, r: number) =>
      [0, 1].every((dc) => [0, -1].every((dr) => this.free(c + dc, r + dr)));
    const mineSpots = this.freeSpots(mineOk);
    const mines = [
      ...this.pick(mineSpots.filter((s) => view(s.c, s.r)), 1, 0, rand),
      ...this.pick(mineSpots.filter((s) => near(s.c, s.r, Terrain.Mountain, 3)), 1, 0, rand),
    ].slice(0, 2);
    if (mines.length < 2) mines.push(...this.pick(mineSpots, 2 - mines.length, 6, rand));
    for (const k of mines) {
      const { x, y } = this.tileXY(k.c, k.r);
      const mx = x + TILE / 2;
      this.dropShadow(mx, y + TILE / 2, 2);
      this.still(mx, y + TILE / 2, 'gold-mine').setOrigin(0.5, 0.92).setScale(0.8).setDepth(y + TILE / 2);
      for (const dc of [0, 1]) for (const dr of [0, -1]) this.used.add((k.r + dr) * m.cols + k.c + dc);
      // Đá vàng và túi vàng quanh cửa mỏ.
      const around = this.freeSpots((c, r) => Math.abs(c - k.c) <= 2 && Math.abs(r - k.r) <= 2);
      for (const s of this.pick(around, 3, 1, rand)) {
        put(s.c, s.r, rand() < 0.3 ? 'pile-gold' : `gold${1 + Math.floor(rand() * 6)}`, rand() < 0.3 ? 0.45 : 0.5, (rand() - 0.5) * 20);
        this.used.add(s.r * m.cols + s.c);
      }
    }

    // Gỗ: gốc cây và đống gỗ ở bìa rừng.
    const edge = this.freeSpots((c, r) => near(c, r, Terrain.Forest, 1));
    for (const s of this.pick(edge, 10, 2, rand)) {
      if (rand() < 0.55) put(s.c, s.r, `stump${1 + Math.floor(rand() * 4)}`, 0.5, (rand() - 0.5) * 30, 10);
      else put(s.c, s.r, 'pile-wood', 0.5, (rand() - 0.5) * 30);
      this.used.add(s.r * m.cols + s.c);
    }
    // Nếu rừng ở xa, vẫn để vài đống gỗ trong khung nhìn.
    for (const s of this.pick(this.freeSpots(view), 2, 4, rand)) put(s.c, s.r, 'pile-wood', 0.5);

    // Thịt: đống thịt ở đồng cỏ.
    for (const s of this.pick(this.freeSpots((c, r) => m.terrain[r * m.cols + c] !== Terrain.Dry), 4, 5, rand)) {
      put(s.c, s.r, 'pile-meat', 0.5);
      this.used.add(s.r * m.cols + s.c);
    }

    // Ruộng bí có bù nhìn: một ruộng trong khung nhìn.
    const fields = this.pick(this.freeSpots((c, r) => view(c, r) && [-1, 0, 1].every((d) => this.free(c + d, r))), 1, 0, rand);
    for (const f of fields) {
      put(f.c, f.r, 'deco18', 0.55, 0, -6);
      for (const d of [-1, 1]) {
        put(f.c + d, f.r, rand() < 0.5 ? 'deco13' : 'deco12', 1, (rand() - 0.5) * 16, 8);
        put(f.c + d, f.r, 'deco12', 0.8, (rand() - 0.5) * 30, -18);
      }
      for (const d of [-1, 0, 1]) this.used.add(f.r * m.cols + f.c + d);
    }

    // Biển chỉ đường cạnh thành (ngoài vùng giữa).
    for (const s of this.pick(this.freeSpots(view), 1, 0, rand)) put(s.c, s.r, 'deco17', 0.7);

    // Trang trí nhỏ rải khắp nơi (kể cả vùng giữa, vì không chiếm chỗ xây): nấm, bụi, cỏ, đá nhỏ.
    const small = ['deco1', 'deco2', 'deco3', 'deco4', 'deco5', 'deco7', 'deco8', 'deco9', 'deco10', 'deco11'];
    for (let r = 1; r < m.rows - 1; r++)
      for (let c = 1; c < m.cols - 1; c++) {
        const i = r * m.cols + c;
        if (this.used.has(i) || m.bridgeAt.has(i) || !localWalkable(m, c, r)) continue;
        const t = m.terrain[i];
        if (t !== Terrain.Plain && t !== Terrain.Steppe && t !== Terrain.Dry && t !== Terrain.Forest) continue;
        const p = inCore(c - cap.col, r - cap.row) ? 0.04 : t === Terrain.Forest ? 0.12 : 0.08;
        if (rand() >= p) continue;
        const { x, y } = this.tileXY(c, r);
        const dx = (rand() - 0.5) * 44;
        const dy = (rand() - 0.5) * 44;
        this.still(x + dx, y + dy, small[Math.floor(rand() * small.length)]).setOrigin(0.5, 0.8).setDepth(y + dy);
      }
  }

  private free(c: number, r: number): boolean {
    const m = this.map;
    const i = r * m.cols + c;
    if (c < 0 || r < 0 || c >= m.cols || r >= m.rows) return false;
    const t = m.terrain[i];
    return (
      !this.used.has(i) &&
      !m.bridgeAt.has(i) &&
      localBuildable(m, c, r) &&
      (t === Terrain.Plain || t === Terrain.Steppe || t === Terrain.Dry) &&
      !inCore(c - m.capital.col, r - m.capital.row)
    );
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
    // Một đàn trong khung nhìn mặc định (trên hoặc dưới thành) để luôn thấy thú.
    const seen = spots.filter((s) => Math.abs(s.c - cap.col) <= 6 && (s.r - cap.row <= -7 || s.r - cap.row >= 9) && Math.abs(s.r - cap.row) <= 12);
    if (seen.length) herds.push(seen[Math.floor(rand() * seen.length)]);
    for (let tries = 0; tries < 200 && herds.length < 5 && spots.length; tries++) {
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
      // Biển đầu lâu và xương quanh trại quái.
      this.still(x - 58, y + 20, 'deco16').setOrigin(0.5, 0.9).setScale(0.8).setDepth(y + 20);
      this.still(x + 46, y + 40, 'deco14').setDepth(y + 40);
      this.still(x - 20, y + 54, 'deco15').setDepth(y + 54);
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

  /** Máu và sức mạnh Vua bằng sức mạnh nước. */
  setStrength(strength: number): void {
    this.sim.setKingStrength(strength);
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
    if (this.visible) {
      this.drawHpBars();
      this.drawCrown();
    }
  }

  /** Tọa độ đỉnh đầu của lính trên màn hình (tính từ tâm sprite) theo loại và cỡ vẽ. */
  private headOffset(u: SimUnit, scale: number): number {
    return u.type === 'Lancer' ? -112 * scale : -48 * scale;
  }

  /** Vương miện trên đầu Vua, xoay tròn (lật theo trục đứng) và nhấp nhô nhẹ. */
  private drawCrown(): void {
    const k = this.sim.king;
    if (!k || k.state === 'dead') {
      this.crown.setVisible(false);
      return;
    }
    const t = this.scene.time.now / 1000;
    const scale = k.type === 'Lancer' ? 1.1 : 1.8;
    const x = this.ox + k.x * TILE;
    const y = this.oy + k.y * TILE + this.headOffset(k, scale) - 34 + Math.sin(t * 3) * 3;
    const spin = Math.cos(t * 3.2);
    this.crown
      .setVisible(true)
      .setPosition(x, y)
      .setScale(Math.max(0.08, Math.abs(spin)) * 1.5, 1.5)
      .setTint(spin >= 0 ? 0xffffff : 0xd9b54a);
  }

  private drawUnit(sp: Phaser.GameObjects.Sprite, u: SimUnit): void {
    const x = this.ox + u.x * TILE;
    const y = this.oy + u.y * TILE;
    const color = this.opts.color;
    let key: string;
    let scale = 0.9;
    if (u.kind === 'sheep') {
      // Ba kiểu cừu: cừu trắng (đi / đứng), cừu vui (nhảy / đứng), cừu gặm cỏ khi đứng yên.
      const kind = u.id % 3;
      if (kind === 0) key = u.moving ? 'hsheep-bounce' : 'hsheep-idle';
      else if (kind === 1) key = u.moving ? 'sheep-move' : 'sheep-graze';
      else key = u.moving ? 'sheep-move' : 'sheep';
      scale = 0.6;
    } else if (u.kind === 'goblin') {
      key = u.swing > 0 ? 'goblin-attack' : u.moving ? 'goblin-run' : 'goblin-idle';
      scale = 0.85;
    } else {
      const t = u.type!;
      key = u.swing > 0 ? attackKey(color, t) : unitKey(color, t, u.moving ? 'run' : 'idle');
      if (t === 'Lancer') scale = 0.55;
      // Vua to gấp đôi lính thường.
      if (u.kind === 'king') scale *= 2;
    }
    const dead = u.state === 'dead';
    sp.setVisible(!dead);
    if (dead) return;
    if (sp.getData('anim') !== key) {
      sp.setData('anim', key);
      sp.play({ key, startFrame: 0 });
    }
    // Vua trên tường thành vẽ đè lên thành.
    const depth = u.onWall ? this.castle.y + 3 : y;
    sp.setScale(scale).setPosition(x, y).setDepth(depth).setFlipX(u.faceLeft);
  }

  /** Thanh máu nhỏ trên đầu lính, quái đang bị thương. */
  private drawHpBars(): void {
    const g = this.hpBars.clear();
    // Vua: thanh máu vàng luôn hiện, dài hơn.
    const k = this.sim.king;
    if (k && k.state !== 'dead') {
      const s = k.type === 'Lancer' ? 1.1 : 1.8;
      const x = this.ox + k.x * TILE - 40;
      const y = this.oy + k.y * TILE + this.headOffset(k, s) - 6;
      g.fillStyle(0x111111, 0.85).fillRect(x, y, 80, 9);
      g.fillStyle(0xffd23f, 1).fillRect(x + 1, y + 1, 78 * (k.hp / k.maxHp), 7);
    }
    for (const u of this.sim.units) {
      if (u.kind === 'sheep' || u.kind === 'king' || u.state === 'dead' || u.hp >= u.maxHp) continue;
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
    this.sim.removeKing();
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
