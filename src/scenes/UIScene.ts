import Phaser from 'phaser';
import { TEAM_TINT } from '../game/config';
import type { FlowEvent, MatchFlow } from '../game/flow';
import { createMatch, type MatchGeo, type MatchSetup } from '../game/match';
import { LAYOUT } from '../layout';
import { PLAYABLE, Terrain, buildEuropeMap, playableNeighbors, type GameMap } from '../map/europe';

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
  private geo!: MatchGeo;
  /** Hàng thẻ 5 nước trên cùng. */
  private rows: Phaser.GameObjects.Container[] = [];
  private rowInfo = new Map<string, { name: Phaser.GameObjects.Text; power: Phaser.GameObjects.Text; bg: Phaser.GameObjects.Rectangle }>();
  /** Hàng thông số của nước đang xem: tài nguyên, dân, nhà, lính. */
  private panel!: {
    flag: Phaser.GameObjects.Rectangle;
    res: Phaser.GameObjects.Text[];
    bar: Phaser.GameObjects.Rectangle;
    barText: Phaser.GameObjects.Text;
  };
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
    // Bản đồ phủ toàn màn hình; chỉ một dải mỏng trong mờ phía trên, phần còn lại để xem game.
    this.add.rectangle(hud.x, hud.y, hud.w, hud.h, 0x0b151b, 0.5).setOrigin(0);

    const nb = playableNeighbors(this.map);
    const cap = new Map(this.map.playable.map((p) => [p.code, p.capitalTile]));
    this.geo = {
      adjacent: (a, b) => nb.get(a)?.has(b) ?? false,
      distance: (a, b) => Math.hypot(cap.get(a)!.col - cap.get(b)!.col, cap.get(a)!.row - cap.get(b)!.row),
    };
    this.createPanel();
    this.timerText = this.add
      .text(hud.x + hud.w - 12, hud.y + 74, '', { fontFamily: FONT, fontStyle: 'bold', fontSize: '21px', color: '#ffffff' })
      .setOrigin(1, 0.5);

    this.statsText = this.add
      .text(footer.x + 10, footer.y - 2, '', { fontFamily: 'monospace', fontSize: '12px', color: '#cfe3ef' })
      .setOrigin(0, 1)
      .setAlpha(0.7);

    const fastStart = Number(new URLSearchParams(location.search).get('fast') ?? 1) || 1;
    this.registry.set('fast', fastStart);
    const labels: Array<[string, () => void]> = [
      ['Ván mới', () => this.newMatch()],
      ['Toàn cảnh', () => this.game.events.emit('camera:overview')],
      ['Tua x1', () => this.toggleFast()],
      ['+100 lính', () => this.game.events.emit('stress:add', 100)],
    ];
    const gap = 8;
    const btnW = (footer.w - gap * (labels.length + 1)) / labels.length;
    labels.forEach(([text, fn], i) => {
      const t = this.makeButton(footer.x + gap + i * (btnW + gap), footer.y + footer.h / 2, btnW, text, fn);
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
      this.geo,
    );
    this.nextMatchAt = -1;
    this.banner.setVisible(false);
    this.registry.set('match', this.match);
    this.game.events.emit('match:changed', this.match);
    this.drawCards();
    this.drawMiniMarks();
    this.refreshMatchInfo();
  }

  // ---------------- Bảng nước đang xem ----------------

  /** Hàng 2 (thông số nước đang xem) và hàng 3 (thanh tiến độ trận). Hàng 1 là thẻ các nước. */
  private createPanel(): void {
    const { hud } = LAYOUT;
    const x = hud.x + 10;
    const iy = hud.y + 74;
    const flag = this.add.rectangle(x, iy, 8, 30, 0xffffff).setOrigin(0, 0.5);
    const res: Phaser.GameObjects.Text[] = [];
    const icons: Array<string | null> = ['icon-wood', 'icon-meat', 'icon-gold', null, null, null];
    const emoji = ['', '', '', '👷', '🏠', '⚔️'];
    // Chừa chỗ bên phải cho đồng hồ.
    const step = (hud.w - 20 - 150) / icons.length;
    icons.forEach((icon, i) => {
      const ix = x + 14 + i * step;
      // Ảnh vàng có nhiều khoảng trống quanh viền nên phóng to hơn.
      if (icon) this.add.image(ix + 14, iy, icon).setDisplaySize(icon === 'icon-gold' ? 110 : 32, icon === 'icon-gold' ? 110 : 32);
      else this.add.text(ix + 14, iy, emoji[i], { fontFamily: FONT, fontSize: '22px' }).setOrigin(0.5);
      res.push(this.add.text(ix + 32, iy, '0', { fontFamily: FONT, fontStyle: 'bold', fontSize: '20px', color: '#ffffff' }).setOrigin(0, 0.5));
    });
    const barY = hud.y + 96;
    this.add.rectangle(x, barY, hud.w - 20, 20, 0x0b151b, 0.8).setOrigin(0);
    const bar = this.add.rectangle(x, barY, 10, 20, 0x4fc3f7, 0.85).setOrigin(0);
    const barText = this.add.text(x + 8, barY + 10, ' ', { fontFamily: FONT, fontStyle: 'bold', fontSize: '14px', color: '#ffffff' }).setOrigin(0, 0.5);
    this.panel = { flag, res, bar, barText };
  }

  /** Nước HUD đang hiện: nước camera đang xem, không thì nước của người xem. */
  private get focusCode(): string {
    const f = this.registry.get('focus') as string | null | undefined;
    return f && this.match.countries.some((c) => c.code === f) ? f : this.match.viewer;
  }

  private refreshPanel(flow: MatchFlow): void {
    const code = this.focusCode;
    const mc = this.match.countries.find((c) => c.code === code)!;
    const e = flow.economy[code];
    const alive = flow.alive.includes(code);
    this.panel.flag.setFillStyle(TEAM_TINT[mc.color]).setAlpha(alive ? 1 : 0.4);
    const vals = [e.wood, e.meat, e.gold, e.workers, e.houses, e.soldiers];
    vals.forEach((v, i) => this.panel.res[i].setText(String(Math.floor(v))));
    // Thanh tiến độ trận: chuẩn bị, rồi chiến tranh.
    const { hud } = LAYOUT;
    const full = hud.w - 20;
    let frac: number;
    let label: string;
    if (flow.phase === 'prep') {
      frac = 1 - flow.prepRemaining / 300;
      label = 'CHUẨN BỊ: gom tài nguyên, xây dựng';
    } else if (flow.phase === 'war') {
      frac = 1 - flow.remaining / 600;
      label = `CHIẾN TRANH · còn ${flow.alive.length} nước`;
    } else {
      frac = 1;
      label = 'HẾT TRẬN';
    }
    this.panel.bar.setSize(Math.max(4, full * Math.min(1, frac)), 20).setFillStyle(flow.phase === 'prep' ? 0x4fc3f7 : 0xe2504c);
    this.panel.barText.setText(label);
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
    if (b) {
      const step = b.elapsed < b.marchSeconds ? 'hành quân' : 'giao chiến';
      status = `${this.name(b.attacker)} ⚔ ${this.name(b.defender)} · ${step}`;
    } else if (flow.phase === 'war') status = `Còn ${flow.alive.length} nước · chọn lượt đánh tiếp`;
    this.statusText.setText(status || ' ').setVisible(status !== '');
    this.statusText.getData('bg')?.setVisible(status !== '').setSize(this.statusText.width + 28, this.statusText.height + 12);

    const focus = this.focusCode;
    for (const [code, ui] of this.rowInfo) {
      const alive = flow.alive.includes(code);
      const star = code === this.match.viewer ? '★' : '';
      // Tốc độ là chỉ số ẩn, không hiện ra màn hình.
      ui.name.setText(`${star}${this.name(code)}`).setColor(star ? '#ffe066' : '#ffffff');
      ui.power.setText(alive ? `💪 ${Math.round(flow.strength[code])}` : 'Bị loại').setColor(alive ? '#d8ecf5' : '#ff8a80');
      ui.name.parentContainer?.setAlpha(alive ? 1 : 0.55);
      ui.bg.setStrokeStyle(code === focus ? 3 : 1, code === focus ? 0xffe066 : 0x2f6f8f).setFillStyle(code === focus ? 0x24425a : 0x14232e, 0.85);
    }
    this.refreshPanel(flow);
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
    const { play: area } = LAYOUT;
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
    const { play: area } = LAYOUT;
    const bg = this.add.rectangle(area.x + 8, area.y + 6, 10, 10, 0x14232e, 0.8).setOrigin(0);
    this.statusText = this.add
      .text(area.x + 22, area.y + 12, ' ', { fontFamily: FONT, fontStyle: 'bold', fontSize: '17px', color: '#ffffff', wordWrap: { width: area.w - 40 } })
      .setOrigin(0)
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

  /** Năm nước trong trận xếp thành một hàng trên cùng; chạm để camera lướt tới nước đó. */
  private drawCards(): void {
    for (const c of this.rows) c.destroy();
    this.rows = [];
    this.rowInfo.clear();
    const { hud } = LAYOUT;
    const n = this.match.countries.length;
    const gap = 5;
    const w = (hud.w - gap * (n + 1)) / n;
    const h = 50;
    this.match.countries.forEach((mc, i) => {
      const bg = this.add
        .rectangle(0, 0, w, h, 0x14232e, 0.85)
        .setOrigin(0)
        .setInteractive({ useHandCursor: true })
        .on('pointerup', () => this.game.events.emit('camera:focus', mc.code));
      const dot = this.add.rectangle(0, 0, 7, h, TEAM_TINT[mc.color]).setOrigin(0);
      const name = this.add
        .text(14, 14, ' ', { fontFamily: FONT, fontStyle: 'bold', fontSize: '16px', color: '#ffffff', fixedWidth: w - 18 })
        .setOrigin(0, 0.5);
      const power = this.add.text(14, 36, ' ', { fontFamily: FONT, fontSize: '14px', color: '#d8ecf5' }).setOrigin(0, 0.5);
      this.rows.push(this.add.container(hud.x + gap + i * (w + gap), hud.y + 5, [bg, dot, name, power]).setDepth(5));
      this.rowInfo.set(mc.code, { name, power, bg });
    });
  }

  // ---------------- Bản đồ nhỏ ----------------

  private createMinimap(): void {
    const { mini: box } = LAYOUT;
    const m = this.map;
    const scale = Math.min(box.w / m.cols, box.h / m.rows);
    const w = Math.round(m.cols * scale);
    const h = Math.round(m.rows * scale);
    const x = box.x + box.w - w;
    const y = box.y + box.h - h;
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
    // Chạm bản đồ nhỏ để xem toàn cảnh châu Âu.
    this.add
      .image(x, y, 'minimap')
      .setOrigin(0)
      .setDisplaySize(w, h)
      .setAlpha(0.92)
      .setInteractive({ useHandCursor: true })
      .on('pointerup', () => this.game.events.emit('camera:overview'));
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
    const h = 40;
    const bg = this.add.rectangle(x, y - h / 2, w, h, 0x2f6f8f, 0.8).setOrigin(0).setStrokeStyle(1, 0x9fd3ea);
    const text = this.add.text(x + w / 2, y, label, { fontFamily: FONT, fontStyle: 'bold', fontSize: '16px', color: '#ffffff' }).setOrigin(0.5);
    bg.setInteractive({ useHandCursor: true })
      .on('pointerdown', () => bg.setFillStyle(0x245873, 0.9))
      .on('pointerout', () => bg.setFillStyle(0x2f6f8f, 0.8))
      .on('pointerup', () => {
        bg.setFillStyle(0x2f6f8f, 0.8);
        onClick();
      });
    return text;
  }

  private updateStats(): void {
    const fps = this.game.loop.actualFps.toFixed(0);
    const walkers = (this.registry.get('walkers') as number | undefined) ?? 0;
    const renderer = this.game.renderer.type === Phaser.WEBGL ? 'WebGL' : 'Canvas';
    this.statsText.setText(
      `FPS ${fps} · thử ${walkers} · ${renderer} · ${window.innerWidth}x${window.innerHeight}@${window.devicePixelRatio}x`,
    );
  }
}
