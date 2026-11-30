"""Lấy lớp phủ đất (ESA WorldCover) và độ cao (AWS Terrain Tiles) thật cho từng ô của bản đồ toàn cảnh.

Kết quả: scripts/data/overview-cover.json, được scripts/build-europe-grid.mjs dùng để đặt núi, rừng,
thảo nguyên, vùng khô theo dữ liệu thật thay cho nhiễu ngẫu nhiên.

Dùng:  python3 scripts/build_overview_cover.py
"""

import json
import math
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from geodata import WC_BARE, WC_CROP, WC_GRASS, WC_SHRUB, WC_SNOW, WC_TREE, WC_WETLAND, elevation, worldcover  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
grid = json.loads((ROOT / 'src/data/europe-grid.json').read_text())
cols, rows = grid['cols'], grid['rows']
tpd, lon_scale = grid['tilesPerDeg'], grid['lonScale']
lon0, lat1 = grid['lonMin'], grid['latMax']
lon1 = lon0 + cols / (tpd * lon_scale)
lat0 = lat1 - rows / tpd

S = 10  # mẫu mỗi cạnh ô
print(f'[cover] {cols}x{rows} ô, {cols*S}x{rows*S} mẫu WorldCover')
wc = worldcover(lon0, lat1, lon1, lat0, cols * S, rows * S).reshape(rows, S, cols, S).transpose(0, 2, 1, 3).reshape(rows, cols, S * S)


def frac(*codes):
    return np.isin(wc, codes).mean(axis=2)


land = 1 - frac(0, 80)
tree = frac(WC_TREE)
shrub_bare = frac(WC_SHRUB, WC_BARE, WC_SNOW)
grass = frac(WC_GRASS, WC_WETLAND)
crop = frac(WC_CROP)

E = 4
print('[cover] độ cao')
cc, rr = np.meshgrid((np.arange(cols * E) + 0.5) / E, (np.arange(rows * E) + 0.5) / E)
el = elevation(lon0 + cc / (tpd * lon_scale), lat1 - rr / tpd, 7).reshape(rows, E, cols, E).transpose(0, 2, 1, 3).reshape(rows, cols, E * E)
el = np.maximum(el, 0)
mean = el.mean(axis=2)
relief = el.max(axis=2) - el.min(axis=2)

lat = lat1 - (np.arange(rows)[:, None] + 0.5) / tpd + np.zeros((1, cols))
lon = lon0 + (np.arange(cols)[None, :] + 0.5) / (tpd * lon_scale) + np.zeros((rows, 1))

cover = np.full((rows, cols), 'p')
on_land = land > 0.2
landfrac = np.maximum(land, 1e-6)
t = tree / landfrac
sb = shrub_bare / landfrac
g = grass / landfrac
mountain = (mean > 1000) | ((mean > 550) & (relief > 450)) | ((mean > 350) & (relief > 700))
cover[(t > 0.42)] = 'f'
cover[(sb > 0.4) | ((g > 0.45) & (lat < 44))] = 'd'
# Thảo nguyên: đồng cỏ, đồng ruộng thoáng ở bồn địa Pannonia và thảo nguyên Pontic (phía nam Ukraina, Romania).
cr = crop / landfrac
cover[(g + sb + cr > 0.6) & (t < 0.2) & (lat < 48.3) & (lon > 19) & (cover == 'p')] = 's'
cover[mountain] = 'm'
cover[~on_land] = '.'

dens = np.clip(np.round(t * 9), 0, 9).astype(int)
out = {
    'source': 'ESA WorldCover 2021 v200 (CC BY 4.0); AWS Terrain Tiles (SRTM, GMTED, ETOPO1)',
    'generatedBy': 'scripts/build_overview_cover.py',
    'cols': cols,
    'rows': rows,
    'legend': {'p': 'đồng bằng', 'f': 'rừng', 'm': 'núi', 'd': 'khô', 's': 'thảo nguyên', '.': 'nước'},
    'cover': [''.join(r) for r in cover],
    'trees': [''.join(str(v) for v in r) for r in dens],
    'elev': [[int(v) for v in r] for r in np.round(mean / 10)],
}
(ROOT / 'scripts/data').mkdir(exist_ok=True)
(ROOT / 'scripts/data/overview-cover.json').write_text(json.dumps(out, ensure_ascii=False))
for ch in 'pfmds.':
    print(ch, int((cover == ch).sum()))
