import Phaser from 'phaser';
import { TEAM_TINT } from '../game/config';
import type { FlowEvent, MatchFlow } from '../game/flow';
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
  private cards: Phaser.GameObjects.Container[] = [];
  private cardInfo = new Map<string, { strength: Phaser.GameObjects.Text; tag: Phaser.GameObjects.Text; shade: Phaser.GameObjects.Rectangle }>();
  private statusText!: Phaser.GameObjects.Text;
  private banner!: Phaser.GameObjects.Container;
  private bannerText!: Phaser.GameObjects.Text;
  private fastLabel!: Phaser.GameObjects.Text;
  private nextMatchAt = -1;
  private flashes: Phaser.GameObjects.Text[] = [];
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

    const fastStart = Number(new URLSearchParams(location.search).get('fast') ?? 1) || 1;
    this.registry.set('fast', fastStart);
    const labels: Array<[string, () => void]> = [
      ['Ván mới', () => this.newMatch()],
      ['Toàn cảnh', () => this.game.events.emit('camera:overview')],
      ['Tua x1', () => this.toggleFast()],
      ['+100 lính', () => this.game.events.emit('stress:add', 100)],
      ['Xóa lính', () => this.game.events.emit('stress:clear')],
    ];
    const gap = 10;
    const btnW = (footer.w - gap * (labels.length + 1)) / labels.length;
    labels.forEach(([text, fn], i) => {
      const t = this.makeButton(gap + i * (btnW + gap), footer.y + footer.h - 44, btnW, text, fn);
      if (text.startsWith('Tua')) this.fastLabel = t;
    });
    this.updateFastLabel();

    this.createMinimap();
    this.createBanners();
    this.game.events.on('flow:event', this.onFlowEvent, this);
    this.events.once(Phaser.Scenes.Events.SHUTDOWN, () => this.game.events.off('flow:event', this.onFlowEvent, this));
    this.newMatch();
    this.time.addEvent({ delay: 250, loop: true, callback: () => this.refreshMatchInfo() });
    this.time.addEvent({ delay: 500, loop: true, callback: () => this.updateStats() });
    this.updateStats();
  }

  update(time: number): void {
    if (this.nextMatchAt > 0 && time >= this.nextMatchAt) {
      this.nextMatchAt = -1;
      this.newMatch();
    }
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
    this.nextMatchAt = -1;
    this.banner.setVisible(false);
    this.registry.set('match', this.match);
    this.game.events.emit('match:changed', this.match);
    this.drawCards();
    this.drawMiniMarks();
    this.refreshMatchInfo();
  }

  private get flow(): MatchFlow | undefined {
    return this.registry.get('flow') as MatchFlow | undefined;
  }

  private name(code: string): string {
    return PLAYABLE.find((p) => p.code === code)?.name ?? code;
  }

  /** Đồng hồ theo giai đoạn, dòng trạng thái trận đánh, sức mạnh trên thẻ. */
  private refreshMatchInfo(): void {
    const flow = this.flow;
    if (!flow || flow.setup !== this.match) return;
    const clock = (sec: number) => `${Math.floor(sec / 60)}:${Math.floor(sec % 60).toString().padStart(2, '0')}`;
    const boost = flow.timeScale > 1 ? `  ⏩x${flow.timeScale}` : '';
    if (flow.phase === 'prep') this.timerText.setText(`Chuẩn bị ${clock(flow.prepRemaining)}${boost}`);
    else if (flow.phase === 'war') this.timerText.setText(flow.remaining > 0 ? `⚔ ${clock(flow.remaining)}${boost}` : `Hết giờ${boost}`);
    else this.timerText.setText('Hết trận');

    let status = '';
    const b = flow.battle;
    if (flow.phase === 'prep') status = 'Các nước đang gom tài nguyên, xây dựng';
    else if (b) {
      const step = b.elapsed < b.marchSeconds ? 'hành quân' : 'giao chiến';
      status = `${this.name(b.attacker)} ⚔ ${this.name(b.defender)} · ${step}`;
    } else if (flow.phase === 'war') status = `Còn ${flow.alive.length} nước · chọn lượt đánh tiếp`;
    this.statusText.setText(status || ' ').setVisible(status !== '');
    this.statusText.getData('bg')?.setVisible(status !== '').setSize(this.statusText.width + 28, this.statusText.height + 12);

    for (const [code, ui] of this.cardInfo) {
      const alive = flow.alive.includes(code);
      ui.strength.setText(alive ? `💪 ${Math.round(flow.strength[code])}` : ' ');
      ui.shade.setVisible(!alive);
      if (!alive) ui.tag.setText('Bị loại').setColor('#ff8a80');
    }
  }

  private onFlowEvent(e: FlowEvent): void {
    if (e.type === 'war') this.flash('Hết giờ chuẩn bị · Chiến tranh bắt đầu!');
    else if (e.type === 'battle-end') this.flash(`${this.name(e.winner)} thắng · ${this.name(e.loser)} bị loại`);
    else if (e.type === 'speedup')
      this.flash(e.reason === 'overtime' ? `Hết giờ · tua nhanh x${e.factor} tới khi còn 1 nước` : `Nước người xem đã thua · tua nhanh x${e.factor}`);
    else if (e.type === 'over') {
      const text = e.viewerWon
        ? `🏆 NGƯỜI XEM THẮNG!\n${this.name(e.winner)} là nước cuối cùng`
        : `${this.name(e.winner)} thắng trận\nNgười xem thua`;
      this.bannerText.setText(text).setColor(e.viewerWon ? '#ffe066' : '#ffffff');
      this.banner.setVisible(true);
      this.nextMatchAt = this.time.now + 8000;
    }
    this.refreshMatchInfo();
  }

  /** Thông báo ngắn giữa màn hình bản đồ. */
  private flash(text: string): void {
    const { map: area } = LAYOUT;
    this.flashes = this.flashes.filter((f) => f.active);
    const t = this.add
      .text(area.x + area.w / 2, area.y + area.h * 0.3 + this.flashes.length * 64, text, {
        fontFamily: FONT,
        fontStyle: 'bold',
        fontSize: '28px',
        color: '#ffffff',
        align: 'center',
        backgroundColor: '#14232ee0',
        padding: { x: 18, y: 10 },
        wordWrap: { width: area.w - 60 },
      })
      .setOrigin(0.5)
      .setDepth(10);
    this.flashes.push(t);
    this.tweens.add({ targets: t, alpha: 0, y: t.y - 40, delay: 2600, duration: 600, onComplete: () => t.destroy() });
  }

  private createBanners(): void {
    const { map: area } = LAYOUT;
    const bg = this.add.rectangle(area.x + area.w / 2, area.y + 14, 10, 10, 0x14232e, 0.85).setOrigin(0.5, 0);
    this.statusText = this.add
      .text(area.x + area.w / 2, area.y + 20, ' ', { fontFamily: FONT, fontStyle: 'bold', fontSize: '22px', color: '#ffffff' })
      .setOrigin(0.5, 0)
      .setData('bg', bg);

    const w = area.w - 80;
    const panel = this.add.rectangle(0, 0, w, 220, 0x14232e, 0.94).setStrokeStyle(4, 0xffe066);
    this.bannerText = this.add
      .text(0, 0, ' ', { fontFamily: FONT, fontStyle: 'bold', fontSize: '34px', color: '#ffe066', align: 'center', wordWrap: { width: w - 40 } })
      .setOrigin(0.5);
    const hint = this.add.text(0, 85, 'Ván mới sau vài giây…', { fontFamily: FONT, fontSize: '18px', color: '#9fd3ea' }).setOrigin(0.5);
    this.banner = this.add.container(area.x + area.w / 2, area.y + area.h / 2, [panel, this.bannerText, hint]).setDepth(20).setVisible(false);
  }

  private toggleFast(): void {
    const steps = [1, 10, 30];
    const cur = (this.registry.get('fast') as number) ?? 1;
    this.registry.set('fast', steps[(steps.indexOf(cur) + 1) % steps.length]);
    this.updateFastLabel();
  }

  private updateFastLabel(): void {
    this.fastLabel?.setText(`Tua x${this.registry.get('fast') ?? 1}`);
  }

  /** Thẻ các nước trong trận; chạm vào thẻ để camera lướt tới nước đó. */
  private drawCards(): void {
    for (const c of this.cards) c.destroy();
    this.cards = [];
    this.cardInfo.clear();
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
        .text(w / 2, 42, `${mc.speed}%`, { fontFamily: FONT, fontStyle: 'bold', fontSize: '26px', color: '#f2c14e' })
        .setOrigin(0.5, 0);
      const strength = this.add.text(w / 2, 74, ' ', { fontFamily: FONT, fontSize: '17px', color: '#cfe3ef' }).setOrigin(0.5, 0);
      const tag = this.add
        .text(w / 2, h - 8, isViewer ? '★ Người xem' : 'AI', { fontFamily: FONT, fontSize: '16px', color: isViewer ? '#ffe066' : '#8fb1c4' })
        .setOrigin(0.5, 1);
      const shade = this.add.rectangle(0, 0, w, h, 0x000000, 0.55).setOrigin(0).setVisible(false);
      card.add([bg, stripe, title, speed, strength, shade, tag]);
      this.cardInfo.set(mc.code, { strength, tag, shade });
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

  private makeButton(x: number, y: number, w: number, label: string, onClick: () => void): Phaser.GameObjects.Text {
    const h = 56;
    const bg = this.add.rectangle(x, y - h / 2, w, h, 0x2f6f8f).setOrigin(0).setStrokeStyle(2, 0x9fd3ea);
    const text = this.add.text(x + w / 2, y, label, { fontFamily: FONT, fontStyle: 'bold', fontSize: '19px', color: '#ffffff' }).setOrigin(0.5);
    bg.setInteractive({ useHandCursor: true })
      .on('pointerdown', () => bg.setFillStyle(0x245873))
      .on('pointerout', () => bg.setFillStyle(0x2f6f8f))
      .on('pointerup', () => {
        bg.setFillStyle(0x2f6f8f);
        onClick();
      });
    return text;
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
