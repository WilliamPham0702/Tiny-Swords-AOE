import Phaser from 'phaser';
import { MATCH_SECONDS, TEAM_TINT } from '../game/config';
import { createMatch, type MatchSetup } from '../game/match';
import { LAYOUT } from '../layout';
import { PLAYABLE, Terrain, buildEuropeMap, type GameMap } from '../map/europe';

const FONT = 'sans-serif';
/** Màu bản đồ nhỏ theo địa hình. */
const MINI_COLORS: Record<number, string> = {
  [Terrain.Sea]: '#2c6f86',
  [Terrain.Foreign]: '#6d7a80',
  [Terrain.Lake]: '#4fa3c7',
  [Terrain.River]: '#3d8fd1',
  [Terrain.Plain]: '#9cc25a',
  [Terrain.Forest]: '#3f7f3a',
  [Terrain.Mountain]: '#8b7b68',
  [Terrain.Steppe]: '#c9bd6a',
  [Terrain.Dry]: '#d6a866',
};

export class UIScene extends Phaser.Scene {
  private match!: MatchSetup;
  private map!: GameMap;
  private remaining = MATCH_SECONDS;
  private cards: Phaser.GameObjects.Container[] = [];
  private timerText!: Phaser.GameObjects.Text;
  private statsText!: Phaser.GameObjects.Text;
  private miniView!: Phaser.GameObjects.Graphics;
  private miniMarks!: Phaser.GameObjects.Graphics;
  private mini = { x: 0, y: 0, scale: 1 };

  constructor() {
    super('ui');
  }

  create(): void {
    this.map = buildEuropeMap();
    const { hud, footer } = LAYOUT;
    this.add.rectangle(hud.x, hud.y, hud.w, hud.h, 0x14232e, 0.94).setOrigin(0);
    this.add.rectangle(footer.x, footer.y, footer.w, footer.h, 0x14232e, 0.94).setOrigin(0);

    this.add.text(hud.x + 16, hud.y + 12, 'TINY SWORDS AOE', { fontFamily: FONT, fontStyle: 'bold', fontSize: '26px', color: '#f2c14e' });
    this.timerText = this.add
      .text(hud.x + hud.w - 16, hud.y + 12, '', { fontFamily: FONT, fontStyle: 'bold', fontSize: '26px', color: '#ffffff' })
      .setOrigin(1, 0);

    this.statsText = this.add.text(footer.x + 16, footer.y + 10, '', { fontFamily: 'monospace', fontSize: '19px', color: '#cfe3ef' });

    const labels: Array<[string, () => void]> = [
      ['Ván mới', () => this.newMatch()],
      ['Toàn cảnh', () => this.game.events.emit('camera:overview')],
      ['+100 lính', () => this.game.events.emit('stress:add', 100)],
      ['Xóa lính', () => this.game.events.emit('stress:clear')],
    ];
    const gap = 12;
    const btnW = (footer.w - gap * (labels.length + 1)) / labels.length;
    labels.forEach(([text, fn], i) => this.makeButton(gap + i * (btnW + gap), footer.y + footer.h - 44, btnW, text, fn));

    this.createMinimap();
    this.newMatch();
    this.time.addEvent({ delay: 1000, loop: true, callback: () => this.tick() });
    this.time.addEvent({ delay: 500, loop: true, callback: () => this.updateStats() });
    this.updateStats();
  }

  update(): void {
    const v = this.registry.get('view') as { x: number; y: number; w: number; h: number } | undefined;
    if (!v) return;
    const { x, y, scale } = this.mini;
    this.miniView.clear().lineStyle(2, 0xffffff, 1).strokeRect(x + v.x * scale, y + v.y * scale, v.w * scale, v.h * scale);
  }

  // ---------------- Trận ----------------

  private newMatch(): void {
    const seed = (Date.now() ^ (Math.random() * 0x7fffffff)) >>> 0;
    this.match = createMatch(
      seed,
      PLAYABLE.map((p) => p.code),
      this.match?.viewer,
    );
    this.remaining = MATCH_SECONDS;
    this.registry.set('match', this.match);
    this.game.events.emit('match:changed', this.match);
    this.drawCards();
    this.drawMiniMarks();
    this.updateTimer();
  }

  private tick(): void {
    this.remaining--;
    if (this.remaining <= 0) {
      // Hết trận: chuyển sang nước khác và reset (PLAN mục 3).
      this.newMatch();
      return;
    }
    this.updateTimer();
  }

  private updateTimer(): void {
    const m = Math.floor(this.remaining / 60);
    const s = this.remaining % 60;
    this.timerText.setText(`⏱ ${m}:${s.toString().padStart(2, '0')}`);
  }

  /** Thẻ các nước trong trận; chạm vào thẻ để camera lướt tới nước đó. */
  private drawCards(): void {
    for (const c of this.cards) c.destroy();
    this.cards = [];
    const { hud } = LAYOUT;
    const n = this.match.countries.length;
    const gap = 8;
    const top = hud.y + 56;
    const h = hud.h - 56 - 10;
    const w = (hud.w - gap * (n + 1)) / n;

    this.match.countries.forEach((mc, i) => {
      const name = PLAYABLE.find((p) => p.code === mc.code)?.name ?? mc.code;
      const tint = TEAM_TINT[mc.color];
      const isViewer = this.match.viewer === mc.code;
      const card = this.add.container(gap + i * (w + gap), top);
      const bg = this.add
        .rectangle(0, 0, w, h, 0x203746)
        .setOrigin(0)
        .setStrokeStyle(isViewer ? 4 : 2, isViewer ? 0xffe066 : tint)
        .setInteractive({ useHandCursor: true })
        .on('pointerup', () => this.game.events.emit('camera:focus', mc.code));
      const stripe = this.add.rectangle(0, 0, w, 10, tint).setOrigin(0);
      const title = this.add
        .text(w / 2, 18, name, { fontFamily: FONT, fontStyle: 'bold', fontSize: name.length > 8 ? '17px' : '20px', color: '#ffffff' })
        .setOrigin(0.5, 0);
      const speed = this.add
        .text(w / 2, 48, `${mc.speed}%`, { fontFamily: FONT, fontStyle: 'bold', fontSize: '30px', color: '#f2c14e' })
        .setOrigin(0.5, 0);
      const tag = this.add
        .text(w / 2, h - 8, isViewer ? '★ Người xem' : 'AI', { fontFamily: FONT, fontSize: '16px', color: isViewer ? '#ffe066' : '#8fb1c4' })
        .setOrigin(0.5, 1);
      card.add([bg, stripe, title, speed, tag]);
      this.cards.push(card);
    });
  }

  // ---------------- Bản đồ nhỏ ----------------

  private createMinimap(): void {
    const { map: area } = LAYOUT;
    const m = this.map;
    const scale = 1.2;
    const w = Math.round(m.cols * scale);
    const h = Math.round(m.rows * scale);
    const x = area.x + area.w - w - 10;
    const y = area.y + area.h - h - 10;
    this.mini = { x, y, scale };

    if (!this.textures.exists('minimap')) {
      const tex = this.textures.createCanvas('minimap', m.cols, m.rows)!;
      const ctx = tex.getContext();
      for (let r = 0; r < m.rows; r++)
        for (let c = 0; c < m.cols; c++) {
          ctx.fillStyle = MINI_COLORS[m.terrain[r * m.cols + c]] ?? '#000';
          ctx.fillRect(c, r, 1, 1);
        }
      tex.refresh();
    }
    this.add.rectangle(x - 3, y - 3, w + 6, h + 6, 0x0b151b, 0.85).setOrigin(0).setStrokeStyle(2, 0x9fd3ea);
    this.add.image(x, y, 'minimap').setOrigin(0).setDisplaySize(w, h);
    this.miniMarks = this.add.graphics();
    this.miniView = this.add.graphics();
  }

  /** Chấm màu tại thủ đô các nước trong trận. */
  private drawMiniMarks(): void {
    const { x, y, scale } = this.mini;
    this.miniMarks.clear();
    for (const mc of this.match.countries) {
      const info = this.map.playable.find((p) => p.code === mc.code)!;
      const px = x + (info.capitalTile.col + 0.5) * scale;
      const py = y + (info.capitalTile.row + 0.5) * scale;
      this.miniMarks.fillStyle(TEAM_TINT[mc.color], 1).fillCircle(px, py, 4);
      if (mc.code === this.match.viewer) this.miniMarks.lineStyle(2, 0xffe066, 1).strokeCircle(px, py, 6);
    }
  }

  // ---------------- Nút và thông số ----------------

  private makeButton(x: number, y: number, w: number, label: string, onClick: () => void): void {
    const h = 56;
    const bg = this.add.rectangle(x, y - h / 2, w, h, 0x2f6f8f).setOrigin(0).setStrokeStyle(2, 0x9fd3ea);
    this.add.text(x + w / 2, y, label, { fontFamily: FONT, fontStyle: 'bold', fontSize: '20px', color: '#ffffff' }).setOrigin(0.5);
    bg.setInteractive({ useHandCursor: true })
      .on('pointerdown', () => bg.setFillStyle(0x245873))
      .on('pointerout', () => bg.setFillStyle(0x2f6f8f))
      .on('pointerup', () => {
        bg.setFillStyle(0x2f6f8f);
        onClick();
      });
  }

  private updateStats(): void {
    const fps = this.game.loop.actualFps.toFixed(0);
    const walkers = (this.registry.get('walkers') as number | undefined) ?? 0;
    const renderer = this.game.renderer.type === Phaser.WEBGL ? 'WebGL' : 'Canvas';
    this.statsText.setText(
      `FPS ${fps} · lính thử ${walkers} · ${renderer} · ${window.innerWidth}x${window.innerHeight}@${window.devicePixelRatio}x`,
    );
  }
}
