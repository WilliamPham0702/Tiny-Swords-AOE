// Bản đồ châu Âu trên lưới ô, dựng từ dữ liệu thật Natural Earth (public domain).
// Lưới được tạo sẵn bởi scripts/build-europe-grid.mjs và lưu ở src/data/europe-grid.json.
// Không phụ thuộc Phaser để kiểm thử được bằng Vitest.

import gridData from '../data/europe-grid.json';

export type CountryId = 0 | 1 | 2 | 3 | 4;

export interface Country {
  id: CountryId;
  key: string;
  name: string;
  /** Ô thủ đô (cột, hàng), luôn nằm trên đất của nước đó. */
  capital: { col: number; row: number };
}

export interface Bridge {
  col: number;
  row: number;
  dir: 'h' | 'v';
}

export interface GameMap {
  cols: number;
  rows: number;
  /** -1 = biển, 0..4 = id nước. Chỉ số = row * cols + col. */
  owner: Int8Array;
  /** Ô cầu nối đảo vào đất liền (nằm trên biển, đi bộ qua được). */
  bridges: Bridge[];
  countries: Country[];
}

interface GridFile {
  lonMin: number;
  latMax: number;
  tilesPerDeg: number;
  lonScale: number;
  cols: number;
  rows: number;
  grid: string[];
  bridges: Array<[number, number, string]>;
}

const DATA = gridData as unknown as GridFile;

/** 5 vùng gom từ các nước thật. Thủ đô đặt gần thành phố tiêu biểu của vùng. */
export const COUNTRY_DEFS: Array<Omit<Country, 'capital'> & { capitalLonLat: [number, number] }> = [
  { id: 0, key: 'west', name: 'Tây Âu', capitalLonLat: [2.35, 48.86] }, // Paris
  { id: 1, key: 'north', name: 'Bắc Âu', capitalLonLat: [15, 61] }, // giữa Thụy Điển
  { id: 2, key: 'central', name: 'Trung Âu', capitalLonLat: [13.4, 52.5] }, // Berlin
  { id: 3, key: 'east', name: 'Đông Âu', capitalLonLat: [27.56, 53.9] }, // Minsk
  { id: 4, key: 'south', name: 'Nam Âu', capitalLonLat: [20.46, 44.8] }, // Belgrade
];

export function lonLatToTile(lon: number, lat: number): { col: number; row: number } {
  return {
    col: Math.floor((lon - DATA.lonMin) * DATA.tilesPerDeg * DATA.lonScale),
    row: Math.floor((DATA.latMax - lat) * DATA.tilesPerDeg),
  };
}

export function buildEuropeMap(): GameMap {
  const { cols, rows } = DATA;
  const owner = new Int8Array(cols * rows).fill(-1);
  DATA.grid.forEach((line, r) => {
    for (let c = 0; c < cols; c++) {
      const ch = line[c];
      if (ch >= '0' && ch <= '4') owner[r * cols + c] = Number(ch);
    }
  });
  const bridges: Bridge[] = DATA.bridges.map(([col, row, dir]) => ({ col, row, dir: dir === 'v' ? 'v' : 'h' }));
  const countries: Country[] = COUNTRY_DEFS.map((d) => ({
    id: d.id,
    key: d.key,
    name: d.name,
    capital: nearestOwnedTile(owner, cols, rows, d.id, lonLatToTile(...d.capitalLonLat)),
  }));
  return { cols, rows, owner, bridges, countries };
}

function nearestOwnedTile(
  owner: Int8Array,
  cols: number,
  rows: number,
  id: CountryId,
  from: { col: number; row: number },
): { col: number; row: number } {
  let best = { col: -1, row: -1 };
  let bestScore = Infinity;
  for (let r = 1; r < rows - 1; r++) {
    for (let c = 1; c < cols - 1; c++) {
      if (owner[r * cols + c] !== id) continue;
      // Ưu tiên ô có cả 8 ô xung quanh cùng nước để đặt lâu đài.
      let interior = 0;
      for (let dr = -1; dr <= 1; dr++)
        for (let dc = -1; dc <= 1; dc++) if (owner[(r + dr) * cols + c + dc] === id) interior++;
      const d = (c - from.col) ** 2 + (r - from.row) ** 2;
      const score = d + (9 - interior) * 50;
      if (score < bestScore) {
        bestScore = score;
        best = { col: c, row: r };
      }
    }
  }
  return best;
}

/** Ô (col,row) có phải đất không. */
export function isLand(map: GameMap, col: number, row: number): boolean {
  return ownerAt(map, col, row) >= 0;
}

export function isBridge(map: GameMap, col: number, row: number): boolean {
  return map.bridges.some((b) => b.col === col && b.row === row);
}

/** Lính đi bộ qua được: đất hoặc cầu. */
export function isWalkable(map: GameMap, col: number, row: number): boolean {
  return isLand(map, col, row) || isBridge(map, col, row);
}

export function ownerAt(map: GameMap, col: number, row: number): number {
  if (col < 0 || row < 0 || col >= map.cols || row >= map.rows) return -1;
  return map.owner[row * map.cols + col];
}

/** Đếm số ô đất của từng nước. */
export function landCounts(map: GameMap): number[] {
  const counts = [0, 0, 0, 0, 0];
  for (const o of map.owner) if (o >= 0) counts[o]++;
  return counts;
}

/** Số cột của Tilemap_colorN.png (576 / 64). */
const TILESET_COLS = 9;

/**
 * Chọn ô trong Tilemap_colorN.png theo 4 ô kề (trên, phải, dưới, trái).
 * Khối 3x3 ở góc trái trên, dải dọc ở cột 3, dải ngang ở hàng 3, ô lẻ ở (3,3).
 */
export function landTileIndex(n: boolean, e: boolean, s: boolean, w: boolean): number {
  const tx = w && e ? 1 : e ? 0 : w ? 2 : 3;
  const ty = n && s ? 1 : s ? 0 : n ? 2 : 3;
  return ty * TILESET_COLS + tx;
}
