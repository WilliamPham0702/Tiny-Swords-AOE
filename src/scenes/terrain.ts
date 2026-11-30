// Vẽ mặt đất theo lưới ô (dùng chung cho bản đồ toàn cảnh và bản đồ riêng từng nước).

import Phaser from 'phaser';
import { TILE } from '../assets';
import { Terrain, cliffTileIndex, landTileIndex, type Bridge, type TerrainId } from '../map/europe';
import { mulberry32 } from '../game/rng';

/** Bảng màu tileset cho từng loại địa hình. */
export const LAND = { plain: 'land1', forest: 'land3', mountain: 'land2', dry: 'land4', foreign: 'land5' } as const;

export interface GridView {
  cols: number;
  rows: number;
  terrainAt(c: number, r: number): TerrainId;
  /** Ô có mặt đất (không phải biển, hồ, sông). */
  ground(c: number, r: number): boolean;
  bridges: Bridge[];
  /** Tầng 2,5D (0 thấp, 1 cao nguyên, 2 vách đá, 3 bậc thang). Không có thì bản đồ phẳng. */
  heightAt?(c: number, r: number): number;
}

/** Khung bậc thang đơn trong Tilemap_Elevation (hàng 7, cột 3). */
const STAIRS_FRAME = 7 * 4 + 3;

export interface DrawnTerrain {
  layers: Phaser.Tilemaps.TilemapLayer[];
  /** Bọt sóng ven biển kèm ô của nó (để bật/tắt theo khối). */
  foam: Array<{ c: number; r: number; sprite: Phaser.GameObjects.Sprite }>;
  bridges: Phaser.GameObjects.Image[];
  /** Bóng đổ, bậc thang của cao nguyên (bản đồ 2,5D). */
  extras: Phaser.GameObjects.GameObject[];
}

/** Vẽ địa hình của lưới `g` với góc trên trái ở (ox, oy) pixel thế giới. */
export function drawTerrainGrid(scene: Phaser.Scene, g: GridView, ox: number, oy: number, seed: number): DrawnTerrain {
  const tm = scene.make.tilemap({ tileWidth: TILE, tileHeight: TILE, width: g.cols, height: g.rows });
  const set = (key: string) => tm.addTilesetImage(key, key, TILE, TILE, 0, 0)!;
  const sets = {
    plain: set(LAND.plain),
    forest: set(LAND.forest),
    mountain: set(LAND.mountain),
    dry: set(LAND.dry),
    foreign: set(LAND.foreign),
  };
  // Mỗi loại mặt đất một lớp; ô ở mép vùng là ô viền của tileset nên các vùng chồng lên nhau mềm mại.
  const foreign = tm.createBlankLayer('foreign', sets.foreign, ox, oy)!.setDepth(-21).setAlpha(0.6);
  const ground = tm.createBlankLayer('ground', sets.plain, ox, oy)!.setDepth(-20);
  const forest = tm.createBlankLayer('forest', sets.forest, ox, oy)!.setDepth(-19);
  const dry = tm.createBlankLayer('dry', sets.dry, ox, oy)!.setDepth(-18);
  const cliffs = tm.createBlankLayer('cliffs', sets.mountain, ox, oy)!.setDepth(-17);
  const mountain = tm.createBlankLayer('mountain', sets.mountain, ox, oy)!.setDepth(-16);

  const rand = mulberry32(seed);
  const is = (pred: (t: number) => boolean) => (c: number, r: number) => pred(g.terrainAt(c, r));
  const groundAt = (c: number, r: number) => g.ground(c, r);
  const forestAt = is((t) => t === Terrain.Forest);
  const dryAt = is((t) => t === Terrain.Dry || (t === Terrain.Steppe && !g.heightAt));
  const mountainAt = is((t) => t === Terrain.Mountain);
  const mask = (f: (c: number, r: number) => boolean, c: number, r: number, elevated = false) =>
    landTileIndex(f(c, r - 1), f(c + 1, r), f(c, r + 1), f(c - 1, r), elevated);
  const interior = landTileIndex(true, true, true, true);
  const touchesSea = (c: number, r: number) =>
    [[1, 0], [-1, 0], [0, 1], [0, -1]].some(([dc, dr]) => {
      const t = g.terrainAt(c + dc, r + dr);
      return t === Terrain.Sea || t === Terrain.Lake;
    });

  const highAt = (c: number, r: number) => g.heightAt?.(c, r) === 1;
  const foam: DrawnTerrain['foam'] = [];
  for (let r = 0; r < g.rows; r++) {
    for (let c = 0; c < g.cols; c++) {
      if (!groundAt(c, r)) continue;
      const t = g.terrainAt(c, r);
      const idx = mask(groundAt, c, r);
      if (t === Terrain.Foreign) foreign.putTileAt(sets.foreign.firstgid + idx, c, r);
      else ground.putTileAt(sets.plain.firstgid + idx, c, r);

      if (idx !== interior && touchesSea(c, r)) {
        const sprite = scene.add
          .sprite(ox + c * TILE + TILE / 2, oy + r * TILE + TILE / 2, 'foam')
          .setDepth(-25)
          .play({ key: 'foam', startFrame: Math.floor(rand() * 16) });
        foam.push({ c, r, sprite });
      }

      if (highAt(c, r)) continue;
      // Bản đồ 2,5D: rừng chỉ thể hiện bằng cây, không tô nền rừng (để không lẫn với cao nguyên).
      if (t === Terrain.Forest && !g.heightAt) forest.putTileAt(sets.forest.firstgid + mask(forestAt, c, r), c, r);
      // Bản đồ 2,5D: thảo nguyên vẽ như đồng cỏ cho gọn mắt, chỉ vùng khô có nền cát.
      if (t === Terrain.Dry || (t === Terrain.Steppe && !g.heightAt)) {
        const tile = dry.putTileAt(sets.dry.firstgid + mask(dryAt, c, r), c, r);
        if (t === Terrain.Dry) tile.tint = 0xf6dcae;
      }
      if (t === Terrain.Mountain) {
        mountain.putTileAt(sets.mountain.firstgid + mask(mountainAt, c, r, true), c, r);
        if (r + 1 < g.rows && !mountainAt(c, r + 1))
          cliffs.putTileAt(sets.mountain.firstgid + cliffTileIndex(mountainAt(c + 1, r), mountainAt(c - 1, r)), c, r + 1);
      }
    }
  }

  // Cao nguyên 2,5D: bóng đổ, mặt cỏ nâng cao, vách đá phía nam, bậc thang.
  const extras: Phaser.GameObjects.GameObject[] = [];
  if (g.heightAt) {
    // Mỗi tileset một lớp (các tileset đều bắt đầu từ gid 0 nên không gộp chung một lớp được).
    const highLayers = {
      plain: tm.createBlankLayer('high-plain', sets.plain, ox, oy)!.setDepth(-17.5),
      forest: tm.createBlankLayer('high-forest', sets.forest, ox, oy)!.setDepth(-17.5),
      dry: tm.createBlankLayer('high-dry', sets.dry, ox, oy)!.setDepth(-17.5),
    };
    const kindOf = (t: number): 'forest' | 'dry' | 'plain' => (t === Terrain.Dry ? 'dry' : 'plain');
    for (let r = 0; r < g.rows; r++)
      for (let c = 0; c < g.cols; c++) {
        if (!highAt(c, r)) continue;
        const t = g.terrainAt(c, r);
        const kind = kindOf(t);
        const ts = sets[kind];
        const high = highLayers[kind];
        const tile = high.putTileAt(ts.firstgid + mask(highAt, c, r, true), c, r);
        if (t === Terrain.Dry) tile.tint = 0xf6dcae;
        if (r + 1 >= g.rows || highAt(c, r + 1)) continue;
        if (g.heightAt(c, r + 1) === 3)
          extras.push(scene.add.image(ox + c * TILE + TILE / 2, oy + (r + 1) * TILE + TILE / 2, 'elev', STAIRS_FRAME).setDepth(-17.4));
        else high.putTileAt(ts.firstgid + cliffTileIndex(highAt(c + 1, r), highAt(c - 1, r)), c, r + 1);
      }
    extras.unshift(highLayers.plain, highLayers.forest, highLayers.dry);
    // Đất thấp tối đi một chút, cao nguyên sáng hơn (ánh nắng chiếu từ trên xuống).
    for (const l of [ground, forest, dry])
      l.forEachTile((t) => {
        if (t.index >= 0 && !highAt(t.x, t.y)) t.tint = t.tint === 0xffffff ? 0xdfe6d6 : 0xd2c2a0;
      });
  }

  // Cầu gỗ (Bridge_All.png của Update 010, lưới 3x4 ô 64px).
  const bridges = g.bridges.map((b) => {
    let frame: number;
    if (b.dir === 'h') {
      const left = g.ground(b.col - 1, b.row);
      const right = g.ground(b.col + 1, b.row);
      frame = left && !right ? 0 : right && !left ? 2 : 1;
    } else {
      const top = g.ground(b.col, b.row - 1);
      const bottom = g.ground(b.col, b.row + 1);
      frame = top && !bottom ? 3 : bottom && !top ? 9 : 6;
    }
    return scene.add.image(ox + b.col * TILE + TILE / 2, oy + b.row * TILE + TILE / 2, 'bridge', frame).setDepth(-15);
  });

  return { layers: [foreign, ground, forest, dry, cliffs, mountain], foam, bridges, extras };
}

/** 'solid' = ô trắng để tô màu; 'edges' = 16 khung viền theo mặt nạ (trên=1, phải=2, dưới=4, trái=8). */
export function makeOverlayTextures(scene: Phaser.Scene): void {
  if (!scene.textures.exists('edges')) {
    const tex = scene.textures.createCanvas('edges', TILE * 16, TILE)!;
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
  if (!scene.textures.exists('solid')) {
    const fill = scene.textures.createCanvas('solid', TILE, TILE)!;
    fill.getContext().fillStyle = '#ffffff';
    fill.getContext().fillRect(0, 0, TILE, TILE);
    fill.refresh();
  }
}

/** Mặt nạ viền 4 hướng: bit bật khi ô kề thuộc vùng khác. */
export function edgeBits(c: number, r: number, differs: (c: number, r: number) => boolean): number {
  let bits = 0;
  if (differs(c, r - 1)) bits |= 1;
  if (differs(c + 1, r)) bits |= 2;
  if (differs(c, r + 1)) bits |= 4;
  if (differs(c - 1, r)) bits |= 8;
  return bits;
}
