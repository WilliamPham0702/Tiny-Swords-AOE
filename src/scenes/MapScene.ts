import Phaser from 'phaser';
import { TILE, castleKey, houseKey, unitKey, type UnitType } from '../assets';
import { TEAM_TINT } from '../game/config';
import { CameraDirector, type CameraTarget } from '../game/director';
import { MatchFlow, type Battle, type FlowEvent } from '../game/flow';
import type { MatchSetup } from '../game/match';
import { mulberry32 } from '../game/rng';
import { LAYOUT } from '../layout';
import {
  Terrain,
  buildEuropeMap,
  cliffTileIndex,
  countryAt,
  findPath,
  isBuildable,
  isGround,
  isWalkable,
  landTileIndex,
  terrainAt,
  type CountryInfo,
  type GameMap,
} from '../map/europe';

const MAP_SEED = 20261130;
/** Kích thước một khối để bật/tắt đối tượng ngoài màn hình (ô). */
const CHUNK = 12;
/** Bảng màu tileset cho từng loại địa hình. */
const LAND = { plain: 'land1', forest: 'land3', mountain: 'land2', dry: 'land4', foreign: 'land5' } as const;

type Tile = { col: number; row: number };

/** Quân của một lượt đánh. */
interface Army {
  battle: Battle;
  path: Tile[];
  attackers: Phaser.GameObjects.Sprite[];
  defenders: Phaser.GameObjects.Sprite[];
  clash: Phaser.GameObjects.Text;
}

/** Số lính mỗi bên hiển thị trong một lượt đánh. */
const ARMY_SIZE = 12;
const DEFENDER_SIZE = 10;
const ARMY_TYPES: UnitType[] = ['Warrior', 'Lancer', 'Archer'];

interface Walker {
  sprite: Phaser.GameObjects.Sprite;
  code: string;
}

type Cullable = Phaser.GameObjects.GameObject & Phaser.GameObjects.Components.Visible;

export class MapScene extends Phaser.Scene {
  private map!: GameMap;
  private chunks = new Map<number, Cullable[]>();
  private visibleChunks = new Set<number>();
  private walkers: Walker[] = [];
  private matchObjects: Phaser.GameObjects.GameObject[] = [];
  private tintLayer!: Phaser.Tilemaps.TilemapLayer;
  private outlineLayer!: Phaser.Tilemaps.TilemapLayer;
  /** Viền màu đội quanh mỗi nước trong trận. */
  private teamLayer!: Phaser.Tilemaps.TilemapLayer;
  private solidGid = 0;
  private edgeGid = 0;
  private dragStart: { x: number; y: number; sx: number; sy: number } | null = null;
  private ownTilesCache = new Map<string, Array<{ col: number; row: number }>>();
  private pathCache = new Map<string, Tile[]>();
  private flow: MatchFlow | null = null;
  private director = new CameraDirector();
  private army: Army | null = null;
  private castles = new Map<string, Phaser.GameObjects.Image>();
  private names = new Map<string, Phaser.GameObjects.Text>();
  private snapCamera = true;

  constructor() {
    super('map');
  }

  create(): void {
    this.map = buildEuropeMap();
    const worldW = this.map.cols * TILE;
    const worldH = this.map.rows * TILE;

    this.makeOverlayTextures();
    this.setupCamera(worldW, worldH);
    this.drawTerrain();
    this.drawBridges();
    this.drawCountryOverlays();
    this.drawDecorations();
    this.drawClouds(worldW, worldH);

    const ev = this.game.events;
    ev.on('match:changed', this.applyMatch, this);
    ev.on('camera:focus', this.onFocus, this);
    ev.on('camera:overview', this.showOverview, this);
    ev.on('stress:add', this.addWalkers, this);
    ev.on('stress:clear', this.clearWalkers, this);
    this.events.once(Phaser.Scenes.Events.SHUTDOWN, () => {
      ev.off('match:changed', this.applyMatch, this);
      ev.off('camera:focus', this.onFocus, this);
      ev.off('camera:overview', this.showOverview, this);
      ev.off('stress:add', this.addWalkers, this);
      ev.off('stress:clear', this.clearWalkers, this);
    });

    const match = this.registry.get('match') as MatchSetup | undefined;
    if (match) this.applyMatch(match);

    const stress = Number(new URLSearchParams(location.search).get('stress') ?? 0);
    if (stress > 0) this.addWalkers(stress);
    this.registry.set('walkers', this.walkers.length);
  }

  update(_time: number, delta: number): void {
    const dt = Math.min(delta, 100) / 1000;
    if (this.flow) {
      const fast = (this.registry.get('fast') as number | undefined) ?? 1;
      for (const e of this.flow.advance(dt * fast)) this.onFlowEvent(e);
      this.updateArmy();
      const target = this.director.update(dt, this.flow);
      if (target) this.steerCamera(target, dt);
    }
    this.cullChunks();
    const v = this.cameras.main.worldView;
    this.registry.set('view', { x: v.x / TILE, y: v.y / TILE, w: v.width / TILE, h: v.height / TILE });
  }

  // ---------------- Camera ----------------

  private setupCamera(worldW: number, worldH: number): void {
    const { map: area } = LAYOUT;
    const cam = this.cameras.main;
    cam.setViewport(area.x, area.y, area.w, area.h);
    cam.setBackgroundColor('#47aba9');
    cam.setZoom(Math.min(area.w / worldW, area.h / worldH));
    cam.centerOn(worldW / 2, worldH / 2);

    // Kéo để xem chỗ khác (thử nghiệm).
    this.input.on('pointerdown', (p: Phaser.Input.Pointer) => {
      this.dragStart = { x: p.x, y: p.y, sx: cam.scrollX, sy: cam.scrollY };
    });
    this.input.on('pointermove', (p: Phaser.Input.Pointer) => {
      if (!this.dragStart || !p.isDown) return;
      if (Math.abs(p.x - this.dragStart.x) + Math.abs(p.y - this.dragStart.y) > 8) this.director.takeManual(null);
      cam.setScroll(
        this.dragStart.sx - (p.x - this.dragStart.x) / cam.zoom,
        this.dragStart.sy - (p.y - this.dragStart.y) / cam.zoom,
      );
    });
    this.input.on('pointerup', () => (this.dragStart = null));
  }

  private onFocus(code: string): void {
    this.director.takeManual({ kind: 'country', code });
  }

  private showOverview(): void {
    this.director.takeManual({ kind: 'overview' });
  }

  /** Tâm và mức zoom (theo pixel thế giới) cho một chỗ cần nhìn. */
  private frameFor(target: CameraTarget): { cx: number; cy: number; w: number; h: number } | null {
    if (target.kind === 'overview') {
      const w = this.map.cols * TILE;
      const h = this.map.rows * TILE;
      return { cx: w / 2, cy: h / 2, w, h };
    }
    if (target.kind === 'battle') {
      const p = this.armyFocus();
      return p ? { cx: p.x, cy: p.y, w: 22 * TILE, h: 28 * TILE } : null;
    }
    const info = this.map.playable.find((c) => c.code === target.code);
    if (!info) return null;
    const { col0, row0, col1, row1 } = info.bounds;
    const pad = 1.5;
    return {
      cx: ((col0 + col1 + 1) / 2) * TILE,
      cy: ((row0 + row1 + 1) / 2) * TILE,
      w: (col1 - col0 + 1 + pad * 2) * TILE,
      h: (row1 - row0 + 1 + pad * 2) * TILE,
    };
  }

  /** Lướt camera mượt về phía chỗ cần nhìn (gọi mỗi khung hình). */
  private steerCamera(target: CameraTarget, dt: number): void {
    const f = this.frameFor(target);
    if (!f) return;
    this.registry.set('focus', target.kind === 'country' ? target.code : null);
    const cam = this.cameras.main;
    const zoom = Math.min(cam.width / f.w, cam.height / f.h);
    const k = this.snapCamera ? 1 : 1 - Math.exp(-dt * 2.2);
    this.snapCamera = false;
    const z = Math.exp(Math.log(cam.zoom) + (Math.log(zoom) - Math.log(cam.zoom)) * k);
    const mid = cam.midPoint;
    cam.setZoom(z);
    cam.centerOn(mid.x + (f.cx - mid.x) * k, mid.y + (f.cy - mid.y) * k);
  }

  // ---------------- Địa hình ----------------

  private makeTilemap(): Phaser.Tilemaps.Tilemap {
    return this.make.tilemap({ tileWidth: TILE, tileHeight: TILE, width: this.map.cols, height: this.map.rows });
  }

  private drawTerrain(): void {
    const m = this.map;
    const tm = this.makeTilemap();
    const set = (key: string) => tm.addTilesetImage(key, key, TILE, TILE, 0, 0)!;
    const sets = {
      plain: set(LAND.plain),
      forest: set(LAND.forest),
      mountain: set(LAND.mountain),
      dry: set(LAND.dry),
      foreign: set(LAND.foreign),
    };

    // Mỗi loại mặt đất một lớp; ô ở mép vùng là ô viền của tileset nên các vùng chồng lên nhau mềm mại.
    const foreign = tm.createBlankLayer('foreign', sets.foreign, 0, 0)!.setDepth(-21).setAlpha(0.6);
    const ground = tm.createBlankLayer('ground', sets.plain, 0, 0)!.setDepth(-20);
    const forest = tm.createBlankLayer('forest', sets.forest, 0, 0)!.setDepth(-19);
    const dry = tm.createBlankLayer('dry', sets.dry, 0, 0)!.setDepth(-18);
    const cliffs = tm.createBlankLayer('cliffs', sets.mountain, 0, 0)!.setDepth(-17);
    const mountain = tm.createBlankLayer('mountain', sets.mountain, 0, 0)!.setDepth(-16);

    const rand = mulberry32(MAP_SEED + 5);
    const is = (pred: (t: number) => boolean) => (c: number, r: number) => pred(terrainAt(m, c, r));
    const groundAt = (c: number, r: number) => isGround(m, c, r);
    const forestAt = is((t) => t === Terrain.Forest);
    const dryAt = is((t) => t === Terrain.Steppe || t === Terrain.Dry);
    const mountainAt = is((t) => t === Terrain.Mountain);
    const mask = (f: (c: number, r: number) => boolean, c: number, r: number, elevated = false) =>
      landTileIndex(f(c, r - 1), f(c + 1, r), f(c, r + 1), f(c - 1, r), elevated);
    const interior = landTileIndex(true, true, true, true);

    for (let r = 0; r < m.rows; r++) {
      for (let c = 0; c < m.cols; c++) {
        if (!groundAt(c, r)) continue;
        const t = terrainAt(m, c, r);
        const idx = mask(groundAt, c, r);
        if (t === Terrain.Foreign) foreign.putTileAt(sets.foreign.firstgid + idx, c, r);
        else ground.putTileAt(sets.plain.firstgid + idx, c, r);

        // Bọt sóng dưới ô ven biển.
        if (idx !== interior && this.touchesSea(c, r)) {
          this.addToChunk(
            c,
            r,
            this.add
              .sprite(c * TILE + TILE / 2, r * TILE + TILE / 2, 'foam')
              .setDepth(-25)
              .play({ key: 'foam', startFrame: Math.floor(rand() * 16) }),
          );
        }

        if (t === Terrain.Forest) forest.putTileAt(sets.forest.firstgid + mask(forestAt, c, r), c, r);
        if (t === Terrain.Steppe || t === Terrain.Dry) {
          const tile = dry.putTileAt(sets.dry.firstgid + mask(dryAt, c, r), c, r);
          if (t === Terrain.Dry) tile.tint = 0xf0c890;
        }
        if (t === Terrain.Mountain) {
          mountain.putTileAt(sets.mountain.firstgid + mask(mountainAt, c, r, true), c, r);
          if (r + 1 < m.rows && !mountainAt(c, r + 1))
            cliffs.putTileAt(sets.mountain.firstgid + cliffTileIndex(mountainAt(c + 1, r), mountainAt(c - 1, r)), c, r + 1);
        }
      }
    }
  }

  private touchesSea(c: number, r: number): boolean {
    for (const [dc, dr] of [[1, 0], [-1, 0], [0, 1], [0, -1]])
      if (terrainAt(this.map, c + dc, r + dr) === Terrain.Sea) return true;
    return false;
  }

  /** Cầu gỗ (Bridge_All.png của Update 010, lưới 3x4 ô 64px). */
  private drawBridges(): void {
    for (const b of this.map.bridges) {
      let frame: number;
      if (b.dir === 'h') {
        const left = isGround(this.map, b.col - 1, b.row);
        const right = isGround(this.map, b.col + 1, b.row);
        frame = left && !right ? 0 : right && !left ? 2 : 1;
      } else {
        const top = isGround(this.map, b.col, b.row - 1);
        const bottom = isGround(this.map, b.col, b.row + 1);
        frame = top && !bottom ? 3 : bottom && !top ? 9 : 6;
      }
      this.add.image(b.col * TILE + TILE / 2, b.row * TILE + TILE / 2, 'bridge', frame).setDepth(-15);
    }
  }

  /** 'solid' = ô trắng để tô màu; 'edges' = 16 khung viền theo mặt nạ (trên=1, phải=2, dưới=4, trái=8). */
  private makeOverlayTextures(): void {
    if (!this.textures.exists('edges')) {
      const tex = this.textures.createCanvas('edges', TILE * 16, TILE)!;
      const ctx = tex.getContext();
      ctx.fillStyle = '#ffffff';
      const w = 7;
      for (let mk = 0; mk < 16; mk++) {
        const x = mk * TILE;
        if (mk & 1) ctx.fillRect(x, 0, TILE, w);
        if (mk & 2) ctx.fillRect(x + TILE - w, 0, w, TILE);
        if (mk & 4) ctx.fillRect(x, TILE - w, TILE, w);
        if (mk & 8) ctx.fillRect(x, 0, w, TILE);
      }
      tex.refresh();
    }
    if (!this.textures.exists('solid')) {
      const fill = this.textures.createCanvas('solid', TILE, TILE)!;
      fill.getContext().fillStyle = '#ffffff';
      fill.getContext().fillRect(0, 0, TILE, TILE);
      fill.refresh();
    }
  }

  /** Đường biên giới thật giữa mọi nước, lớp tô màu nước tham gia, lớp viền vàng nước người xem. */
  private drawCountryOverlays(): void {
    const m = this.map;
    const tm = this.makeTilemap();
    const solid = tm.addTilesetImage('solid', 'solid', TILE, TILE, 0, 0)!;
    const edges = tm.addTilesetImage('edges', 'edges', TILE, TILE, 0, 0)!;
    this.solidGid = solid.firstgid;
    this.edgeGid = edges.firstgid;
    this.tintLayer = tm.createBlankLayer('tint', solid, 0, 0)!.setDepth(-14).setAlpha(0.14);
    this.teamLayer = tm.createBlankLayer('team', edges, 0, 0)!.setDepth(-12.5);
    const borders = tm.createBlankLayer('borders', edges, 0, 0)!.setDepth(-13).setAlpha(0.75);
    this.outlineLayer = tm.createBlankLayer('outline', edges, 0, 0)!.setDepth(-12);
    this.tweens.add({ targets: this.outlineLayer, alpha: 0.35, duration: 700, yoyo: true, repeat: -1 });

    for (let r = 0; r < m.rows; r++) {
      for (let c = 0; c < m.cols; c++) {
        const own = countryAt(m, c, r);
        if (own < 0) continue;
        const bits = this.edgeBits(c, r, (n) => n >= 0 && n !== own);
        if (bits) borders.putTileAt(this.edgeGid + bits, c, r);
      }
    }
  }

  private edgeBits(c: number, r: number, differs: (neighbour: number) => boolean): number {
    let bits = 0;
    if (differs(countryAt(this.map, c, r - 1))) bits |= 1;
    if (differs(countryAt(this.map, c + 1, r))) bits |= 2;
    if (differs(countryAt(this.map, c, r + 1))) bits |= 4;
    if (differs(countryAt(this.map, c - 1, r))) bits |= 8;
    return bits;
  }

  private colorCountry(info: CountryInfo, tint: number | null): void {
    const { col0, row0, col1, row1 } = info.bounds;
    for (let r = row0; r <= row1; r++)
      for (let c = col0; c <= col1; c++) {
        if (countryAt(this.map, c, r) !== info.index) continue;
        if (tint === null) {
          this.tintLayer.removeTileAt(c, r);
          this.teamLayer.removeTileAt(c, r);
          continue;
        }
        if (isGround(this.map, c, r)) this.tintLayer.putTileAt(this.solidGid, c, r).tint = tint;
        const bits = this.edgeBits(c, r, (n) => n !== info.index);
        if (bits) this.teamLayer.putTileAt(this.edgeGid + bits, c, r).tint = tint;
      }
  }

  private outlineCountry(info: CountryInfo | null): void {
    this.outlineLayer.fill(-1);
    if (!info) return;
    const { col0, row0, col1, row1 } = info.bounds;
    for (let r = row0; r <= row1; r++)
      for (let c = col0; c <= col1; c++) {
        if (countryAt(this.map, c, r) !== info.index) continue;
        const bits = this.edgeBits(c, r, (n) => n !== info.index);
        if (bits) this.outlineLayer.putTileAt(this.edgeGid + bits, c, r).tint = 0xffe066;
      }
  }

  // ---------------- Trang trí ----------------

  private drawDecorations(): void {
    const m = this.map;
    const rand = mulberry32(MAP_SEED);
    const tree = (x: number, y: number, scale: number) => {
      const i = 1 + Math.floor(rand() * 4);
      return this.add.sprite(x, y + 36, `tree${i}`).setOrigin(0.5, 1).setScale(scale).play({ key: `tree${i}`, startFrame: Math.floor(rand() * 8) });
    };
    for (let r = 0; r < m.rows; r++) {
      for (let c = 0; c < m.cols; c++) {
        if (countryAt(m, c, r) < 0) continue;
        const t = terrainAt(m, c, r);
        const x = c * TILE + TILE / 2 + (rand() - 0.5) * 28;
        const y = r * TILE + TILE / 2 + (rand() - 0.5) * 28;
        const roll = rand();
        let obj: Phaser.GameObjects.Image | Phaser.GameObjects.Sprite | null = null;
        if (t === Terrain.Forest && roll < 0.75) obj = tree(x, y, 0.75);
        else if (t === Terrain.Mountain && roll < 0.18) obj = this.add.image(x, y, `rock${1 + Math.floor(rand() * 4)}`).setScale(1.2);
        else if (t === Terrain.Mountain && roll < 0.22) obj = this.add.image(x, y, `gold${1 + Math.floor(rand() * 6)}`).setScale(0.7);
        else if (t === Terrain.Dry && roll < 0.12) obj = this.add.image(x, y, `rock${1 + Math.floor(rand() * 4)}`);
        else if ((t === Terrain.Steppe || t === Terrain.Plain) && roll < 0.04)
          obj = this.add.sprite(x, y, 'sheep').setScale(0.7).play({ key: 'sheep', startFrame: Math.floor(rand() * 6) });
        else if (t === Terrain.Steppe && roll < 0.1) obj = this.add.image(x, y, `bush${1 + Math.floor(rand() * 4)}`).setScale(0.6);
        else if (t === Terrain.Plain && roll < 0.07) obj = tree(x, y, 0.7);
        if (obj) {
          obj.setDepth(obj.y);
          this.addToChunk(c, r, obj);
        }
      }
    }
  }

  private drawClouds(worldW: number, worldH: number): void {
    const rand = mulberry32(MAP_SEED + 1);
    for (let i = 0; i < 10; i++) {
      const cloud = this.add
        .image(rand() * worldW, rand() * worldH, `cloud${1 + Math.floor(rand() * 8)}`)
        .setAlpha(0.5)
        .setScale(2)
        .setDepth(1e6);
      this.tweens.add({
        targets: cloud,
        x: cloud.x + worldW,
        duration: 200000 + rand() * 100000,
        repeat: -1,
        onRepeat: () => (cloud.x = -1200),
      });
    }
  }

  // ---------------- Bật/tắt đối tượng theo khối để nhẹ máy ----------------

  private addToChunk(c: number, r: number, obj: Cullable): void {
    const key = Math.floor(r / CHUNK) * 1000 + Math.floor(c / CHUNK);
    let list = this.chunks.get(key);
    if (!list) this.chunks.set(key, (list = []));
    list.push(obj);
    obj.setVisible(false);
    obj.setActive(false);
  }

  private cullChunks(): void {
    const v = this.cameras.main.worldView;
    const span = TILE * CHUNK;
    const c0 = Math.floor(v.x / span) - 1;
    const c1 = Math.floor((v.x + v.width) / span) + 1;
    const r0 = Math.floor(v.y / span) - 1;
    const r1 = Math.floor((v.y + v.height) / span) + 1;
    const next = new Set<number>();
    // Nhìn toàn cảnh thì ẩn cây, đá, bọt sóng cho nhẹ máy.
    if (this.cameras.main.zoom >= 0.2)
      for (let r = r0; r <= r1; r++) for (let c = c0; c <= c1; c++) next.add(r * 1000 + c);
    const toggle = (key: number, on: boolean) => {
      for (const o of this.chunks.get(key) ?? []) {
        o.setVisible(on);
        o.setActive(on);
      }
    };
    for (const k of this.visibleChunks) if (!next.has(k)) toggle(k, false);
    for (const k of next) if (!this.visibleChunks.has(k)) toggle(k, true);
    this.visibleChunks = next;
  }

  // ---------------- Trận ----------------

  /** Tô màu các nước tham gia, đặt lâu đài, nhà, lính mẫu và tên; camera theo nước người xem. */
  private applyMatch(match: MatchSetup): void {
    this.clearArmy();
    for (const o of this.matchObjects) o.destroy();
    this.matchObjects = [];
    this.castles.clear();
    this.names.clear();
    for (const info of this.map.playable) this.colorCountry(info, null);
    const label = (x: number, y: number, text: string, size: number, color: string) =>
      this.add
        .text(x, y, text, {
          fontFamily: 'sans-serif',
          fontStyle: 'bold',
          fontSize: `${size}px`,
          color,
          align: 'center',
          stroke: '#1b1b1b',
          strokeThickness: Math.round(size / 6),
        })
        .setDepth(9e5);

    for (const mc of match.countries) {
      const info = this.map.playable.find((p) => p.code === mc.code)!;
      this.colorCountry(info, TEAM_TINT[mc.color]);
      const cx = info.capitalTile.col * TILE + TILE / 2;
      const cy = info.capitalTile.row * TILE + TILE;
      const objs = this.matchObjects;
      const castle = this.add.image(cx, cy, castleKey(mc.color)).setOrigin(0.5, 0.85).setDepth(cy);
      this.castles.set(mc.code, castle);
      objs.push(castle);
      objs.push(this.add.image(cx - 190, cy + 40, houseKey(mc.color, 1)).setOrigin(0.5, 0.85).setScale(0.8).setDepth(cy + 40));
      objs.push(this.add.image(cx + 190, cy + 50, houseKey(mc.color, 2)).setOrigin(0.5, 0.85).setScale(0.8).setDepth(cy + 50));
      const units: UnitType[] = ['Pawn', 'Warrior', 'Archer', 'Lancer', 'Monk'];
      units.forEach((u, i) => {
        const ux = cx - 200 + i * 100;
        const uy = cy + 120;
        objs.push(
          this.add
            .sprite(ux, uy, unitKey(mc.color, u, 'idle'))
            .setScale(u === 'Lancer' ? 0.6 : 1)
            .setDepth(uy)
            .play({ key: unitKey(mc.color, u, 'idle'), startFrame: i }),
        );
      });
      const star = match.viewer === mc.code ? '★ ' : '';
      const name = label(cx, cy - 250, `${star}${info.name}\n${mc.speed}%`, 72, '#ffffff').setOrigin(0.5, 1);
      this.names.set(mc.code, name);
      objs.push(name);
    }

    // Nước chơi được nhưng không tham gia trận này: chỉ hiện tên mờ.
    for (const info of this.map.playable) {
      if (match.countries.some((mc) => mc.code === info.code)) continue;
      const x = info.capitalTile.col * TILE + TILE / 2;
      const y = info.capitalTile.row * TILE + TILE / 2;
      this.matchObjects.push(label(x, y, info.name, 56, '#e8eef2').setOrigin(0.5).setAlpha(0.7));
    }

    this.outlineCountry(this.map.playable.find((p) => p.code === match.viewer) ?? null);

    this.flow = new MatchFlow(match, (a, b) => this.pathBetween(a, b).length, mulberry32(match.seed ^ 0x5eed));
    this.registry.set('flow', this.flow);
    this.director = new CameraDirector();
    this.snapCamera = this.time.now < 3000;
  }

  // ---------------- Diễn biến trận và quân đánh nhau ----------------

  private info(code: string): CountryInfo {
    return this.map.playable.find((p) => p.code === code)!;
  }

  /** Đường bộ giữa thủ đô hai nước (đã tính thì lấy lại). */
  private pathBetween(a: string, b: string): Tile[] {
    const key = `${a}>${b}`;
    let path = this.pathCache.get(key);
    if (!path) {
      path = findPath(this.map, this.info(a).capitalTile, this.info(b).capitalTile) ?? [this.info(a).capitalTile, this.info(b).capitalTile];
      this.pathCache.set(key, path);
    }
    return path;
  }

  private onFlowEvent(e: FlowEvent): void {
    const match = this.flow!.setup;
    if (e.type === 'battle') {
      this.spawnArmy(e.battle);
      this.director.onBattle();
    } else if (e.type === 'battle-end') {
      this.endArmy(e.winner, e.loser);
      const info = this.info(e.loser);
      this.colorCountry(info, 0x2a2a2a);
      this.castles.get(e.loser)?.setTint(0x666666).setAlpha(0.8);
      const name = this.names.get(e.loser);
      if (name) name.setText(`✗ ${info.name}\nBị loại`).setColor('#b0b0b0');
      if (e.loser === match.viewer) this.outlineCountry(null);
    } else if (e.type === 'over') {
      this.clearArmy();
    }
    this.game.events.emit('flow:event', e);
  }

  private colorOf(code: string) {
    return this.flow!.setup.countries.find((c) => c.code === code)!.color;
  }

  private spawnArmy(battle: Battle): void {
    this.clearArmy();
    const path = this.pathBetween(battle.attacker, battle.defender);
    const att = this.colorOf(battle.attacker);
    const def = this.colorOf(battle.defender);
    const unit = (color: typeof att, type: UnitType, x: number, y: number, anim: 'idle' | 'run') => {
      const key = unitKey(color, type, anim);
      const frames = this.anims.get(key)?.frames.length ?? 1;
      return this.add
        .sprite(x, y, key)
        .setScale(type === 'Lancer' ? 0.6 : 1)
        .play({ key, startFrame: Math.floor(Math.random() * frames) });
    };
    const start = this.tileCenter(path[0]);
    const attackers = Array.from({ length: ARMY_SIZE }, (_, i) => unit(att, ARMY_TYPES[i % 3], start.x, start.y, 'run'));
    const home = this.tileCenter(path[path.length - 1]);
    const defenders = Array.from({ length: DEFENDER_SIZE }, (_, i) => {
      const a = (i / DEFENDER_SIZE) * Math.PI * 2;
      return unit(def, ARMY_TYPES[i % 3], home.x + Math.cos(a) * 150, home.y + 120 + Math.sin(a) * 90, 'idle');
    });
    const clash = this.add
      .text(home.x, home.y - 120, '⚔', { fontFamily: 'sans-serif', fontSize: '120px', color: '#ffffff', stroke: '#1b1b1b', strokeThickness: 10 })
      .setOrigin(0.5)
      .setDepth(9.5e5)
      .setVisible(false);
    this.army = { battle, path, attackers, defenders, clash };
  }

  private tileCenter(t: Tile): { x: number; y: number } {
    return { x: t.col * TILE + TILE / 2, y: t.row * TILE + TILE / 2 };
  }

  /** Điểm trên đường đi, `d` tính theo số ô từ đầu đường. */
  private pointOnPath(path: Tile[], d: number): { x: number; y: number } {
    const clamped = Math.max(0, Math.min(path.length - 1, d));
    const i = Math.floor(clamped);
    const a = this.tileCenter(path[i]);
    const b = this.tileCenter(path[Math.min(i + 1, path.length - 1)]);
    const f = clamped - i;
    return { x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f };
  }

  /** Chỗ camera nhìn khi theo trận đánh: đầu đoàn quân, hoặc chiến trường khi đã tới. */
  private armyFocus(): { x: number; y: number } | null {
    const a = this.army;
    if (!a || !a.attackers.length) return null;
    const lead = a.attackers[0];
    return { x: lead.x, y: lead.y };
  }

  /** Đặt vị trí lính theo tiến độ lượt đánh trong MatchFlow (tự nhanh lên khi game tăng tốc). */
  private updateArmy(): void {
    const a = this.army;
    if (!a || !a.attackers[0]?.scene) return;
    const b = a.battle;
    const last = a.path.length - 1;
    const march = Math.min(1, b.elapsed / Math.max(b.marchSeconds, 0.001));
    const lead = march * last;
    const fighting = b.elapsed >= b.marchSeconds && this.flow?.battle === b;
    const t = this.time.now / 1000;
    const home = this.tileCenter(a.path[last]);
    a.attackers.forEach((s, i) => {
      let { x, y } = this.pointOnPath(a.path, lead - (i % 6) * 0.45);
      const side = (Math.floor(i / 6) - 0.5) * 50;
      y += side;
      if (fighting) {
        const ang = (i / a.attackers.length) * Math.PI * 2 + t * 0.6;
        x = home.x + Math.cos(ang) * (110 + 30 * Math.sin(t * 5 + i));
        y = home.y + 110 + Math.sin(ang) * 70;
      }
      s.setFlipX(x < s.x).setPosition(x, y).setDepth(y);
    });
    a.defenders.forEach((s, i) => {
      if (!fighting) return;
      const ang = (i / a.defenders.length) * Math.PI * 2 - t * 0.6;
      const x = home.x + Math.cos(ang) * (80 + 25 * Math.sin(t * 6 + i));
      const y = home.y + 110 + Math.sin(ang) * 50;
      if (s.anims.currentAnim?.key.endsWith('idle')) s.play(s.anims.currentAnim.key.replace('idle', 'run'));
      s.setFlipX(x < s.x).setPosition(x, y).setDepth(y);
    });
    a.clash.setVisible(fighting).setScale(1 + 0.15 * Math.sin(t * 8));
  }

  /** Bên thua mờ dần rồi biến mất; bên thắng ở lại chốc lát. */
  private endArmy(winner: string, loser: string): void {
    const a = this.army;
    if (!a) return;
    this.army = null;
    const loserUnits = a.battle.attacker === loser ? a.attackers : a.defenders;
    const winnerUnits = a.battle.attacker === winner ? a.attackers : a.defenders;
    a.clash.destroy();
    this.tweens.add({ targets: loserUnits, alpha: 0, angle: 90, duration: 900, onComplete: () => loserUnits.forEach((u) => u.destroy()) });
    this.tweens.add({ targets: winnerUnits, alpha: 0, delay: 1800, duration: 700, onComplete: () => winnerUnits.forEach((u) => u.destroy()) });
  }

  private clearArmy(): void {
    const a = this.army;
    if (!a) return;
    this.army = null;
    for (const u of [...a.attackers, ...a.defenders]) u.destroy();
    a.clash.destroy();
  }

  // ---------------- Thử tải: lính chạy ngẫu nhiên trong nước mình ----------------

  private addWalkers(count: number): void {
    const match = this.registry.get('match') as MatchSetup | undefined;
    if (!match) return;
    const types: UnitType[] = ['Warrior', 'Archer', 'Pawn', 'Monk', 'Lancer'];
    for (let i = 0; i < count; i++) {
      const mc = match.countries[(this.walkers.length + i) % match.countries.length];
      const info = this.map.playable.find((p) => p.code === mc.code)!;
      const own = this.ownTiles(info);
      const start = own[Math.floor(Math.random() * own.length)];
      const type = types[Math.floor(Math.random() * types.length)];
      const s = this.add
        .sprite(start.col * TILE + TILE / 2, start.row * TILE + TILE / 2, unitKey(mc.color, type, 'run'))
        .setScale(type === 'Lancer' ? 0.6 : 1)
        .play(unitKey(mc.color, type, 'run'));
      const w = { sprite: s, code: mc.code };
      this.walkers.push(w);
      this.walk(w, own, mc.speed);
    }
    this.registry.set('walkers', this.walkers.length);
  }

  private ownTiles(info: CountryInfo): Array<{ col: number; row: number }> {
    let list = this.ownTilesCache.get(info.code);
    if (list) return list;
    list = [];
    const { col0, row0, col1, row1 } = info.bounds;
    for (let r = row0; r <= row1; r++)
      for (let c = col0; c <= col1; c++)
        if (countryAt(this.map, c, r) === info.index && isWalkable(this.map, c, r) && isBuildable(this.map, c, r))
          list.push({ col: c, row: r });
    this.ownTilesCache.set(info.code, list);
    return list;
  }

  private walk(w: Walker, own: Array<{ col: number; row: number }>, speedPct: number): void {
    if (!w.sprite.scene) return;
    const from = { col: Math.floor(w.sprite.x / TILE), row: Math.floor(w.sprite.y / TILE) };
    // Đi tới một ô gần (tối đa 5 ô) để không băng qua biển.
    const near = own.filter((t) => Math.abs(t.col - from.col) <= 5 && Math.abs(t.row - from.row) <= 5);
    const pool = near.length ? near : own;
    const to = pool[Math.floor(Math.random() * pool.length)];
    const tx = to.col * TILE + TILE / 2;
    const ty = to.row * TILE + TILE / 2;
    const dist = Phaser.Math.Distance.Between(w.sprite.x, w.sprite.y, tx, ty);
    w.sprite.setFlipX(tx < w.sprite.x);
    // 160 px/giây ở Tốc độ 100%.
    const duration = Math.max(200, (dist / (160 * (speedPct / 100))) * 1000);
    this.tweens.add({
      targets: w.sprite,
      x: tx,
      y: ty,
      duration,
      onUpdate: () => w.sprite.setDepth(w.sprite.y),
      onComplete: () => this.walk(w, own, speedPct),
    });
  }

  private clearWalkers(): void {
    for (const w of this.walkers) {
      this.tweens.killTweensOf(w.sprite);
      w.sprite.destroy();
    }
    this.walkers = [];
    this.registry.set('walkers', 0);
  }
}
