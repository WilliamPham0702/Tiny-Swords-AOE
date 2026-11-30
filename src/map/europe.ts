// Bản đồ châu Âu trên lưới ô, dựng từ dữ liệu thật Natural Earth (public domain):
// biên giới các nước, sông, hồ, dãy núi, thảo nguyên. Lưới được tạo sẵn bởi
// scripts/build-europe-grid.mjs và lưu ở src/data/europe-grid.json.
// Không phụ thuộc Phaser để kiểm thử được bằng Vitest.

import gridData from '../data/europe-grid.json';

export const Terrain = {
  Sea: 0,
  Foreign: 1,
  Lake: 2,
  River: 3,
  Plain: 4,
  Forest: 5,
  Mountain: 6,
  Steppe: 7,
  Dry: 8,
} as const;
export type TerrainId = (typeof Terrain)[keyof typeof Terrain];

export const TERRAIN_CHAR: Record<string, TerrainId> = {
  '.': Terrain.Sea,
  x: Terrain.Foreign,
  l: Terrain.Lake,
  r: Terrain.River,
  p: Terrain.Plain,
  f: Terrain.Forest,
  m: Terrain.Mountain,
  s: Terrain.Steppe,
  d: Terrain.Dry,
};

/** Nước chơi được: mã ADM0_A3, tên tiếng Việt, tọa độ thủ đô thật. */
export interface PlayableDef {
  code: string;
  name: string;
  capital: [lon: number, lat: number];
}

/**
 * 15 nước lớn chơi được; mỗi trận bốc ngẫu nhiên 5 nước. Các nước châu Âu khác là đất trung lập.
 * Đổi danh sách ở đây, không cần dựng lại lưới.
 */
export const PLAYABLE: PlayableDef[] = [
  { code: 'FRA', name: 'Pháp', capital: [2.35, 48.86] },
  { code: 'ESP', name: 'Tây Ban Nha', capital: [-3.7, 40.42] },
  { code: 'GBR', name: 'Anh', capital: [-0.13, 51.5] },
  { code: 'DEU', name: 'Đức', capital: [13.4, 52.52] },
  { code: 'ITA', name: 'Ý', capital: [12.5, 41.9] },
  { code: 'POL', name: 'Ba Lan', capital: [21.01, 52.23] },
  { code: 'SWE', name: 'Thụy Điển', capital: [18.07, 59.33] },
  { code: 'UKR', name: 'Ukraina', capital: [30.52, 50.45] },
  { code: 'ROU', name: 'Romania', capital: [26.1, 44.43] },
  { code: 'GRC', name: 'Hy Lạp', capital: [23.73, 37.98] },
  { code: 'NOR', name: 'Na Uy', capital: [10.75, 59.91] },
  { code: 'FIN', name: 'Phần Lan', capital: [24.94, 60.17] },
  { code: 'BLR', name: 'Belarus', capital: [27.56, 53.9] },
  { code: 'BGR', name: 'Bulgaria', capital: [23.32, 42.7] },
  { code: 'HUN', name: 'Hungary', capital: [19.04, 47.5] },
];

export interface Bridge {
  col: number;
  row: number;
  /** 'h' = đi ngang qua cầu (cầu nằm ngang), 'v' = đi dọc. */
  dir: 'h' | 'v';
}

export interface CountryInfo extends PlayableDef {
  /** Chỉ số trong map.codes. */
  index: number;
  /** Ô thủ đô (đất đi được, gần thủ đô thật nhất). */
  capitalTile: { col: number; row: number };
  /** Khung bao các ô đất của nước (để camera vừa một màn hình). */
  bounds: { col0: number; row0: number; col1: number; row1: number };
  tiles: number;
}

export interface GameMap {
  cols: number;
  rows: number;
  /** Mã ADM0_A3 của mọi nước châu Âu có trên lưới. */
  codes: string[];
  /** Chỉ số nước trong `codes`, -1 = không thuộc nước châu Âu nào. */
  country: Int16Array;
  terrain: Uint8Array;
  bridges: Bridge[];
  bridgeAt: Map<number, Bridge>;
  playable: CountryInfo[];
  lonMin: number;
  latMax: number;
  tilesPerDeg: number;
  lonScale: number;
}

interface GridFile {
  lonMin: number;
  latMax: number;
  tilesPerDeg: number;
  lonScale: number;
  cols: number;
  rows: number;
  alphabet: string;
  codes: string[];
  country: string[];
  terrain: string[];
  bridges: Array<[number, number, string]>;
}

const DATA = gridData as unknown as GridFile;

let cached: GameMap | null = null;

export function buildEuropeMap(): GameMap {
  if (cached) return cached;
  const { cols, rows } = DATA;
  const country = new Int16Array(cols * rows).fill(-1);
  const terrain = new Uint8Array(cols * rows);
  for (let r = 0; r < rows; r++) {
    const cl = DATA.country[r];
    const tl = DATA.terrain[r];
    for (let c = 0; c < cols; c++) {
      const i = r * cols + c;
      if (cl[c] !== '.') country[i] = DATA.alphabet.indexOf(cl[c]);
      terrain[i] = TERRAIN_CHAR[tl[c]] ?? Terrain.Sea;
    }
  }
  const bridges: Bridge[] = DATA.bridges.map(([col, row, dir]) => ({ col, row, dir: dir === 'v' ? 'v' : 'h' }));
  const bridgeAt = new Map(bridges.map((b) => [b.row * cols + b.col, b]));

  const map: GameMap = {
    cols,
    rows,
    codes: DATA.codes,
    country,
    terrain,
    bridges,
    bridgeAt,
    playable: [],
    lonMin: DATA.lonMin,
    latMax: DATA.latMax,
    tilesPerDeg: DATA.tilesPerDeg,
    lonScale: DATA.lonScale,
  };
  map.playable = PLAYABLE.map((def) => describeCountry(map, def));
  cached = map;
  return map;
}

export function lonLatToTile(map: GameMap, lon: number, lat: number): { col: number; row: number } {
  return {
    col: Math.floor((lon - map.lonMin) * map.tilesPerDeg * map.lonScale),
    row: Math.floor((map.latMax - lat) * map.tilesPerDeg),
  };
}

function describeCountry(map: GameMap, def: PlayableDef): CountryInfo {
  const index = map.codes.indexOf(def.code);
  if (index < 0) throw new Error(`Không có nước ${def.code} trên lưới`);
  const target = lonLatToTile(map, ...def.capital);
  let col0 = Infinity;
  let row0 = Infinity;
  let col1 = -Infinity;
  let row1 = -Infinity;
  let tiles = 0;
  let best = { col: -1, row: -1 };
  let bestScore = Infinity;
  for (let r = 0; r < map.rows; r++) {
    for (let c = 0; c < map.cols; c++) {
      const i = r * map.cols + c;
      if (map.country[i] !== index) continue;
      tiles++;
      col0 = Math.min(col0, c);
      row0 = Math.min(row0, r);
      col1 = Math.max(col1, c);
      row1 = Math.max(row1, r);
      if (!isBuildable(map, c, r)) continue;
      // Ưu tiên ô có nhiều ô xây được xung quanh để đặt lâu đài.
      let open = 0;
      for (let dr = -2; dr <= 2; dr++)
        for (let dc = -2; dc <= 2; dc++)
          if (isBuildable(map, c + dc, r + dr) && countryAt(map, c + dc, r + dr) === index) open++;
      const score = (c - target.col) ** 2 + (r - target.row) ** 2 + (25 - open) * 4;
      if (score < bestScore) {
        bestScore = score;
        best = { col: c, row: r };
      }
    }
  }
  return { ...def, index, capitalTile: best, bounds: { col0, row0, col1, row1 }, tiles };
}

const inside = (map: GameMap, c: number, r: number) => c >= 0 && r >= 0 && c < map.cols && r < map.rows;

export function terrainAt(map: GameMap, col: number, row: number): TerrainId {
  return inside(map, col, row) ? (map.terrain[row * map.cols + col] as TerrainId) : Terrain.Sea;
}

export function countryAt(map: GameMap, col: number, row: number): number {
  return inside(map, col, row) ? map.country[row * map.cols + col] : -1;
}

/** Nước (sông, hồ, biển) hoặc đất ngoài châu Âu. */
export function isWaterTerrain(t: number): boolean {
  return t === Terrain.Sea || t === Terrain.Lake || t === Terrain.River;
}

/** Ô có mặt đất (kể cả đất ngoài bản đồ), dùng để vẽ bờ biển. */
export function isGround(map: GameMap, col: number, row: number): boolean {
  return !isWaterTerrain(terrainAt(map, col, row));
}

/** Đất châu Âu không phải núi, sông, hồ: xây và đi lại dễ. */
export function isBuildable(map: GameMap, col: number, row: number): boolean {
  const t = terrainAt(map, col, row);
  return countryAt(map, col, row) >= 0 && t !== Terrain.Mountain && !isWaterTerrain(t) && t !== Terrain.Foreign;
}

/** Lính đi bộ qua được: đất châu Âu không phải nước, hoặc cầu. */
export function isWalkable(map: GameMap, col: number, row: number): boolean {
  if (!inside(map, col, row)) return false;
  const i = row * map.cols + col;
  if (map.bridgeAt.has(i)) return true;
  const t = map.terrain[i];
  return map.country[i] >= 0 && !isWaterTerrain(t) && t !== Terrain.Foreign;
}

/** Số cột của Tilemap_colorN.png (576 / 64). */
export const TILESET_COLS = 9;

/**
 * Chọn ô trong Tilemap_colorN.png theo 4 ô kề (trên, phải, dưới, trái).
 * Khối 3x3 ở góc trái trên, dải dọc ở cột 3, dải ngang ở hàng 3, ô lẻ ở (3,3).
 * `elevated` dùng nửa phải (cột 5-8) là mặt đất cao có vách đá.
 */
export function landTileIndex(n: boolean, e: boolean, s: boolean, w: boolean, elevated = false): number {
  const tx = w && e ? 1 : e ? 0 : w ? 2 : 3;
  const ty = n && s ? 1 : s ? 0 : n ? 2 : 3;
  return ty * TILESET_COLS + tx + (elevated ? 5 : 0);
}

/** Ô vách đá (hàng 4, cột 5-8) đặt dưới mép dưới của vùng núi. */
export function cliffTileIndex(e: boolean, w: boolean): number {
  const tx = w && e ? 1 : e ? 0 : w ? 2 : 3;
  return 4 * TILESET_COLS + 5 + tx;
}

/**
 * Đường đi ngắn nhất (BFS 4 hướng) qua các ô đi được, kể cả cầu. Trả về danh sách ô từ `from`
 * tới `to` (gồm cả hai đầu), hoặc null nếu không tới được.
 */
export function findPath(
  map: GameMap,
  from: { col: number; row: number },
  to: { col: number; row: number },
): Array<{ col: number; row: number }> | null {
  const { cols } = map;
  const start = from.row * cols + from.col;
  const goal = to.row * cols + to.col;
  const prev = new Int32Array(cols * map.rows).fill(-2);
  prev[start] = -1;
  const queue = new Int32Array(cols * map.rows);
  let head = 0;
  let tail = 0;
  queue[tail++] = start;
  while (head < tail) {
    const i = queue[head++];
    if (i === goal) break;
    const c = i % cols;
    const r = (i - c) / cols;
    for (const [dc, dr] of [[1, 0], [-1, 0], [0, 1], [0, -1]] as const) {
      const nc = c + dc;
      const nr = r + dr;
      if (!isWalkable(map, nc, nr)) continue;
      const n = nr * cols + nc;
      if (prev[n] !== -2) continue;
      prev[n] = i;
      queue[tail++] = n;
    }
  }
  if (prev[goal] === -2) return null;
  const path: Array<{ col: number; row: number }> = [];
  for (let i = goal; i !== -1; i = prev[i]) path.push({ col: i % cols, row: Math.floor(i / cols) });
  return path.reverse();
}

/**
 * Láng giềng giữa các nước chơi được: chung biên giới, hoặc cách nhau một eo biển hẹp
 * (không quá `gap` ô, ví dụ Anh và Pháp qua eo biển Manche).
 */
export function playableNeighbors(map: GameMap, gap = 3): Map<string, Set<string>> {
  const out = new Map<string, Set<string>>(map.playable.map((p) => [p.code, new Set<string>()]));
  const codeOf = new Map(map.playable.map((p) => [p.index, p.code]));
  const { cols, rows } = map;
  for (let r = 0; r < rows; r++)
    for (let c = 0; c < cols; c++) {
      const a = codeOf.get(map.country[r * cols + c]);
      if (!a) continue;
      // Nhìn sang phải và xuống dưới tối đa gap+1 ô, chỉ qua biển hoặc ngay sát nhau.
      for (const [dc, dr] of [[1, 0], [0, 1]]) {
        for (let k = 1; k <= gap + 1; k++) {
          const cc = c + dc * k;
          const rr = r + dr * k;
          if (cc >= cols || rr >= rows) break;
          const idx = map.country[rr * cols + cc];
          if (idx < 0) {
            if (isWaterTerrain(map.terrain[rr * cols + cc])) continue;
            break;
          }
          const b = codeOf.get(idx);
          if (b && b !== a) {
            out.get(a)!.add(b);
            out.get(b)!.add(a);
          }
          if (k > 1 || idx >= 0) break;
        }
      }
    }
  return out;
}
