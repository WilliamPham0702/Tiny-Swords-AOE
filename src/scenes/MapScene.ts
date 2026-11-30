import Phaser from 'phaser';
import { TILE, castleKey, unitKey, type UnitType } from '../assets';
import { TEAM_TINT, type TeamColor } from '../game/config';
import { CameraDirector, type CameraTarget } from '../game/director';
import { MatchFlow, type Battle, type FlowEvent } from '../game/flow';
import type { MatchSetup } from '../game/match';
import { mulberry32 } from '../game/rng';
import { LAYOUT } from '../layout';
import {
  Terrain,
  buildEuropeMap,
  countryAt,
  findPath,
  isBuildable,
  isGround,
  isWalkable,
  terrainAt,
  type CountryInfo,
  type GameMap,
} from '../map/europe';
import { hasLocalMap } from '../map/local';
import { LocalView } from './LocalView';
import { drawTerrainGrid, edgeBits, makeOverlayTextures } from './terrain';

const MAP_SEED = 20261130;
/** Kích thước một khối để bật/tắt đối tượng ngoài màn hình (ô). */
const CHUNK = 12;
/** Dưới mức zoom này (nhìn toàn cảnh) thì dùng ảnh cây cối vẽ sẵn thay cho từng cây. */
const DETAIL_ZOOM = 0.2;
/** Số pixel mỗi ô trong ảnh toàn cảnh vẽ sẵn. */
const OVERVIEW_PX = 16;

type Tile = { col: number; row: number };
type Space = 'europe' | string;

/** Quân của một lượt đánh: hành quân trên bản đồ châu Âu, giao chiến trên bản đồ riêng của nước bị đánh. */
interface Army {
  battle: Battle;
  path: Tile[];
  marchers: Phaser.GameObjects.Sprite[];
  attackers: Phaser.GameObjects.Sprite[];
  defenders: Phaser.GameObjects.Sprite[];
  entry: { x: number; y: number };
  clash: Phaser.GameObjects.Text;
}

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
  private overviewDecor!: Phaser.GameObjects.Image;
  private walkers: Walker[] = [];
  private matchObjects: Phaser.GameObjects.GameObject[] = [];
  private tintLayer!: Phaser.Tilemaps.TilemapLayer;
  private outlineLayer!: Phaser.Tilemaps.TilemapLayer;
  private teamLayer!: Phaser.Tilemaps.TilemapLayer;
  private solidGid = 0;
  private edgeGid = 0;
  private dragStart: { x: number; y: number; sx: number; sy: number } | null = null;
  private ownTilesCache = new Map<string, Tile[]>();
  private pathCache = new Map<string, Tile[]>();
  private flow: MatchFlow | null = null;
  private director = new CameraDirector();
  private army: Army | null = null;
  private castles = new Map<string, Phaser.GameObjects.Image>();
  private names = new Map<string, Phaser.GameObjects.Text>();
  private locals = new Map<string, LocalView>();
  private localStatic!: Phaser.GameObjects.RenderTexture;
  /** Không gian camera đang nhìn: 'europe' hoặc mã nước (bản đồ riêng). */
  private space: Space = 'europe';
  private switching = false;
  private snapCamera = true;

  constructor() {
    super('map');
  }

  create(): void {
    this.map = buildEuropeMap();
    const worldW = this.map.cols * TILE;
    const worldH = this.map.rows * TILE;

    makeOverlayTextures(this);
    this.setupCamera(worldW, worldH);
    this.drawEurope();
    this.drawCountryOverlays();
    this.drawDecorations();
    this.bakeOverviewDecor();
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
    const cam = this.cameras.main;
    const v = cam.worldView;
    if (this.space === 'europe') this.registry.set('view', { x: v.x / TILE, y: v.y / TILE, w: v.width / TILE, h: v.height / TILE });
    else {
      const b = this.info(this.space)?.bounds;
      if (b) this.registry.set('view', { x: b.col0, y: b.row0, w: b.col1 - b.col0 + 1, h: b.row1 - b.row0 + 1 });
    }
  }

  // ---------------- Camera ----------------

  private setupCamera(worldW: number, worldH: number): void {
    const { map: area } = LAYOUT;
    const cam = this.cameras.main;
    cam.setViewport(area.x, area.y, area.w, area.h);
    cam.setBackgroundColor('#47aba9');
    cam.setZoom(Math.min(area.w / worldW, area.h / worldH));
    cam.centerOn(worldW / 2, worldH / 2);

    // Kéo để xem chỗ khác.
    this.input.on('pointerdown', (p: Phaser.Input.Pointer) => {
      this.dragStart = { x: p.x, y: p.y, sx: cam.scrollX, sy: cam.scrollY };
    });
    this.input.on('pointermove', (p: Phaser.Input.Pointer) => {
      if (!this.dragStart || !p.isDown) return;
      if (Math.abs(p.x - this.dragStart.x) + Math.abs(p.y - this.dragStart.y) > 8) this.director.takeManual(null);
      cam.setScroll(this.dragStart.sx - (p.x - this.dragStart.x) / cam.zoom, this.dragStart.sy - (p.y - this.dragStart.y) / cam.zoom);
    });
    this.input.on('pointerup', () => (this.dragStart = null));
  }

  private onFocus(code: string): void {
    this.director.takeManual({ kind: 'country', code });
  }

  private showOverview(): void {
    this.director.takeManual({ kind: 'overview' });
  }

  /** Không gian, tâm và khung (px thế giới) cho một chỗ cần nhìn. */
  private frameFor(target: CameraTarget): { space: Space; cx: number; cy: number; w: number; h: number } | null {
    if (target.kind === 'overview') {
      const w = this.map.cols * TILE;
      const h = this.map.rows * TILE;
      return { space: 'europe', cx: w / 2, cy: h / 2, w, h };
    }
    if (target.kind === 'battle') {
      const a = this.army;
      if (!a) return null;
      const lead = a.attackers[0]?.visible ? a.attackers[0] : a.marchers[0];
      if (!lead) return null;
      if (a.attackers[0]?.visible) {
        // Giao chiến trên bản đồ riêng của nước bị đánh: nhìn trọn bản đồ đó.
        return this.localFrame(a.battle.defender);
      }
      return { space: 'europe', cx: lead.x, cy: lead.y, w: 22 * TILE, h: 28 * TILE };
    }
    // Nước trong trận: bản đồ riêng phóng to. Nước khác: khung trên bản đồ châu Âu.
    if (this.locals.has(target.code)) return this.localFrame(target.code);
    const info = this.info(target.code);
    if (!info) return null;
    const { col0, row0, col1, row1 } = info.bounds;
    const pad = 1.5;
    return {
      space: 'europe',
      cx: ((col0 + col1 + 1) / 2) * TILE,
      cy: ((row0 + row1 + 1) / 2) * TILE,
      w: (col1 - col0 + 1 + pad * 2) * TILE,
      h: (row1 - row0 + 1 + pad * 2) * TILE,
    };
  }

  private localFrame(code: string) {
    const lv = this.locals.get(code);
    if (!lv) return null;
    return { space: code, cx: lv.center.x, cy: lv.center.y, w: lv.width, h: lv.height };
  }

  /** Lướt camera mượt về chỗ cần nhìn; đổi giữa toàn cảnh và bản đồ riêng thì chuyển cảnh mờ dần. */
  private steerCamera(target: CameraTarget, dt: number): void {
    if (this.switching) return;
    const f = this.frameFor(target);
    if (!f) return;
    this.registry.set('focus', target.kind === 'country' ? target.code : null);
    const cam = this.cameras.main;
    const zoom = Math.min(cam.width / f.w, cam.height / f.h);
    if (f.space !== this.space) {
      const enter = () => {
        this.setSpace(f.space);
        cam.setZoom(zoom);
        cam.centerOn(f.cx, f.cy);
      };
      if (this.snapCamera) {
        this.snapCamera = false;
        enter();
        return;
      }
      this.switching = true;
      cam.fadeOut(220, 15, 28, 36);
      cam.once(Phaser.Cameras.Scene2D.Events.FADE_OUT_COMPLETE, () => {
        enter();
        cam.fadeIn(260, 15, 28, 36);
        this.switching = false;
      });
      return;
    }
    const k = this.snapCamera ? 1 : 1 - Math.exp(-dt * 2.2);
    this.snapCamera = false;
    const z = Math.exp(Math.log(cam.zoom) + (Math.log(zoom) - Math.log(cam.zoom)) * k);
    const mid = cam.midPoint;
    cam.setZoom(z);
    cam.centerOn(mid.x + (f.cx - mid.x) * k, mid.y + (f.cy - mid.y) * k);
  }

  /** Chỉ hiện bản đồ riêng đang xem (các bản đồ khác ẩn cho nhẹ máy). */
  private setSpace(space: Space): void {
    this.space = space;
    for (const [code, lv] of this.locals) if (code !== space) lv.setVisible(false);
    this.locals.get(space)?.setVisible(true);
    this.localStatic.setVisible(this.locals.has(space));
  }

  // ---------------- Bản đồ châu Âu ----------------

  private drawEurope(): void {
    const m = this.map;
    const drawn = drawTerrainGrid(
      this,
      { cols: m.cols, rows: m.rows, terrainAt: (c, r) => terrainAt(m, c, r), ground: (c, r) => isGround(m, c, r), bridges: m.bridges },
      0,
      0,
      MAP_SEED + 5,
    );
    for (const f of drawn.foam) this.addToChunk(f.c, f.r, f.sprite);
  }

  /** Đường biên giới thật giữa mọi nước, lớp tô màu nước tham gia, lớp viền vàng nước người xem. */
  private drawCountryOverlays(): void {
    const m = this.map;
    const tm = this.make.tilemap({ tileWidth: TILE, tileHeight: TILE, width: m.cols, height: m.rows });
    const solid = tm.addTilesetImage('solid', 'solid', TILE, TILE, 0, 0)!;
    const edges = tm.addTilesetImage('edges', 'edges', TILE, TILE, 0, 0)!;
    this.solidGid = solid.firstgid;
    this.edgeGid = edges.firstgid;
    this.tintLayer = tm.createBlankLayer('tint', solid, 0, 0)!.setDepth(-14).setAlpha(0.14);
    this.teamLayer = tm.createBlankLayer('team', edges, 0, 0)!.setDepth(-12.5);
    const borders = tm.createBlankLayer('borders', edges, 0, 0)!.setDepth(-13).setAlpha(0.75);
    this.outlineLayer = tm.createBlankLayer('outline', edges, 0, 0)!.setDepth(-12);
    this.tweens.add({ targets: this.outlineLayer, alpha: 0.35, duration: 700, yoyo: true, repeat: -1 });

    for (let r = 0; r < m.rows; r++)
      for (let c = 0; c < m.cols; c++) {
        const own = countryAt(m, c, r);
        if (own < 0) continue;
        const bits = edgeBits(c, r, (x, y) => {
          const n = countryAt(m, x, y);
          return n >= 0 && n !== own;
        });
        if (bits) borders.putTileAt(this.edgeGid + bits, c, r);
      }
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
        const bits = edgeBits(c, r, (x, y) => countryAt(this.map, x, y) !== info.index);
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
        const bits = edgeBits(c, r, (x, y) => countryAt(this.map, x, y) !== info.index);
        if (bits) this.outlineLayer.putTileAt(this.edgeGid + bits, c, r).tint = 0xffe066;
      }
  }

  /** Cây cối, đá, mỏ vàng, cừu theo mật độ rừng thật; chỉ hiện khi phóng to (bật/tắt theo khối). */
  private drawDecorations(): void {
    const m = this.map;
    const rand = mulberry32(MAP_SEED);
    const tree = (x: number, y: number, scale: number) => {
      const i = 1 + Math.floor(rand() * 4);
      const frame = Math.floor(rand() * 6);
      const o = rand() < 0.08 ? this.add.sprite(x, y, `tree${i}`).play({ key: `tree${i}`, startFrame: frame }) : this.add.image(x, y, `tree${i}`, frame);
      return o.setOrigin(0.5, 0.9).setScale(scale);
    };
    for (let r = 0; r < m.rows; r++)
      for (let c = 0; c < m.cols; c++) {
        if (countryAt(m, c, r) < 0) continue;
        const t = terrainAt(m, c, r);
        if (t === Terrain.River || t === Terrain.Lake) continue;
        const density = m.trees[r * m.cols + c];
        const jitter = () => (rand() - 0.5) * 44;
        const x = c * TILE + TILE / 2;
        const y = r * TILE + TILE / 2;
        const objs: Array<Phaser.GameObjects.Image | Phaser.GameObjects.Sprite> = [];
        if (t === Terrain.Forest) for (let k = 0; k < 1 + Math.round(density / 4); k++) objs.push(tree(x + jitter(), y + jitter(), 0.55));
        else if (t === Terrain.Mountain) {
          const roll = rand();
          if (roll < 0.3) objs.push(this.add.image(x + jitter(), y + jitter(), `rock${1 + Math.floor(rand() * 4)}`).setScale(1.1));
          else if (roll < 0.38) objs.push(this.add.image(x, y, `gold${1 + Math.floor(rand() * 6)}`).setScale(0.6));
          if (rand() < density / 10) objs.push(tree(x + jitter(), y + jitter(), 0.5));
        } else {
          if (rand() < density / 9) objs.push(tree(x + jitter(), y + jitter(), 0.55));
          if (t === Terrain.Dry && rand() < 0.15) objs.push(this.add.image(x + jitter(), y + jitter(), `rock${1 + Math.floor(rand() * 4)}`));
          if (t === Terrain.Steppe && rand() < 0.12) objs.push(this.add.image(x + jitter(), y + jitter(), `bush${1 + Math.floor(rand() * 4)}`).setScale(0.6));
          if ((t === Terrain.Steppe || t === Terrain.Plain) && rand() < 0.04)
            objs.push(this.add.sprite(x, y, 'sheep').setScale(0.7).play({ key: 'sheep', startFrame: Math.floor(rand() * 6) }));
        }
        for (const o of objs) {
          o.setDepth(o.y);
          this.addToChunk(c, r, o);
        }
      }
  }

  /**
   * Ảnh toàn cảnh vẽ sẵn (OVERVIEW_PX px mỗi ô): cây nhỏ dày theo mật độ rừng thật, đá trên núi, bụi ở thảo nguyên.
   * Nhìn toàn cảnh vẫn thấy rừng núi chi tiết mà không phải vẽ hàng chục nghìn cây.
   */
  private bakeOverviewDecor(): void {
    const m = this.map;
    const key = 'overview-decor';
    const s = OVERVIEW_PX / TILE;
    if (!this.textures.exists(key)) {
      const tex = this.textures.createCanvas(key, m.cols * OVERVIEW_PX, m.rows * OVERVIEW_PX)!;
      const ctx = tex.getContext();
      const rand = mulberry32(MAP_SEED + 9);
      const draw = (texKey: string, frameIndex: number | string, cx: number, cy: number, scale: number, originY = 0.9) => {
        const f = this.textures.getFrame(texKey, frameIndex);
        const w = f.cutWidth * scale;
        const h = f.cutHeight * scale;
        ctx.drawImage(f.source.image as CanvasImageSource, f.cutX, f.cutY, f.cutWidth, f.cutHeight, cx - w / 2, cy - h * originY, w, h);
      };
      // Vẽ từ trên xuống để cây phía dưới đè cây phía trên.
      for (let r = 0; r < m.rows; r++)
        for (let c = 0; c < m.cols; c++) {
          if (countryAt(m, c, r) < 0) continue;
          const t = terrainAt(m, c, r);
          if (t === Terrain.River || t === Terrain.Lake) continue;
          const density = m.trees[r * m.cols + c];
          const x = (c + 0.5) * OVERVIEW_PX;
          const y = (r + 0.5) * OVERVIEW_PX;
          const j = () => (rand() - 0.5) * OVERVIEW_PX * 0.9;
          let n = 0;
          if (t === Terrain.Forest) n = 2 + Math.round(density / 2);
          else if (t === Terrain.Mountain) n = Math.round(density / 4);
          else n = rand() < density / 16 ? 1 : 0;
          if (t === Terrain.Mountain) {
            const k = 1 + Math.floor(rand() * 2);
            for (let i = 0; i < k; i++) draw(`rock${1 + Math.floor(rand() * 4)}`, 0, x + j(), y + j(), s * 2, 0.6);
          }
          if (t === Terrain.Steppe && rand() < 0.4) draw(`bush${1 + Math.floor(rand() * 4)}`, 0, x + j(), y + j(), s * 0.8, 0.7);
          if (t === Terrain.Dry && rand() < 0.3) draw(`rock${1 + Math.floor(rand() * 4)}`, 0, x + j(), y + j(), s * 1.2, 0.6);
          const pts = Array.from({ length: n }, () => ({ x: x + j(), y: y + j() })).sort((a, b) => a.y - b.y);
          for (const p of pts) draw(`tree${1 + Math.floor(rand() * 4)}`, Math.floor(rand() * 6), p.x, p.y + OVERVIEW_PX * 0.3, s * 0.6);
        }
      tex.refresh();
    }
    this.overviewDecor = this.add.image(0, 0, key).setOrigin(0).setScale(1 / s).setDepth(-11);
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
    const cam = this.cameras.main;
    const v = cam.worldView;
    const span = TILE * CHUNK;
    const next = new Set<number>();
    const detail = this.space === 'europe' && cam.zoom >= DETAIL_ZOOM;
    // Nhìn toàn cảnh thì dùng ảnh vẽ sẵn thay cho từng cây.
    this.overviewDecor?.setVisible(this.space === 'europe' && !detail);
    if (detail) {
      const c0 = Math.floor(v.x / span) - 1;
      const c1 = Math.floor((v.x + v.width) / span) + 1;
      const r0 = Math.floor(v.y / span) - 1;
      const r1 = Math.floor((v.y + v.height) / span) + 1;
      for (let r = r0; r <= r1; r++) for (let c = c0; c <= c1; c++) next.add(r * 1000 + c);
    }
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

  /** Tô màu các nước tham gia, dựng bản đồ riêng của 5 nước; camera theo nước người xem. */
  private applyMatch(match: MatchSetup): void {
    this.clearArmy();
    for (const o of this.matchObjects) o.destroy();
    this.matchObjects = [];
    this.castles.clear();
    this.names.clear();
    for (const lv of this.locals.values()) lv.destroy();
    this.locals.clear();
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

    // Bản đồ riêng đặt bên phải bản đồ châu Âu, mỗi nước một ô.
    const baseX = (this.map.cols + 12) * TILE;
    this.localStatic ??= this.add.renderTexture(0, 0, 24 * TILE, 32 * TILE).setOrigin(0).setDepth(-10);
    match.countries.forEach((mc, slot) => {
      const info = this.info(mc.code)!;
      this.colorCountry(info, TEAM_TINT[mc.color]);
      const cx = info.capitalTile.col * TILE + TILE / 2;
      const cy = info.capitalTile.row * TILE + TILE;
      const castle = this.add.image(cx, cy, castleKey(mc.color)).setOrigin(0.5, 0.85).setDepth(cy);
      this.castles.set(mc.code, castle);
      this.matchObjects.push(castle);
      const star = match.viewer === mc.code ? '★ ' : '';
      const name = label(cx, cy - 250, `${star}${info.name}\n${mc.speed}%`, 72, '#ffffff').setOrigin(0.5, 1);
      this.names.set(mc.code, name);
      this.matchObjects.push(name);
      if (hasLocalMap(mc.code))
        this.locals.set(
          mc.code,
          new LocalView(this, {
            code: mc.code,
            name: info.name,
            color: mc.color,
            speed: mc.speed,
            viewer: match.viewer === mc.code,
            ox: baseX + slot * 30 * TILE,
            oy: 0,
            staticLayer: this.localStatic,
          }),
        );
    });

    // Nước chơi được nhưng không tham gia trận này: chỉ hiện tên mờ.
    for (const info of this.map.playable) {
      if (match.countries.some((mc) => mc.code === info.code)) continue;
      const x = info.capitalTile.col * TILE + TILE / 2;
      const y = info.capitalTile.row * TILE + TILE / 2;
      this.matchObjects.push(label(x, y, info.name, 56, '#e8eef2').setOrigin(0.5).setAlpha(0.7));
    }

    this.outlineCountry(this.info(match.viewer) ?? null);
    this.flow = new MatchFlow(match, (a, b) => this.pathBetween(a, b).length, mulberry32(match.seed ^ 0x5eed));
    this.registry.set('flow', this.flow);
    this.director = new CameraDirector();
    this.setSpace(this.space);
    this.snapCamera = this.time.now < 3000;
  }

  // ---------------- Diễn biến trận và quân đánh nhau ----------------

  private info(code: string): CountryInfo | undefined {
    return this.map.playable.find((p) => p.code === code);
  }

  /** Đường bộ giữa thủ đô hai nước (đã tính thì lấy lại). */
  private pathBetween(a: string, b: string): Tile[] {
    const key = `${a}>${b}`;
    let path = this.pathCache.get(key);
    if (!path) {
      const ia = this.info(a)!;
      const ib = this.info(b)!;
      path = findPath(this.map, ia.capitalTile, ib.capitalTile) ?? [ia.capitalTile, ib.capitalTile];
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
      const info = this.info(e.loser)!;
      this.colorCountry(info, 0x2a2a2a);
      this.castles.get(e.loser)?.setTint(0x666666).setAlpha(0.8);
      this.names.get(e.loser)?.setText(`✗ ${info.name}\nBị loại`).setColor('#b0b0b0');
      this.locals.get(e.loser)?.eliminate();
      if (e.loser === match.viewer) this.outlineCountry(null);
    } else if (e.type === 'over') {
      this.clearArmy();
    }
    this.game.events.emit('flow:event', e);
  }

  private colorOf(code: string): TeamColor {
    return this.flow!.setup.countries.find((c) => c.code === code)!.color;
  }

  private makeUnit(color: TeamColor, type: UnitType, x: number, y: number, anim: 'idle' | 'run'): Phaser.GameObjects.Sprite {
    const key = unitKey(color, type, anim);
    const frames = this.anims.get(key)?.frames.length ?? 1;
    return this.add
      .sprite(x, y, key)
      .setScale(type === 'Lancer' ? 0.55 : 0.9)
      .play({ key, startFrame: Math.floor(Math.random() * frames) });
  }

  private spawnArmy(battle: Battle): void {
    this.clearArmy();
    const path = this.pathBetween(battle.attacker, battle.defender);
    const att = this.colorOf(battle.attacker);
    const def = this.colorOf(battle.defender);
    const start = this.tileCenter(path[0]);
    const marchers = Array.from({ length: ARMY_SIZE }, (_, i) => this.makeUnit(att, ARMY_TYPES[i % 3], start.x, start.y, 'run'));

    // Trên bản đồ riêng của nước bị đánh: quân thủ quanh thành, quân địch vào từ mép theo hướng nước tấn công.
    const lv = this.locals.get(battle.defender);
    const home = lv?.castlePos ?? this.tileCenter(path[path.length - 1]);
    const a = this.info(battle.attacker)!.capitalTile;
    const d = this.info(battle.defender)!.capitalTile;
    const entry = lv?.entryPoint(a.col - d.col, a.row - d.row) ?? home;
    const attackers = Array.from({ length: ARMY_SIZE }, (_, i) =>
      this.makeUnit(att, ARMY_TYPES[i % 3], entry.x, entry.y, 'run').setVisible(false),
    );
    const defenders = Array.from({ length: DEFENDER_SIZE }, (_, i) => {
      const ang = (i / DEFENDER_SIZE) * Math.PI * 2;
      return this.makeUnit(def, ARMY_TYPES[i % 3], home.x + Math.cos(ang) * 150, home.y + 110 + Math.sin(ang) * 70, 'idle').setVisible(false);
    });
    const clash = this.add
      .text(home.x, home.y - 120, '⚔', { fontFamily: 'sans-serif', fontSize: '110px', color: '#ffffff', stroke: '#1b1b1b', strokeThickness: 10 })
      .setOrigin(0.5)
      .setDepth(9.5e5)
      .setVisible(false);
    this.army = { battle, path, marchers, attackers, defenders, entry, clash };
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

  /** Đặt vị trí lính theo tiến độ lượt đánh trong MatchFlow (tự nhanh lên khi game tăng tốc). */
  private updateArmy(): void {
    const a = this.army;
    if (!a || !a.marchers[0]?.scene) return;
    const b = a.battle;
    const last = a.path.length - 1;
    const marching = b.elapsed < b.marchSeconds;
    const t = this.time.now / 1000;

    // Hành quân trên bản đồ châu Âu.
    const lead = Math.min(1, b.elapsed / Math.max(b.marchSeconds, 0.001)) * last;
    a.marchers.forEach((s, i) => {
      s.setVisible(marching);
      if (!marching) return;
      const p = this.pointOnPath(a.path, lead - (i % 6) * 0.45);
      const y = p.y + (Math.floor(i / 6) - 0.5) * 50;
      s.setFlipX(p.x < s.x).setPosition(p.x, y).setDepth(y);
    });

    // Giao chiến trên bản đồ riêng của nước bị đánh.
    const home = this.locals.get(b.defender)?.castlePos ?? this.tileCenter(a.path[last]);
    const fight = Math.max(0, b.elapsed - b.marchSeconds) / Math.max(b.fightSeconds, 0.001);
    const approach = Math.min(1, fight / 0.35);
    a.attackers.forEach((s, i) => {
      s.setVisible(!marching);
      if (marching) return;
      const ang = (i / a.attackers.length) * Math.PI * 2 + t * 0.6;
      const ringX = home.x + Math.cos(ang) * (120 + 30 * Math.sin(t * 5 + i));
      const ringY = home.y + 110 + Math.sin(ang) * 70;
      const sx = a.entry.x + ((i % 4) - 1.5) * 40;
      const sy = a.entry.y + (Math.floor(i / 4) - 1) * 40;
      const x = sx + (ringX - sx) * approach;
      const y = sy + (ringY - sy) * approach;
      s.setFlipX(x < s.x).setPosition(x, y).setDepth(y);
    });
    a.defenders.forEach((s, i) => {
      s.setVisible(!marching);
      if (marching || approach < 1) return;
      const ang = (i / a.defenders.length) * Math.PI * 2 - t * 0.6;
      const x = home.x + Math.cos(ang) * (80 + 25 * Math.sin(t * 6 + i));
      const y = home.y + 110 + Math.sin(ang) * 50;
      if (s.anims.currentAnim?.key.endsWith('idle')) s.play(s.anims.currentAnim.key.replace('idle', 'run'));
      s.setFlipX(x < s.x).setPosition(x, y).setDepth(y);
    });
    a.clash.setVisible(!marching && approach >= 1).setScale(1 + 0.15 * Math.sin(t * 8));
  }

  /** Bên thua mờ dần rồi biến mất; bên thắng ở lại chốc lát. */
  private endArmy(winner: string, loser: string): void {
    const a = this.army;
    if (!a) return;
    this.army = null;
    for (const s of a.marchers) s.destroy();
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
    for (const u of [...a.marchers, ...a.attackers, ...a.defenders]) u.destroy();
    a.clash.destroy();
  }

  // ---------------- Thử tải: lính chạy ngẫu nhiên trong nước mình ----------------

  private addWalkers(count: number): void {
    const match = this.registry.get('match') as MatchSetup | undefined;
    if (!match) return;
    const types: UnitType[] = ['Warrior', 'Archer', 'Pawn', 'Monk', 'Lancer'];
    for (let i = 0; i < count; i++) {
      const mc = match.countries[(this.walkers.length + i) % match.countries.length];
      const info = this.info(mc.code)!;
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

  private ownTiles(info: CountryInfo): Tile[] {
    let list = this.ownTilesCache.get(info.code);
    if (list) return list;
    list = [];
    const { col0, row0, col1, row1 } = info.bounds;
    for (let r = row0; r <= row1; r++)
      for (let c = col0; c <= col1; c++)
        if (countryAt(this.map, c, r) === info.index && isWalkable(this.map, c, r) && isBuildable(this.map, c, r)) list.push({ col: c, row: r });
    this.ownTilesCache.set(info.code, list);
    return list;
  }

  private walk(w: Walker, own: Tile[], speedPct: number): void {
    if (!w.sprite.scene) return;
    const from = { col: Math.floor(w.sprite.x / TILE), row: Math.floor(w.sprite.y / TILE) };
    const near = own.filter((t) => Math.abs(t.col - from.col) <= 5 && Math.abs(t.row - from.row) <= 5);
    const pool = near.length ? near : own;
    const to = pool[Math.floor(Math.random() * pool.length)];
    const tx = to.col * TILE + TILE / 2;
    const ty = to.row * TILE + TILE / 2;
    const dist = Phaser.Math.Distance.Between(w.sprite.x, w.sprite.y, tx, ty);
    w.sprite.setFlipX(tx < w.sprite.x);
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
