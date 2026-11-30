// Bản đồ riêng (phóng to) của từng nước: một vùng lãnh thổ thật quanh thủ đô, mỗi ô khoảng 5 km.
// Dựng sẵn bởi scripts/build_local_maps.py (Natural Earth, ESA WorldCover, AWS Terrain Tiles)
// và lưu ở src/data/local-maps.json. Không phụ thuộc Phaser để kiểm thử được.

import localData from '../data/local-maps.json';
import { TERRAIN_CHAR, Terrain, isWaterTerrain, type Bridge, type TerrainId } from './europe';

/** Chủ đất của ô: không có (biển), nước mình, nước châu Âu khác, đất ngoài châu Âu. */
export const Owner = { None: 0, Own: 1, Neighbor: 2, Outside: 3 } as const;
export type OwnerId = (typeof Owner)[keyof typeof Owner];

export interface LocalMap {
  code: string;
  cols: number;
  rows: number;
  /** Tọa độ thật của góc trên trái và kích thước ô (độ). */
  lon0: number;
  lat1: number;
  dlon: number;
  dlat: number;
  capital: { col: number; row: number };
  owner: Uint8Array;
  terrain: Uint8Array;
  /** Mật độ cây thật 0-9 mỗi ô. */
  trees: Uint8Array;
  /** Mật độ bụi cây, đồng cỏ 0-9. */
  bushes: Uint8Array;
  /** Mật độ nhà cửa thật 0-9 (thành phố, làng). */
  built: Uint8Array;
  bridges: Bridge[];
  bridgeAt: Map<number, Bridge>;
}

interface LocalFile {
  code: string;
  lon0: number;
  lat1: number;
  dlon: number;
  dlat: number;
  cols: number;
  rows: number;
  capital: [number, number];
  owner: string[];
  terrain: string[];
  trees: string[];
  bushes: string[];
  built: string[];
  bridges: Array<[number, number, string]>;
}

const DATA = localData as unknown as { maps: Record<string, LocalFile> };
const OWNER_CHAR: Record<string, OwnerId> = { '.': Owner.None, o: Owner.Own, n: Owner.Neighbor, x: Owner.Outside };
const cache = new Map<string, LocalMap>();

export function hasLocalMap(code: string): boolean {
  return code in DATA.maps;
}

export function getLocalMap(code: string): LocalMap {
  const hit = cache.get(code);
  if (hit) return hit;
  const f = DATA.maps[code];
  if (!f) throw new Error(`Chưa có bản đồ riêng cho ${code}`);
  const n = f.cols * f.rows;
  const owner = new Uint8Array(n);
  const terrain = new Uint8Array(n);
  const trees = new Uint8Array(n);
  const bushes = new Uint8Array(n);
  const built = new Uint8Array(n);
  for (let r = 0; r < f.rows; r++)
    for (let c = 0; c < f.cols; c++) {
      const i = r * f.cols + c;
      owner[i] = OWNER_CHAR[f.owner[r][c]] ?? Owner.None;
      // 'x' trong lưới địa hình là đất ngoài châu Âu.
      terrain[i] = TERRAIN_CHAR[f.terrain[r][c]] ?? Terrain.Sea;
      trees[i] = Number(f.trees[r][c]);
      bushes[i] = Number(f.bushes[r][c]);
      built[i] = Number(f.built[r][c]);
    }
  const bridges: Bridge[] = f.bridges.map(([col, row, d]) => ({ col, row, dir: d === 'v' ? 'v' : 'h' }));
  const map: LocalMap = {
    code,
    cols: f.cols,
    rows: f.rows,
    lon0: f.lon0,
    lat1: f.lat1,
    dlon: f.dlon,
    dlat: f.dlat,
    capital: { col: f.capital[0], row: f.capital[1] },
    owner,
    terrain,
    trees,
    bushes,
    built,
    bridges,
    bridgeAt: new Map(bridges.map((b) => [b.row * f.cols + b.col, b])),
  };
  cache.set(code, map);
  return map;
}

const inside = (m: LocalMap, c: number, r: number) => c >= 0 && r >= 0 && c < m.cols && r < m.rows;

export function localTerrainAt(m: LocalMap, c: number, r: number): TerrainId {
  return inside(m, c, r) ? (m.terrain[r * m.cols + c] as TerrainId) : Terrain.Sea;
}

export function localOwnerAt(m: LocalMap, c: number, r: number): OwnerId {
  return inside(m, c, r) ? (m.owner[r * m.cols + c] as OwnerId) : Owner.None;
}

/** Ô có mặt đất (để vẽ bờ). */
export function localIsGround(m: LocalMap, c: number, r: number): boolean {
  return !isWaterTerrain(localTerrainAt(m, c, r));
}

/** Đất của nước mình, không phải núi, nước: đặt nhà, công trình được. */
export function localBuildable(m: LocalMap, c: number, r: number): boolean {
  const t = localTerrainAt(m, c, r);
  return localOwnerAt(m, c, r) === Owner.Own && !isWaterTerrain(t) && t !== Terrain.Mountain && t !== Terrain.Foreign;
}

/** Lính đi bộ được: đất (kể cả núi) của nước mình hoặc nước láng giềng, hoặc cầu. */
export function localWalkable(m: LocalMap, c: number, r: number): boolean {
  if (!inside(m, c, r)) return false;
  const i = r * m.cols + c;
  if (m.bridgeAt.has(i)) return true;
  const t = m.terrain[i];
  return (m.owner[i] === Owner.Own || m.owner[i] === Owner.Neighbor) && !isWaterTerrain(t) && t !== Terrain.Foreign;
}
