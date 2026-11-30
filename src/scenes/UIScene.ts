import Phaser from 'phaser';
import { MATCH_SECONDS, TEAM_COLORS, TEAM_TINT } from '../game/config';
import { createMatch, type MatchSetup } from '../game/match';
import { LAYOUT } from '../layout';
import { COUNTRY_DEFS } from '../map/europe';

const FONT = 'sans-serif';

export class UIScene extends Phaser.Scene {
  private match!: MatchSetup;
  private remaining = MATCH_SECONDS;
  private cards: Phaser.GameObjects.Container[] = [];
  private timerText!: Phaser.GameObjects.Text;
  private statsText!: Phaser.GameObjects.Text;

  constructor() {
    super('ui');
  }

  create(): void {
    const { hud, footer } = LAYOUT;
    this.add.rectangle(hud.x, hud.y, hud.w, hud.h, 0x14232e, 0.92).setOrigin(0);
    this.add.rectangle(footer.x, footer.y, footer.w, footer.h, 0x14232e, 0.92).setOrigin(0);

    this.add.text(hud.x + 16, hud.y + 12, 'TINY SWORDS AOE', {
      fontFamily: FONT,
      fontStyle: 'bold',
      fontSize: '26px',
      color: '#f2c14e',
    });
    this.timerText = this.add
      .text(hud.x + hud.w - 16, hud.y + 12, '', { fontFamily: FONT, fontStyle: 'bold', fontSize: '26px', color: '#ffffff' })
      .setOrigin(1, 0);

    this.statsText = this.add.text(footer.x + 16, footer.y + 12, '', {
      fontFamily: 'monospace',
      fontSize: '20px',
      color: '#cfe3ef',
      lineSpacing: 4,
    });

    const btnY = footer.y + footer.h - 40;
    const btnW = (footer.w - 16 * 4) / 3;
    this.makeButton(16, btnY, btnW, 'Ván mới', () => this.newMatch());
    this.makeButton(16 * 2 + btnW, btnY, btnW, '+100 lính', () => this.game.events.emit('stress:add', 100));
    this.makeButton(16 * 3 + btnW * 2, btnY, btnW, 'Xóa lính', () => this.game.events.emit('stress:clear'));

    this.newMatch();
    this.time.addEvent({ delay: 1000, loop: true, callback: () => this.tick() });
    this.time.addEvent({ delay: 500, loop: true, callback: () => this.updateStats() });
    this.updateStats();
  }

  private newMatch(): void {
    const seed = (Date.now() ^ (Math.random() * 0x7fffffff)) >>> 0;
    this.match = createMatch(seed, this.match?.viewerCountry);
    this.remaining = MATCH_SECONDS;
    this.registry.set('match', this.match);
    this.game.events.emit('match:changed', this.match);
    this.drawCards();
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

  private drawCards(): void {
    for (const c of this.cards) c.destroy();
    this.cards = [];
    const { hud } = LAYOUT;
    const gap = 8;
    const top = hud.y + 56;
    const h = hud.h - 56 - 10;
    const w = (hud.w - gap * 6) / 5;

    COUNTRY_DEFS.forEach((def, i) => {
      const color = TEAM_COLORS[def.id];
      const tint = TEAM_TINT[color];
      const isViewer = this.match.viewerCountry === def.id;
      const x = gap + i * (w + gap);
      const card = this.add.container(x, top);
      const bg = this.add.rectangle(0, 0, w, h, 0x203746).setOrigin(0).setStrokeStyle(isViewer ? 4 : 2, isViewer ? 0xffe066 : tint);
      const stripe = this.add.rectangle(0, 0, w, 10, tint).setOrigin(0);
      const name = this.add
        .text(w / 2, 18, def.name, { fontFamily: FONT, fontStyle: 'bold', fontSize: '20px', color: '#ffffff' })
        .setOrigin(0.5, 0);
      const speed = this.add
        .text(w / 2, 48, `${this.match.speeds[def.id]}%`, { fontFamily: FONT, fontStyle: 'bold', fontSize: '30px', color: '#f2c14e' })
        .setOrigin(0.5, 0);
      const tag = this.add
        .text(w / 2, h - 8, isViewer ? '★ Người xem' : 'AI', {
          fontFamily: FONT,
          fontSize: '16px',
          color: isViewer ? '#ffe066' : '#8fb1c4',
        })
        .setOrigin(0.5, 1);
      card.add([bg, stripe, name, speed, tag]);
      this.cards.push(card);
    });
  }

  private makeButton(x: number, y: number, w: number, label: string, onClick: () => void): void {
    const h = 56;
    const bg = this.add.rectangle(x, y - h / 2, w, h, 0x2f6f8f).setOrigin(0).setStrokeStyle(2, 0x9fd3ea);
    this.add.text(x + w / 2, y, label, { fontFamily: FONT, fontStyle: 'bold', fontSize: '22px', color: '#ffffff' }).setOrigin(0.5);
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
    const dpr = window.devicePixelRatio;
    this.statsText.setText(
      `FPS ${fps}  ·  lính thử ${walkers}  ·  ${renderer}  ·  ${window.innerWidth}x${window.innerHeight}@${dpr}x`,
    );
  }
}
