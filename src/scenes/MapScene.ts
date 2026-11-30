import Phaser from 'phaser';
import { TILE, castleKey, houseKey, unitKey, type UnitType } from '../assets';
import { TEAM_COLORS, TEAM_TINT } from '../game/config';
import type { MatchSetup } from '../game/match';
import { mulberry32 } from '../game/rng';
import { LAYOUT } from '../layout';
import { buildEuropeMap, isLand, isWalkable, landTileIndex, ownerAt, type GameMap } from '../map/europe';

const MAP_SEED = 20261130;

interface Walker {
  sprite: Phaser.GameObjects.Sprite;
  country: number;
}

export class MapScene extends Phaser.Scene {
  private map!: GameMap;
  private landTiles: Array<{ col: number; row: number; owner: number }> = [];
  private walkers: Walker[] = [];
  private viewerOutline?: Phaser.GameObjects.Graphics;
  /** Đối tượng vẽ theo trận (lâu đài, lính mẫu, tên nước); xóa khi sang ván mới. */
  private matchObjects: Phaser.GameObjects.GameObject[] = [];

  constructor() {
    super('map');
  }

  create(): void {
    this.map = buildEuropeMap();
    const { cols, rows } = this.map;
    const worldW = cols * TILE;
    const worldH = rows * TILE;

    for (let r = 0; r < rows; r++)
      for (let c = 0; c < cols; c++) {
        const o = ownerAt(this.map, c, r);
        if (o >= 0) this.landTiles.push({ col: c, row: r, owner: o });
      }

    this.setupCamera(worldW, worldH);
    this.drawWater(worldW, worldH);
    this.drawLand();
    this.drawBridges();
    this.drawBorders();
    this.drawDecorations();
    this.drawClouds(worldW, worldH);

    this.game.events.on('match:changed', this.applyMatch, this);
    this.game.events.on('stress:add', this.addWalkers, this);
    this.game.events.on('stress:clear', this.clearWalkers, this);
    this.events.once(Phaser.Scenes.Events.SHUTDOWN, () => {
      this.game.events.off('match:changed', this.applyMatch, this);
      this.game.events.off('stress:add', this.addWalkers, this);
      this.game.events.off('stress:clear', this.clearWalkers, this);
    });

    const match = this.registry.get('match') as MatchSetup | undefined;
    if (match) this.applyMatch(match);

    const stress = Number(new URLSearchParams(location.search).get('stress') ?? 0);
    if (stress > 0) this.addWalkers(stress);
    this.registry.set('walkers', this.walkers.length);
  }

  private setupCamera(worldW: number, worldH: number): void {
    const { map: area } = LAYOUT;
    const cam = this.cameras.main;
    cam.setViewport(area.x, area.y, area.w, area.h);
    const zoom = Math.min(area.w / worldW, area.h / worldH);
    cam.setZoom(zoom);
    cam.centerOn(worldW / 2, worldH / 2);
    cam.setBackgroundColor('#47aba9');
  }

  private drawWater(worldW: number, worldH: number): void {
    const pad = TILE * 8;
    this.add.tileSprite(-pad, -pad, worldW + pad * 2, worldH + pad * 2, 'water').setOrigin(0).setDepth(-20);
  }

  private drawLand(): void {
    const { cols, rows } = this.map;
    const tm = this.make.tilemap({ tileWidth: TILE, tileHeight: TILE, width: cols, height: rows });
    const tiles = tm.addTilesetImage('land', 'land', TILE, TILE, 0, 0)!;
    const layer = tm.createBlankLayer('ground', tiles)!;
    layer.setDepth(-5);

    for (const t of this.landTiles) {
      const n = isLand(this.map, t.col, t.row - 1);
      const e = isLand(this.map, t.col + 1, t.row);
      const s = isLand(this.map, t.col, t.row + 1);
      const w = isLand(this.map, t.col - 1, t.row);
      layer.putTileAt(landTileIndex(n, e, s, w), t.col, t.row);
      if (!(n && e && s && w)) {
        // Bọt sóng dưới các ô ven biển.
        this.add
          .sprite(t.col * TILE + TILE / 2, t.row * TILE + TILE / 2, 'foam')
          .setDepth(-10)
          .play({ key: 'foam', startFrame: (t.col * 7 + t.row * 3) % 16 });
      }
    }
  }

  /** Cầu gỗ nối đảo (Bridge_All.png của Update 010, lưới 3x4 ô 64px). */
  private drawBridges(): void {
    for (const b of this.map.bridges) {
      const x = b.col * TILE + TILE / 2;
      const y = b.row * TILE + TILE / 2;
      let frame: number;
      if (b.dir === 'h') {
        const left = !isWalkable(this.map, b.col - 1, b.row) || isLand(this.map, b.col - 1, b.row);
        const right = !isWalkable(this.map, b.col + 1, b.row) || isLand(this.map, b.col + 1, b.row);
        frame = left && !right ? 0 : right && !left ? 2 : 1;
      } else {
        const top = isLand(this.map, b.col, b.row - 1);
        const bottom = isLand(this.map, b.col, b.row + 1);
        frame = top && !bottom ? 3 : bottom && !top ? 9 : 6;
      }
      this.add.image(x, y, 'bridge', frame).setDepth(-6);
    }
  }

  /** Tô màu từng nước và vẽ đường biên giới. */
  private drawBorders(): void {
    const fill = this.add.graphics().setDepth(-4);
    const lines = this.add.graphics().setDepth(-3);
    for (const t of this.landTiles) {
      const tint = TEAM_TINT[TEAM_COLORS[t.owner]];
      fill.fillStyle(tint, 0.22).fillRect(t.col * TILE, t.row * TILE, TILE, TILE);
    }
    lines.lineStyle(10, 0xffffff, 0.75);
    for (const t of this.landTiles) {
      const x = t.col * TILE;
      const y = t.row * TILE;
      const right = ownerAt(this.map, t.col + 1, t.row);
      const down = ownerAt(this.map, t.col, t.row + 1);
      if (right >= 0 && right !== t.owner) lines.lineBetween(x + TILE, y, x + TILE, y + TILE);
      if (down >= 0 && down !== t.owner) lines.lineBetween(x, y + TILE, x + TILE, y + TILE);
    }
  }

  private drawDecorations(): void {
    const rand = mulberry32(MAP_SEED);
    const caps = this.map.countries.map((c) => c.capital);
    for (const t of this.landTiles) {
      const interior =
        isLand(this.map, t.col, t.row - 1) &&
        isLand(this.map, t.col + 1, t.row) &&
        isLand(this.map, t.col, t.row + 1) &&
        isLand(this.map, t.col - 1, t.row);
      if (!interior) continue;
      if (caps.some((c) => Math.abs(c.col - t.col) <= 3 && Math.abs(c.row - t.row) <= 3)) continue;
      const x = t.col * TILE + TILE / 2 + (rand() - 0.5) * 24;
      const y = t.row * TILE + TILE / 2 + (rand() - 0.5) * 24;
      const r = rand();
      if (r < 0.1) {
        const i = 1 + Math.floor(rand() * 4);
        this.add
          .sprite(x, y + 40, `tree${i}`)
          .setOrigin(0.5, 1)
          .setScale(0.7)
          .setDepth(y)
          .play({ key: `tree${i}`, startFrame: Math.floor(rand() * 8) });
      } else if (r < 0.12) {
        this.add.image(x, y, `gold${1 + Math.floor(rand() * 6)}`).setScale(0.7).setDepth(y);
      } else if (r < 0.14) {
        this.add.sprite(x, y, 'sheep').setScale(0.7).setDepth(y).play({ key: 'sheep', startFrame: Math.floor(rand() * 6) });
      } else if (r < 0.17) {
        this.add.image(x, y, `rock${1 + Math.floor(rand() * 4)}`).setDepth(y);
      }
    }
  }

  private drawClouds(worldW: number, worldH: number): void {
    const rand = mulberry32(MAP_SEED + 1);
    for (let i = 0; i < 5; i++) {
      const cloud = this.add
        .image(rand() * worldW, rand() * worldH, `cloud${1 + Math.floor(rand() * 8)}`)
        .setAlpha(0.55)
        .setScale(2)
        .setDepth(100000);
      this.tweens.add({
        targets: cloud,
        x: cloud.x + worldW + 1200,
        duration: 120000 + rand() * 60000,
        repeat: -1,
        onRepeat: () => (cloud.x = -1200),
      });
    }
  }

  /** Vẽ lâu đài, nhà, lính mẫu và tên nước; làm nổi nước của người xem. */
  private applyMatch(match: MatchSetup): void {
    for (const o of this.matchObjects) o.destroy();
    this.matchObjects = [];
    this.viewerOutline?.destroy();

    for (const country of this.map.countries) {
      const color = TEAM_COLORS[country.id];
      const cx = country.capital.col * TILE + TILE / 2;
      const cy = country.capital.row * TILE + TILE;
      const objs = this.matchObjects;

      objs.push(this.add.image(cx, cy, castleKey(color)).setOrigin(0.5, 0.85).setDepth(cy));
      objs.push(this.add.image(cx - 190, cy + 40, houseKey(color, 1)).setOrigin(0.5, 0.85).setScale(0.8).setDepth(cy + 40));
      objs.push(this.add.image(cx + 190, cy + 50, houseKey(color, 2)).setOrigin(0.5, 0.85).setScale(0.8).setDepth(cy + 50));

      const units: UnitType[] = ['Pawn', 'Warrior', 'Archer', 'Lancer', 'Monk'];
      units.forEach((u, i) => {
        const ux = cx - 200 + i * 100;
        const uy = cy + 120;
        objs.push(
          this.add
            .sprite(ux, uy, unitKey(color, u, 'idle'))
            .setScale(u === 'Lancer' ? 0.6 : 1)
            .setDepth(uy)
            .play({ key: unitKey(color, u, 'idle'), startFrame: i }),
        );
      });

      const speed = match.speeds[country.id];
      const isViewer = match.viewerCountry === country.id;
      objs.push(
        this.add
          .text(cx, cy - 300, `${isViewer ? '★ ' : ''}${country.name}\n${speed}%`, {
            fontFamily: 'sans-serif',
            fontStyle: 'bold',
            fontSize: '84px',
            color: '#ffffff',
            align: 'center',
            stroke: '#1b1b1b',
            strokeThickness: 14,
          })
          .setOrigin(0.5, 1)
          .setDepth(90000),
      );
    }

    this.viewerOutline = this.drawCountryOutline(match.viewerCountry);
  }

  private drawCountryOutline(id: number): Phaser.GameObjects.Graphics {
    const g = this.add.graphics().setDepth(-2);
    g.lineStyle(16, 0xffe066, 1);
    for (const t of this.landTiles) {
      if (t.owner !== id) continue;
      const x = t.col * TILE;
      const y = t.row * TILE;
      if (ownerAt(this.map, t.col, t.row - 1) !== id) g.lineBetween(x, y, x + TILE, y);
      if (ownerAt(this.map, t.col + 1, t.row) !== id) g.lineBetween(x + TILE, y, x + TILE, y + TILE);
      if (ownerAt(this.map, t.col, t.row + 1) !== id) g.lineBetween(x, y + TILE, x + TILE, y + TILE);
      if (ownerAt(this.map, t.col - 1, t.row) !== id) g.lineBetween(x, y, x, y + TILE);
    }
    this.tweens.add({ targets: g, alpha: 0.35, duration: 700, yoyo: true, repeat: -1 });
    return g;
  }

  // ---- Thử tải: lính chạy ngẫu nhiên trong nước mình để đo FPS trên iPad ----

  private addWalkers(count: number): void {
    const match = this.registry.get('match') as MatchSetup | undefined;
    const rand = Math.random;
    const types: UnitType[] = ['Warrior', 'Archer', 'Pawn', 'Monk', 'Lancer'];
    for (let i = 0; i < count; i++) {
      const country = (this.walkers.length + i) % 5;
      const own = this.landTiles.filter((t) => t.owner === country);
      const start = own[Math.floor(rand() * own.length)];
      const type = types[Math.floor(rand() * types.length)];
      const color = TEAM_COLORS[country];
      const s = this.add
        .sprite(start.col * TILE + TILE / 2, start.row * TILE + TILE / 2, unitKey(color, type, 'run'))
        .setScale(type === 'Lancer' ? 0.6 : 1)
        .play(unitKey(color, type, 'run'));
      const w = { sprite: s, country };
      this.walkers.push(w);
      this.walk(w, own, match?.speeds[country] ?? 100);
    }
    this.registry.set('walkers', this.walkers.length);
  }

  private walk(w: Walker, own: Array<{ col: number; row: number }>, speedPct: number): void {
    if (!w.sprite.active) return;
    const to = own[Math.floor(Math.random() * own.length)];
    const tx = to.col * TILE + TILE / 2;
    const ty = to.row * TILE + TILE / 2;
    const dist = Phaser.Math.Distance.Between(w.sprite.x, w.sprite.y, tx, ty);
    w.sprite.setFlipX(tx < w.sprite.x);
    // 160 px/giây ở Tốc độ 100%.
    const duration = (dist / (160 * (speedPct / 100))) * 1000;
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
