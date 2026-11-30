import Phaser from 'phaser';
import { LAYOUT } from './layout';
import { BootScene } from './scenes/BootScene';
import { MapScene } from './scenes/MapScene';
import { UIScene } from './scenes/UIScene';

const game = new Phaser.Game({
  type: Phaser.AUTO,
  parent: 'game',
  backgroundColor: '#0f1c24',
  width: LAYOUT.width,
  height: LAYOUT.height,
  scale: {
    mode: Phaser.Scale.FIT,
    autoCenter: Phaser.Scale.CENTER_BOTH,
  },
  render: { antialias: true, powerPreference: 'high-performance' },
  scene: [BootScene, MapScene, UIScene],
});

// Để thử nhanh trong console trình duyệt.
(window as unknown as { game: Phaser.Game }).game = game;
