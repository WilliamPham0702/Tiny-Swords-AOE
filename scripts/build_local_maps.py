"""Dựng bản đồ riêng (phóng to) cho từng nước chơi được: một vùng lãnh thổ thật quanh thủ đô,
vừa một màn hình điện thoại, đủ chỗ đặt nhà chính, công trình và tài nguyên.

Dữ liệu thật:
- Biên giới, sông, hồ: Natural Earth 1:10m (public domain).
- Rừng, cỏ, cây bụi, đất trống, mặt nước: ESA WorldCover 2021 v200, 10 m (CC BY 4.0).
- Độ cao (núi, đồi): AWS Terrain Tiles (SRTM, GMTED, ETOPO1).

Kết quả: src/data/local-maps.json (được commit, game không cần mạng lúc chạy).

Dùng:  python3 scripts/build_local_maps.py [--only FRA,DEU] [--print]
"""

from __future__ import annotations

import json
import math
import re
import sys
import urllib.request
from collections import deque
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from geodata import CACHE, WC_BARE, WC_BUILT, WC_GRASS, WC_SHRUB, WC_SNOW, WC_TREE, WC_WETLAND, elevation, worldcover  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
NE_BASE = 'https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson'

# ---- Kích thước bản đồ riêng ----
COLS = 24
ROWS = 32
#: Độ vĩ mỗi ô (khoảng 5 km). 32 ô dọc là khoảng 160 km.
DLAT = 0.045
#: Được dời khung tối đa bấy nhiêu ô để lấy nhiều đất của nước mình hơn.
SHIFT_X = 8
SHIFT_Y = 10
#: Thủ đô cách mép khung ít nhất bấy nhiêu ô.
EDGE = 6
#: Mẫu lớp phủ mỗi cạnh ô, mẫu độ cao mỗi cạnh ô, mức zoom độ cao.
S = 8
E = 3
ELEV_Z = 10
#: Bán kính (ô) quanh thủ đô được dọn trống để xây thành.
TOWN_RADIUS = 3
MAX_BRIDGE = 4

EUROPE = set(
    ('PRT ESP AND FRA MCO BEL NLD LUX GBR IRL IMN JEY GGY NOR SWE FIN DNK ALD DEU POL CZE AUT CHE LIE SVK HUN '
     'RUS BLR UKR LTU LVA EST MDA ITA SMR VAT MLT SVN HRV BIH SRB KOS MNE ALB MKD GRC BGR ROU TUR').split())


def load_ne(name: str) -> dict:
    path = CACHE.parent / 'ne' / f'{name}.geojson'
    if not path.exists():
        path.parent.mkdir(parents=True, exist_ok=True)
        print('[ne] tải', name)
        with urllib.request.urlopen(f'{NE_BASE}/{name}.geojson', timeout=120) as res:
            path.write_bytes(res.read())
    return json.loads(path.read_text())


def playable() -> list[dict]:
    src = (ROOT / 'src/map/europe.ts').read_text()
    out = []
    for m in re.finditer(r"code: '(\w+)', name: '([^']+)', capital: \[([-\d.]+), ([-\d.]+)\]", src):
        out.append({'code': m[1], 'name': m[2], 'lon': float(m[3]), 'lat': float(m[4])})
    return out


def bbox_of(coords) -> tuple[float, float, float, float]:
    xs, ys = [], []

    def walk(c):
        if not c:
            return
        if isinstance(c[0], (int, float)):
            xs.append(c[0])
            ys.append(c[1])
        else:
            for k in c:
                walk(k)

    walk(coords)
    if not xs:
        return (1e9, 1e9, 1e9, 1e9)
    return min(xs), min(ys), max(xs), max(ys)


def rasterize(features, lon0, lat1, dlon, dlat, w, h, all_touched=False):
    from rasterio.features import rasterize as rz
    from rasterio.transform import from_origin

    shapes = [(g, v) for g, v in features]
    if not shapes:
        return np.zeros((h, w), dtype=np.int32)
    return rz(shapes, out_shape=(h, w), transform=from_origin(lon0, lat1, dlon, dlat), fill=0, all_touched=all_touched, dtype='int32')


# Tỉ lệ tối đa trên đất liền (PLAN mục 7): ít nhất 80% là đất bằng để xây thành, đặt quân;
# còn lại là rừng (gỗ), núi (đá, vàng) và sông hồ. Dữ liệu thật quyết định chỗ đặt, ngân sách quyết định số lượng.
FOREST_SHARE = 0.075
MOUNTAIN_SHARE = 0.04
WATER_SHARE = 0.05


def _components(mask: np.ndarray) -> list[list[tuple[int, int]]]:
    seen = np.zeros(mask.shape, dtype=bool)
    out = []
    for r0, c0 in zip(*np.nonzero(mask)):
        if seen[r0, c0]:
            continue
        comp = []
        q = deque([(r0, c0)])
        seen[r0, c0] = True
        while q:
            r, c = q.popleft()
            comp.append((r, c))
            for dr, dc in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                n = (r + dr, c + dc)
                if 0 <= n[0] < mask.shape[0] and 0 <= n[1] < mask.shape[1] and mask[n] and not seen[n]:
                    seen[n] = True
                    q.append(n)
        out.append(comp)
    return out


# Màn hình mặc định quanh thành (camera rộng 13 ô, cao khoảng 23 ô, tâm ở ô ngay dưới thành).
# Lõi: phần giữa màn hình không bị bảng che, để trống làm đất xây. Viền: phần còn lại của màn hình,
# ưu tiên đặt rừng, núi làm tiểu cảnh.
CORE = (-5, 5, -6, 8)  # cột trái, phải, hàng trên, dưới (tính từ ô thành)
VIEW = (-7, 7, -10, 12)


def screen_masks(cap: tuple[int, int]) -> tuple[np.ndarray, np.ndarray]:
    cc, cr = cap
    core = np.zeros((ROWS, COLS), dtype=bool)
    view = np.zeros((ROWS, COLS), dtype=bool)
    core[max(0, cr + CORE[2]):cr + CORE[3] + 1, max(0, cc + CORE[0]):cc + CORE[1] + 1] = True
    view[max(0, cr + VIEW[2]):cr + VIEW[3] + 1, max(0, cc + VIEW[0]):cc + VIEW[1] + 1] = True
    return core, view & ~core


def rebalance(terrain: np.ndarray, nation: np.ndarray, tree: np.ndarray, height: np.ndarray, cap: tuple[int, int]) -> None:
    """Giới hạn rừng, núi, sông hồ theo ngân sách; phần dư thành đồng bằng. Tính riêng đất nước mình và đất láng giềng.
    Lõi màn hình mặc định để trống; rừng, núi ưu tiên nằm ở viền màn hình."""
    core, frame = screen_masks(cap)
    terrain[core & np.isin(terrain, ['f', 'm'])] = 'p'
    # Sông, hồ chạy qua lõi màn hình thì bỏ cả dòng (sông hồ chỉ làm cảnh ở viền).
    for comp in _components(np.isin(terrain, ['l', 'r'])):
        if any(core[rc] for rc in comp):
            for rc in comp:
                terrain[rc] = 'p'
    hmax = max(float(height.max()), 1.0)
    scores = {'m': height / hmax + 0.6 * frame, 'f': tree + 0.6 * frame}
    for group in (nation == 1, nation == 2):
        n = int(group.sum())
        if n == 0:
            continue
        # Sông hồ: giữ các vùng nước lớn nhất, lấp các vùng nhỏ.
        water = group & np.isin(terrain, ['l', 'r'])
        kept = 0
        for comp in sorted(_components(water), key=len, reverse=True):
            if kept + len(comp) <= WATER_SHARE * n or kept == 0 and len(comp) <= 2 * WATER_SHARE * n:
                kept += len(comp)
                continue
            for rc in comp:
                terrain[rc] = 'p'
        # Núi: giữ những ô cao, dốc nhất.
        for kind, share in (('m', MOUNTAIN_SHARE), ('f', FOREST_SHARE)):
            score = scores[kind]
            cells = group & (terrain == kind)
            idx = np.argwhere(cells)
            if len(idx) <= share * n:
                continue
            order = np.argsort(-score[cells])
            for k in order[int(share * n):]:
                r, c = idx[k]
                terrain[r, c] = 'p'

# 2,5D: vùng cao hơn (theo độ cao thật) thành cao nguyên có vách đá phía nam, lên xuống bằng bậc thang.
HIGH_SHARE = 0.22
MIN_PLATEAU = 8


def heights(terrain: np.ndarray, nation: np.ndarray, elev: np.ndarray, cap: tuple[int, int], bridges: dict) -> np.ndarray:
    """Lưới ký tự: '0' đất thấp, '1' cao nguyên, 'c' vách đá (ô thấp ngay dưới mép cao nguyên), 's' bậc thang."""
    rows, cols = terrain.shape
    land = (nation > 0) & (nation < 3) & ~np.isin(terrain, ['l', 'r', '.', 'x'])
    # Làm mượt độ cao để cao nguyên thành khối liền.
    pad = np.pad(elev, 1, mode='edge')
    smooth = sum(pad[1 + dr:1 + dr + rows, 1 + dc:1 + dc + cols] for dr in (-1, 0, 1) for dc in (-1, 0, 1)) / 9
    cut = np.quantile(smooth[land], 1 - HIGH_SHARE) if land.any() else 0
    high = land & (smooth >= cut)
    # Chừa một dải đất thấp dọc sông hồ để đường đi không bị cao nguyên chặn.
    wet = np.isin(terrain, ['l', 'r'])
    near = wet.copy()
    near[1:] |= wet[:-1]; near[:-1] |= wet[1:]; near[:, 1:] |= wet[:, :-1]; near[:, :-1] |= wet[:, 1:]
    near2 = near.copy()
    near2[1:] |= near[:-1]; near2[:-1] |= near[1:]; near2[:, 1:] |= near[:, :-1]; near2[:, :-1] |= near[:, 1:]
    high &= ~near2
    # Khu thành chính và hai đầu cầu luôn ở đất thấp.
    cc, cr = cap
    high[max(0, cr + CORE[2] - 1):cr + CORE[3] + 2, max(0, cc + CORE[0] - 1):cc + CORE[1] + 2] = False
    for (c, r) in bridges:
        high[max(0, r - 1):r + 2, max(0, c - 1):c + 2] = False
    # Hàng dưới cùng cần chỗ cho vách đá; ô cao phải có đất thấp đi được bên dưới vách.
    for _ in range(3):
        # Bỏ ô cao lẻ loi (ít hơn 2 ô cao kề bên) để mép cao nguyên gọn.
        n = np.zeros_like(high, dtype=int)
        n[1:] += high[:-1]; n[:-1] += high[1:]; n[:, 1:] += high[:, :-1]; n[:, :-1] += high[:, 1:]
        high &= n >= 2
        high[rows - 1] = False
    out = np.full((rows, cols), '0')
    for comp in _components(high):
        if len(comp) < MIN_PLATEAU:
            continue
        for rc in comp:
            out[rc] = '1'
    # Vách đá dưới mép nam.
    for r in range(1, rows):
        for c in range(cols):
            if out[r - 1, c] == '1' and out[r, c] != '1':
                out[r, c] = 'c'
    # Bậc thang: mỗi cao nguyên 1-2 chỗ, giữa đoạn vách dài nhất có đất thấp bên dưới.
    for comp in _components(out == '1'):
        cand = []
        for r, c in comp:
            if r + 2 < rows and out[r + 1, c] == 'c' and land[r + 1, c] and land[r + 2, c] and out[r + 2, c] == '0':
                cand.append((r + 1, c))
        if not cand:
            for rc in comp:
                out[rc] = '0'
            continue
        cand.sort(key=lambda rc: (rc[0], rc[1]))
        picks = [cand[len(cand) // 2]]
        if len(comp) > 40 and len(cand) > 4:
            picks.append(cand[0] if abs(cand[0][1] - picks[0][1]) > 3 else cand[-1])
        for rc in picks:
            out[rc] = 's'
    _clean_cliffs(out)

    # Nối mọi vùng về thành chính: thêm bậc thang ở vách nối hai vùng, không được thì san phẳng cao nguyên.
    walk0 = land.copy()
    for (c, r) in bridges:
        walk0[r, c] = True

    def reach():
        lvl = lambda r, c: 1 if out[r, c] == '1' else 0  # noqa: E731
        ok = lambda r, c: walk0[r, c] and out[r, c] != 'c'  # noqa: E731
        seen = np.zeros((rows, cols), dtype=bool)
        q = deque([(cr, cc)])
        seen[cr, cc] = True
        while q:
            r, c = q.popleft()
            for dr, dc in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                r2, c2 = r + dr, c + dc
                if not (0 <= r2 < rows and 0 <= c2 < cols) or seen[r2, c2] or not ok(r2, c2):
                    continue
                if lvl(r, c) != lvl(r2, c2):
                    lo, hi = (r, r2) if r > r2 else (r2, r)
                    if dc or out[lo, c] != 's' or out[hi, c] != '1':
                        continue
                seen[r2, c2] = True
                q.append((r2, c2))
        return seen

    for _ in range(30):
        seen = reach()
        # Vách có một bên đã tới, bên kia chưa: làm bậc thang.
        fixed = False
        for r in range(1, rows - 1):
            for c in range(cols):
                if out[r, c] == 'c' and walk0[r, c] and walk0[r + 1, c] and out[r + 1, c] == '0' and seen[r - 1, c] != seen[r + 1, c]:
                    out[r, c] = 's'
                    fixed = True
                    break
            if fixed:
                break
        if fixed:
            continue
        # Cao nguyên chưa tới được: san phẳng.
        lost = [comp for comp in _components(out == '1') if not seen[comp[0]]]
        if not lost:
            break
        for rc in max(lost, key=len):
            out[rc] = '0'
        _clean_cliffs(out)
    return out


def _clean_cliffs(out: np.ndarray) -> None:
    """Bỏ vách đá, bậc thang không còn cao nguyên phía trên."""
    rows, cols = out.shape
    for r in range(rows):
        for c in range(cols):
            if out[r, c] in 'cs' and (r == 0 or out[r - 1, c] != '1'):
                out[r, c] = '0'


def build(country: dict, ne: dict) -> dict:
    code = country['code']
    dlon = DLAT / math.cos(math.radians(country['lat']))
    W, H = COLS + 2 * SHIFT_X, ROWS + 2 * SHIFT_Y
    big_lon0 = country['lon'] - W / 2 * dlon
    big_lat1 = country['lat'] + H / 2 * DLAT
    win = (big_lon0, big_lat1 - H * DLAT, big_lon0 + W * dlon, big_lat1)

    def touches(bb):
        return not (bb[2] < win[0] or bb[0] > win[2] or bb[3] < win[1] or bb[1] > win[3])

    # Nước: 1 = nước mình, 2 = nước châu Âu khác, 3 = đất ngoài châu Âu.
    feats = []
    for f in ne['countries']['features']:
        if not f['geometry'] or not touches(bbox_of(f['geometry']['coordinates'])):
            continue
        c = f['properties']['ADM0_A3']
        feats.append((f['geometry'], 1 if c == code else 2 if c in EUROPE else 3))
    nation_big = rasterize(feats, big_lon0, big_lat1, dlon, DLAT, W, H)

    # Chọn khung: nhiều đất nước mình nhất, thủ đô không sát mép.
    cap_c, cap_r = W // 2, H // 2
    own = (nation_big == 1).astype(int)
    best = None
    for oy in range(0, 2 * SHIFT_Y + 1):
        for ox in range(0, 2 * SHIFT_X + 1):
            cc, cr = cap_c - ox, cap_r - oy
            if not (EDGE <= cc < COLS - EDGE and EDGE <= cr < ROWS - EDGE):
                continue
            score = own[oy:oy + ROWS, ox:ox + COLS].sum() - 0.5 * ((ox - SHIFT_X) ** 2 + (oy - SHIFT_Y) ** 2) ** 0.5
            if best is None or score > best[0]:
                best = (score, ox, oy)
    _, ox, oy = best
    lon0 = big_lon0 + ox * dlon
    lat1 = big_lat1 - oy * DLAT
    lon1 = lon0 + COLS * dlon
    lat0 = lat1 - ROWS * DLAT
    nation = nation_big[oy:oy + ROWS, ox:ox + COLS]

    # Lớp phủ đất và độ cao thật.
    wc = worldcover(lon0, lat1, lon1, lat0, COLS * S, ROWS * S)
    wc = wc.reshape(ROWS, S, COLS, S).transpose(0, 2, 1, 3).reshape(ROWS, COLS, S * S)

    def frac(*codes):
        return np.isin(wc, codes).mean(axis=2)

    water = frac(0, 80)
    land = np.maximum(1 - water, 1e-6)
    tree = frac(WC_TREE) / land
    shrub = frac(WC_SHRUB) / land
    bare = frac(WC_BARE, WC_SNOW) / land
    grass = frac(WC_GRASS, WC_WETLAND) / land
    built = frac(WC_BUILT) / land

    cc, rr = np.meshgrid((np.arange(COLS * E) + 0.5) / E, (np.arange(ROWS * E) + 0.5) / E)
    el = elevation(lon0 + cc * dlon, lat1 - rr * DLAT, ELEV_Z)
    el = np.maximum(el, 0).reshape(ROWS, E, COLS, E).transpose(0, 2, 1, 3).reshape(ROWS, COLS, E * E)
    mean = el.mean(axis=2)
    relief = el.max(axis=2) - el.min(axis=2)

    # Hồ (Natural Earth) và sông.
    lake_feats = []
    for name in ('lakes', 'lakes_europe'):
        for f in ne[name]['features']:
            if f['geometry'] and touches(bbox_of(f['geometry']['coordinates'])):
                lake_feats.append((f['geometry'], 1))
    lakes = rasterize(lake_feats, lon0, lat1, dlon, DLAT, COLS, ROWS) > 0

    river = np.zeros((ROWS, COLS), dtype=bool)

    def mark(c, r):
        if 0 <= c < COLS and 0 <= r < ROWS:
            river[r, c] = True

    for name, max_rank in (('rivers', 9),):
        for f in ne[name]['features']:
            g = f['geometry']
            if not g or (f['properties'].get('scalerank') or 10) > max_rank:
                continue
            if not touches(bbox_of(g['coordinates'])):
                continue
            lines = [g['coordinates']] if g['type'] == 'LineString' else g['coordinates']
            for line in lines:
                prev = None
                for lon, lat in line:
                    p = (math.floor((lon - lon0) / dlon), math.floor((lat1 - lat) / DLAT))
                    if prev:
                        c, r = prev
                        guard = 0
                        while (c, r) != p and guard < 400:
                            mark(c, r)
                            dx, dy = p[0] - c, p[1] - r
                            if abs(dx) >= abs(dy):
                                c += (dx > 0) - (dx < 0)
                            else:
                                r += (dy > 0) - (dy < 0)
                            guard += 1
                        mark(*p)
                    prev = p

    # Phân loại ô.
    lat_c = (lat0 + lat1) / 2
    lon_c = (lon0 + lon1) / 2
    terrain = np.full((ROWS, COLS), 'p')
    # Núi: vùng cao hoặc dốc thật (cao nguyên bằng phẳng như Madrid không tính là núi).
    mountain = (mean > 1100) | ((mean > 600) & (relief > 450)) | (relief > 650)
    terrain[tree > 0.45] = 'f'
    terrain[(bare + shrub > 0.45) | ((grass > 0.5) & (lat_c < 44))] = 'd'
    crop = frac(40) / land
    # Thảo nguyên: bồn địa Pannonia, thảo nguyên Pontic (giống bản đồ toàn cảnh).
    terrain[(grass + shrub + crop > 0.6) & (tree < 0.2) & (lat_c < 48.3) & (lon_c > 19) & (terrain == 'p')] = 's'
    terrain[mountain] = 'm'
    is_land = nation > 0
    inland_water = is_land & ((water > 0.55) | lakes)
    terrain[inland_water] = 'l'
    terrain[is_land & river & ~inland_water] = 'r'
    terrain[~is_land] = '.'
    terrain[nation == 3] = 'x'

    # Ô thủ đô: gần thủ đô thật, quanh đó nhiều đất bằng để xây thành.
    def buildable(c, r):
        return 0 <= c < COLS and 0 <= r < ROWS and nation[r, c] == 1 and terrain[r, c] in 'pfds'

    target_c = (country['lon'] - lon0) / dlon
    target_r = (lat1 - country['lat']) / DLAT
    best = None
    for r in range(-VIEW[2], ROWS - VIEW[3]):
        for c in range(-VIEW[0], COLS - VIEW[1]):
            if not buildable(c, r):
                continue
            # Lõi màn hình mặc định càng ít nước, đất nước khác càng tốt.
            core, _ = screen_masks((c, r))
            bad = int((core & ((nation != 1) | np.isin(terrain, ['l', 'r', '.', 'x']))).sum())
            score = 0.5 * ((c + 0.5 - target_c) ** 2 + (r + 0.5 - target_r) ** 2) + 8 * bad
            if best is None or score < best[0]:
                best = (score, c, r)
    _, cap_col, cap_row = best
    rebalance(terrain, nation, tree, mean + relief, (cap_col, cap_row))

    # Dọn rừng quanh thành để có chỗ xây nhà, công trình.
    for r in range(cap_row - TOWN_RADIUS, cap_row + TOWN_RADIUS + 2):
        for c in range(cap_col - TOWN_RADIUS - 1, cap_col + TOWN_RADIUS + 2):
            if buildable(c, r) and terrain[r, c] == 'f':
                terrain[r, c] = 'p'
                tree[r, c] = min(tree[r, c], 0.1)

    # Cầu: nối mọi vùng đất của nước mình về thành chính.
    def solid(c, r):
        return 0 <= c < COLS and 0 <= r < ROWS and nation[r, c] == 1 and terrain[r, c] not in 'lr.x'  # noqa: E501

    bridges: dict[tuple[int, int], str] = {}

    def walk(c, r):
        return solid(c, r) or (c, r) in bridges

    for _ in range(40):
        seen = np.zeros((ROWS, COLS), dtype=bool)
        q = deque([(cap_col, cap_row)])
        seen[cap_row, cap_col] = True
        while q:
            c, r = q.popleft()
            for dc, dr in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                n = (c + dc, r + dr)
                if 0 <= n[0] < COLS and 0 <= n[1] < ROWS and not seen[n[1], n[0]] and walk(*n):
                    seen[n[1], n[0]] = True
                    q.append(n)
        best = None
        for r in range(ROWS):
            for c in range(COLS):
                if not seen[r, c] or not solid(c, r):
                    continue
                for dc, dr, d in ((1, 0, 'h'), (-1, 0, 'h'), (0, 1, 'v'), (0, -1, 'v')):
                    path = []
                    x, y = c + dc, r + dr
                    while 0 <= x < COLS and 0 <= y < ROWS and len(path) <= MAX_BRIDGE:
                        if solid(x, y):
                            if not seen[y, x] and path and (best is None or len(path) < len(best[0])):
                                best = (path, d)
                            break
                        # Bắc cầu qua sông, hồ của nước mình, hoặc qua eo biển hẹp ra đảo.
                        if terrain[y, x] not in 'lr.' or nation[y, x] not in (0, 1):
                            break
                        path.append((x, y))
                        x += dc
                        y += dr
        if not best:
            break
        for p in best[0]:
            bridges[p] = best[1]

    height = heights(terrain, nation, mean, (cap_col, cap_row), bridges)

    # Vách đá cũng không xây được: nếu đất bằng còn dưới 81% thì bớt rừng thưa nhất.
    own_land = (nation == 1) & (terrain != '.')
    flat = own_land & np.isin(terrain, ['p', 'd', 's']) & ~np.isin(height, ['c', 's'])
    need = int(np.ceil(0.81 * own_land.sum())) - int(flat.sum())
    if need > 0:
        cand = np.argwhere(own_land & (terrain == 'f') & ~np.isin(height, ['c', 's']))
        for r, c in sorted(map(tuple, cand), key=lambda rc: tree[rc])[:need]:
            terrain[r, c] = 'p'

    own_chars = {0: '.', 1: 'o', 2: 'n', 3: 'x'}
    return {
        'code': code,
        'lon0': round(lon0, 4),
        'lat1': round(lat1, 4),
        'dlon': round(dlon, 6),
        'dlat': DLAT,
        'cols': COLS,
        'rows': ROWS,
        'capital': [cap_col, cap_row],
        'owner': [''.join(own_chars[int(v)] for v in row) for row in nation],
        'terrain': [''.join(row) for row in terrain],
        'trees': [''.join(str(int(v)) for v in row) for row in np.clip(np.round(np.where(terrain == 'f', np.maximum(tree, 0.5), 0) * 9), 0, 9)],
        'bushes': [''.join(str(int(v)) for v in row) for row in np.clip(np.round((shrub + grass * 0.3) * 9), 0, 9)],
        'built': [''.join(str(int(v)) for v in row) for row in np.clip(np.round(built * 9), 0, 9)],
        'bridges': [[c, r, d] for (c, r), d in sorted(bridges.items())],
        'height': [''.join(row) for row in height],
    }


def main():
    only = None
    for a in sys.argv[1:]:
        if a.startswith('--only'):
            only = set(a.split('=', 1)[1].split(','))
    ne = {
        'countries': load_ne('ne_10m_admin_0_countries'),
        'lakes': load_ne('ne_10m_lakes'),
        'lakes_europe': load_ne('ne_10m_lakes_europe'),
        'rivers': load_ne('ne_10m_rivers_lake_centerlines'),
        'rivers_europe': load_ne('ne_10m_rivers_europe'),
    }
    out_path = ROOT / 'src/data/local-maps.json'
    data = json.loads(out_path.read_text()) if out_path.exists() and only else {'maps': {}}
    data.update({
        'source': 'Natural Earth 1:10m (public domain); ESA WorldCover 2021 v200 (CC BY 4.0); AWS Terrain Tiles (SRTM, GMTED, ETOPO1)',
        'generatedBy': 'scripts/build_local_maps.py',
        'legend': {'p': 'đồng bằng', 'f': 'rừng', 'm': 'núi', 'd': 'khô', 's': 'thảo nguyên', 'l': 'hồ', 'r': 'sông', '.': 'biển', 'x': 'đất ngoài châu Âu'},
    })
    for c in playable():
        if only and c['code'] not in only:
            continue
        m = build(c, ne)
        data['maps'][c['code']] = m
        counts = {ch: sum(row.count(ch) for row in m['terrain']) for ch in 'pfmdslr.x'}
        own = sum(row.count('o') for row in m['owner'])
        print(f"[local] {c['code']} {c['name']}: đất nước mình {own}/{COLS*ROWS}, {counts}, cầu {len(m['bridges'])}")
        if '--print' in sys.argv:
            for t, o in zip(m['terrain'], m['owner']):
                print('   ', ''.join(ch if oc == 'o' else ch.upper() if ch.isalpha() else ch for ch, oc in zip(t, o)))
    out_path.write_text(json.dumps(data, ensure_ascii=False, separators=(',', ':')))


if __name__ == '__main__':
    main()
