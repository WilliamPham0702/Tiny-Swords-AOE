"""Dựng lưới bản đồ thế giới (2 ô mỗi độ) cho cấp zoom "Thế giới".

Dữ liệu thật:
- Biên giới các nước, hồ: Natural Earth 1:50m (public domain, naturalearthdata.com).
- Sa mạc, dãy núi: Natural Earth 1:10m geography_regions_polys.
- Độ cao: AWS Terrain Tiles (SRTM, GMTED, ETOPO1).
Rừng, rừng nhiệt đới, đài nguyên, thảo nguyên suy ra theo vĩ độ, độ cao và vùng địa lý.

Kết quả: src/data/world-grid.json (được commit, game không cần mạng lúc chạy).
Dùng:  python3 scripts/build_world_grid.py [--print]
"""

from __future__ import annotations

import json
import sys
import urllib.request
from pathlib import Path

import numpy as np
from shapely import contains_xy
from shapely.geometry import shape
from shapely.prepared import prep

sys.path.insert(0, str(Path(__file__).parent))
from geodata import CACHE, elevation  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
NE_BASE = 'https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson'

TPD = 2
LON_MIN, LON_MAX = -180.0, 180.0
LAT_MAX, LAT_MIN = 84.0, -60.0
COLS = int((LON_MAX - LON_MIN) * TPD)
ROWS = int((LAT_MAX - LAT_MIN) * TPD)
ELEV_Z = 4


def load_ne(name: str) -> dict:
    path = CACHE.parent / 'ne' / f'{name}.geojson'
    if not path.exists():
        path.parent.mkdir(parents=True, exist_ok=True)
        print('[ne] tải', name)
        with urllib.request.urlopen(f'{NE_BASE}/{name}.geojson', timeout=180) as res:
            path.write_bytes(res.read())
    return json.loads(path.read_text())


def mask_of(geoms, lons, lats) -> np.ndarray:
    out = np.zeros(lons.shape, dtype=bool)
    for g in geoms:
        x0, y0, x1, y1 = g.bounds
        sel = (lons >= x0) & (lons <= x1) & (lats >= y0) & (lats <= y1) & ~out
        if sel.any():
            out[sel] = contains_xy(g, lons[sel], lats[sel])
    return out


def rle(values) -> list:
    out: list = []
    prev, n = None, 0
    for v in values:
        if v == prev:
            n += 1
            continue
        if prev is not None:
            out += [prev, n]
        prev, n = v, 1
    out += [prev, n]
    return out


def main() -> None:
    cols = np.arange(COLS)
    rows = np.arange(ROWS)
    lons, lats = np.meshgrid(LON_MIN + (cols + 0.5) / TPD, LAT_MAX - (rows + 0.5) / TPD)

    countries = load_ne('ne_50m_admin_0_countries')['features']
    codes: list[str] = []
    names: dict[str, str] = {}
    country = np.full(lons.shape, -1, dtype=np.int32)
    # Nước lớn trước, để nước nhỏ (nằm trong nước lớn) không bị đè.
    feats = sorted(countries, key=lambda f: -shape(f['geometry']).area)
    for f in feats:
        p = f['properties']
        code = p['ADM0_A3']
        g = shape(f['geometry'])
        m = mask_of([g], lons, lats)
        if not m.any():
            continue
        if code not in codes:
            codes.append(code)
            names[code] = p['NAME']
        country[m] = codes.index(code)
    land = country >= 0

    lakes = mask_of([shape(f['geometry']) for f in load_ne('ne_50m_lakes')['features']], lons, lats)
    regions = load_ne('ne_10m_geography_regions_polys')['features']
    deserts = mask_of([shape(f['geometry']) for f in regions if f['properties']['FEATURECLA'] == 'Desert'], lons, lats)
    ranges = mask_of([shape(f['geometry']) for f in regions if f['properties']['FEATURECLA'] == 'Range/mtn'], lons, lats)

    print('[elev] lấy độ cao…')
    elev = elevation(lons, np.clip(lats, -84, 84), ELEV_Z)

    code_at = np.array(codes + ['---'])[country]
    t = np.full(lons.shape, 'p', dtype='<U1')
    alat = np.abs(lats)
    t[(alat <= 12)] = 'j'
    t[(lats >= 50) & (lats < 64)] = 'f'
    t[(lats <= -40)] = 'f'
    t[(lats >= 64)] = 't'
    steppe = (lons >= 45) & (lons <= 120) & (lats >= 38) & (lats <= 52)
    steppe |= (lons >= -112) & (lons <= -95) & (lats >= 32) & (lats <= 52)  # Đại Bình nguyên Bắc Mỹ
    steppe |= (lons >= -70) & (lons <= -60) & (lats >= -45) & (lats <= -30)  # Pampas
    t[steppe] = 's'
    sahara = (lons >= -17) & (lons <= 60) & (lats >= 16) & (lats <= 31)
    australia = (lons >= 118) & (lons <= 145) & (lats >= -32) & (lats <= -20)
    t[deserts | sahara | australia] = 'd'
    t[(elev >= 1800) | ((elev >= 900) & ranges)] = 'm'
    ice = (code_at == 'ATA') | ((code_at == 'GRL') & (elev >= 300)) | (lats >= 80)
    t[ice] = 'i'
    t[~land] = '.'
    t[lakes & land] = 'l'
    country[lakes] = -1

    out = {
        'source': 'Natural Earth 1:50m/1:10m (public domain); AWS Terrain Tiles (SRTM, GMTED, ETOPO1)',
        'generatedBy': 'scripts/build_world_grid.py',
        'lonMin': LON_MIN,
        'latMax': LAT_MAX,
        'tilesPerDeg': TPD,
        'cols': COLS,
        'rows': ROWS,
        'codes': codes,
        'names': names,
        'terrainLegend': {'.': 'sea', 'l': 'lake', 'i': 'ice', 'm': 'mountain', 'd': 'desert', 't': 'tundra',
                          'f': 'forest', 'j': 'jungle', 's': 'steppe', 'p': 'plain'},
        # Mỗi hàng: [giá trị, số ô, giá trị, số ô, ...] (-1 = biển, hồ).
        'country': [rle(country[r].tolist()) for r in range(ROWS)],
        'terrain': [''.join(f'{v}{n}' for v, n in zip(*[iter(rle(t[r].tolist()))] * 2)) for r in range(ROWS)],
    }
    path = ROOT / 'src' / 'data' / 'world-grid.json'
    path.write_text(json.dumps(out, ensure_ascii=False, separators=(',', ':')))
    print(f'[world] {COLS}x{ROWS}, {len(codes)} nước, {path.stat().st_size // 1024} KB')
    if '--print' in sys.argv:
        for r in range(0, ROWS, 4):
            print(''.join(t[r, c] for c in range(0, COLS, 4)))


if __name__ == '__main__':
    main()
