import Phaser from 'phaser';
import { TEAM_COLORS, type TeamColor } from './game/config';

// Đường dẫn asset sau khi chạy scripts/extract-assets.mjs (public/assets/...).
const FREE = 'assets/free';

/** Giống safeName trong scripts/extract-assets.mjs: tên file không có khoảng trắng, ngoặc. */
const safe = (p: string) =>
  p
    .split('/')
    .map((s) => s.replace(/[()]/g, '').trim().replace(/\s+/g, '_'))
    .join('/');
const url = (p: string) => `${import.meta.env.BASE_URL}${safe(p)}`;

export const TILE = 64;

/** Các loại lính có sprite sheet hàng ngang, cùng kích thước khung. */
export const UNIT_SHEETS = {
  Pawn: { dir: 'Pawn', idle: 'Pawn_Idle', run: 'Pawn_Run', frame: 192 },
  Warrior: { dir: 'Warrior', idle: 'Warrior_Idle', run: 'Warrior_Run', frame: 192 },
  Archer: { dir: 'Archer', idle: 'Archer_Idle', run: 'Archer_Run', frame: 192 },
  Lancer: { dir: 'Lancer', idle: 'Lancer_Idle', run: 'Lancer_Run', frame: 320 },
  Monk: { dir: 'Monk', idle: 'Idle', run: 'Run', frame: 192 },
} as const;
export type UnitType = keyof typeof UNIT_SHEETS;

export const unitKey = (color: TeamColor, unit: UnitType, anim: 'idle' | 'run') =>
  `${color}-${unit}-${anim}`;
export const castleKey = (color: TeamColor) => `${color}-Castle`;
/** Động tác đánh của lính chiến (Warrior chém, Archer bắn, Lancer đâm). */
export const ATTACK_SHEETS = {
  Warrior: { file: 'Warrior/Warrior_Attack1', frame: 192 },
  Archer: { file: 'Archer/Archer_Shoot', frame: 192 },
  Lancer: { file: 'Lancer/Lancer_Right_Attack', frame: 320 },
} as const;
export type FighterType = keyof typeof ATTACK_SHEETS;
export const attackKey = (color: TeamColor, unit: FighterType) => `${color}-${unit}-attack`;
export const houseKey = (color: TeamColor, n: 1 | 2 | 3) => `${color}-House${n}`;
export const BUILDINGS = ['Barracks', 'Archery', 'Tower', 'Monastery'] as const;
export type BuildingType = (typeof BUILDINGS)[number];
export const buildingKey = (color: TeamColor, b: BuildingType) => `${color}-${b}`;

export function preloadAll(load: Phaser.Loader.LoaderPlugin): void {
  // Địa hình
  for (let i = 1; i <= 5; i++) load.image(`land${i}`, url(`${FREE}/Terrain/Tileset/Tilemap_color${i}.png`));
  load.image('water', url(`${FREE}/Terrain/Tileset/Water Background color.png`));
  load.spritesheet('foam', url(`${FREE}/Terrain/Tileset/Water Foam.png`), {
    frameWidth: 192,
    frameHeight: 192,
  });

  // 2,5D: bóng đổ dưới cao nguyên, bậc thang (Tilemap_Elevation của Update 010, hàng 7).
  load.image('shadow', url(`${FREE}/Terrain/Tileset/Shadow.png`));
  load.spritesheet('elev', url('assets/update010/Terrain/Ground/Tilemap_Elevation.png'), {
    frameWidth: TILE,
    frameHeight: TILE,
  });

  load.spritesheet('bridge', url('assets/update010/Terrain/Bridge/Bridge_All.png'), {
    frameWidth: TILE,
    frameHeight: TILE,
  });

  // Trang trí và tài nguyên
  for (let i = 1; i <= 4; i++) {
    load.spritesheet(`tree${i}`, url(`${FREE}/Terrain/Resources/Wood/Trees/Tree${i}.png`), {
      frameWidth: 192,
      frameHeight: i <= 2 ? 256 : 192,
    });
    load.image(`rock${i}`, url(`${FREE}/Terrain/Decorations/Rocks/Rock${i}.png`));
    load.image(`bush${i}`, url(`${FREE}/Terrain/Decorations/Bushes/Bushe${i}.png`));
  }
  for (let i = 1; i <= 6; i++)
    load.image(`gold${i}`, url(`${FREE}/Terrain/Resources/Gold/Gold Stones/Gold Stone ${i}.png`));
  load.spritesheet('sheep', url(`${FREE}/Terrain/Resources/Meat/Sheep/Sheep_Idle.png`), {
    frameWidth: 128,
    frameHeight: 128,
  });
  load.spritesheet('sheep-move', url(`${FREE}/Terrain/Resources/Meat/Sheep/Sheep_Move.png`), {
    frameWidth: 128,
    frameHeight: 128,
  });
  // Quái: goblin cầm đuốc (7 cột x 5 hàng: đứng, chạy, đánh phải, đánh xuống, đánh lên) và trại của nó.
  load.spritesheet('goblin', url('assets/update010/Factions/Goblins/Troops/Torch/Red/Torch_Red.png'), {
    frameWidth: 192,
    frameHeight: 192,
  });
  load.image('goblin-house', url('assets/update010/Factions/Goblins/Buildings/Wood_House/Goblin_House.png'));
  for (let i = 1; i <= 8; i++)
    load.image(`cloud${i}`, url(`${FREE}/Terrain/Decorations/Clouds/Clouds_0${i}.png`));

  // Biểu tượng tài nguyên cho HUD
  load.image('icon-gold', url(`${FREE}/Terrain/Resources/Gold/Gold Resource/Gold_Resource.png`));
  load.image('icon-wood', url(`${FREE}/Terrain/Resources/Wood/Wood Resource/Wood Resource.png`));
  load.image('icon-meat', url(`${FREE}/Terrain/Resources/Meat/Meat Resource/Meat Resource.png`));

  // Công trình và lính theo màu
  for (const color of TEAM_COLORS) {
    const b = `${FREE}/Buildings/${color} Buildings`;
    load.image(castleKey(color), url(`${b}/Castle.png`));
    for (const n of [1, 2, 3] as const) load.image(houseKey(color, n), url(`${b}/House${n}.png`));
    for (const k of BUILDINGS) load.image(buildingKey(color, k), url(`${b}/${k}.png`));
    for (const [unit, s] of Object.entries(UNIT_SHEETS) as [UnitType, (typeof UNIT_SHEETS)[UnitType]][]) {
      const u = `${FREE}/Units/${color} Units/${s.dir}`;
      const fc = { frameWidth: s.frame, frameHeight: s.frame };
      load.spritesheet(unitKey(color, unit, 'idle'), url(`${u}/${s.idle}.png`), fc);
      load.spritesheet(unitKey(color, unit, 'run'), url(`${u}/${s.run}.png`), fc);
    }
    for (const [unit, s] of Object.entries(ATTACK_SHEETS) as [FighterType, (typeof ATTACK_SHEETS)[FighterType]][])
      load.spritesheet(attackKey(color, unit), url(`${FREE}/Units/${color} Units/${s.file}.png`), { frameWidth: s.frame, frameHeight: s.frame });
  }
}

/** Tạo animation sau khi nạp xong. */
export function createAnimations(scene: Phaser.Scene): void {
  const a = scene.anims;
  a.create({ key: 'foam', frames: a.generateFrameNumbers('foam'), frameRate: 10, repeat: -1 });
  a.create({ key: 'sheep', frames: a.generateFrameNumbers('sheep'), frameRate: 8, repeat: -1 });
  a.create({ key: 'sheep-move', frames: a.generateFrameNumbers('sheep-move'), frameRate: 8, repeat: -1 });
  a.create({ key: 'goblin-idle', frames: a.generateFrameNumbers('goblin', { start: 0, end: 6 }), frameRate: 8, repeat: -1 });
  a.create({ key: 'goblin-run', frames: a.generateFrameNumbers('goblin', { start: 7, end: 12 }), frameRate: 10, repeat: -1 });
  a.create({ key: 'goblin-attack', frames: a.generateFrameNumbers('goblin', { start: 14, end: 19 }), frameRate: 12, repeat: -1 });
  for (let i = 1; i <= 4; i++)
    a.create({ key: `tree${i}`, frames: a.generateFrameNumbers(`tree${i}`), frameRate: 8, repeat: -1 });
  for (const color of TEAM_COLORS) {
    for (const unit of Object.keys(UNIT_SHEETS) as UnitType[]) {
      for (const anim of ['idle', 'run'] as const) {
        const key = unitKey(color, unit, anim);
        a.create({ key, frames: a.generateFrameNumbers(key), frameRate: anim === 'run' ? 12 : 8, repeat: -1 });
      }
    }
    for (const unit of Object.keys(ATTACK_SHEETS) as FighterType[]) {
      const key = attackKey(color, unit);
      a.create({ key, frames: a.generateFrameNumbers(key), frameRate: 10, repeat: -1 });
    }
  }
}
