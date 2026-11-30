import Phaser from 'phaser';
import { createAnimations, preloadAll } from '../assets';
import { LAYOUT } from '../layout';

export class BootScene extends Phaser.Scene {
  constructor() {
    super('boot');
  }

  preload(): void {
    const { width, height } = LAYOUT;
    const barW = width * 0.6;
    const x = (width - barW) / 2;
    const y = height / 2;
    const bg = this.add.rectangle(x, y, barW, 24, 0x1d3a4a).setOrigin(0, 0.5);
    const bar = this.add.rectangle(x, y, 1, 24, 0xf2c14e).setOrigin(0, 0.5);
    const label = this.add
      .text(width / 2, y - 40, 'Đang nạp asset…', { fontFamily: 'sans-serif', fontSize: '28px', color: '#ffffff' })
      .setOrigin(0.5);
    this.load.on('progress', (v: number) => bar.setSize(Math.max(1, barW * v), 24));
    this.load.on('loaderror', (file: Phaser.Loader.File) => {
      label.setText(`Lỗi nạp: ${file.key}\nChạy "npm run assets" rồi thử lại.`).setColor('#ff8080');
      console.error('[boot] loaderror', file.key, file.src);
    });
    this.load.once('complete', () => {
      bg.destroy();
      bar.destroy();
    });
    preloadAll(this.load);
  }

  create(): void {
    createAnimations(this);
    this.scene.start('map');
    this.scene.launch('ui');
  }
}
