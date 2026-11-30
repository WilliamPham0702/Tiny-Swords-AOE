"""Lấy mẫu dữ liệu địa lý thật cho các script dựng bản đồ.

- Lớp phủ đất: ESA WorldCover 2021 v200, độ phân giải 10 m (CC BY 4.0),
  https://esa-worldcover.org. Đọc từ COG trên AWS bằng rasterio (dùng lớp ảnh thu nhỏ có sẵn).
- Độ cao: AWS Terrain Tiles (định dạng terrarium), https://registry.opendata.aws/terrain-tiles/
  (gồm SRTM, GMTED, ETOPO1; xem ghi công trong README).

Cần: pip install rasterio numpy pillow
"""

from __future__ import annotations

import io
import math
import os
import urllib.request
from pathlib import Path

import numpy as np
from PIL import Image

CACHE = Path(os.environ.get('GEO_CACHE', '/tmp/claude-0/geocache'))
CACHE.mkdir(parents=True, exist_ok=True)

WC_URL = 'https://esa-worldcover.s3.eu-central-1.amazonaws.com/v200/2021/map/ESA_WorldCover_10m_2021_v200_{name}_Map.tif'
TERRARIUM_URL = 'https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{x}/{y}.png'

# Mã lớp phủ WorldCover.
WC_TREE, WC_SHRUB, WC_GRASS, WC_CROP, WC_BUILT, WC_BARE, WC_SNOW, WC_WATER, WC_WETLAND, WC_MANGROVE, WC_MOSS = (
    10, 20, 30, 40, 50, 60, 70, 80, 90, 95, 100)


def _wc_name(lat0: int, lon0: int) -> str:
    ns = 'N' if lat0 >= 0 else 'S'
    ew = 'E' if lon0 >= 0 else 'W'
    return f'{ns}{abs(lat0):02d}{ew}{abs(lon0):03d}'


def worldcover(lon0: float, lat1: float, lon1: float, lat0: float, nx: int, ny: int) -> np.ndarray:
    """Lưới (ny, nx) mã lớp phủ trong khung [lon0, lon1] x [lat0, lat1], hàng 0 ở phía bắc. 0 = không có dữ liệu (biển)."""
    import rasterio
    from rasterio.windows import from_bounds

    key = CACHE / f'wc_{lon0:.4f}_{lat1:.4f}_{lon1:.4f}_{lat0:.4f}_{nx}_{ny}.npy'
    if key.exists():
        return np.load(key)
    out = np.zeros((ny, nx), dtype=np.uint8)
    dx = (lon1 - lon0) / nx
    dy = (lat1 - lat0) / ny
    for tlat in range(math.floor(lat0 / 3) * 3, math.ceil(lat1 / 3) * 3, 3):
        for tlon in range(math.floor(lon0 / 3) * 3, math.ceil(lon1 / 3) * 3, 3):
            # Phần lưới đích nằm trong ô 3x3 độ này.
            c0 = max(0, math.ceil((tlon - lon0) / dx - 0.5))
            c1 = min(nx, math.ceil((tlon + 3 - lon0) / dx - 0.5))
            r0 = max(0, math.ceil((lat1 - (tlat + 3)) / dy - 0.5))
            r1 = min(ny, math.ceil((lat1 - tlat) / dy - 0.5))
            if c1 <= c0 or r1 <= r0:
                continue
            url = '/vsicurl/' + WC_URL.format(name=_wc_name(tlat, tlon))
            try:
                with rasterio.Env(GDAL_DISABLE_READDIR_ON_OPEN='EMPTY_DIR', CPL_VSIL_CURL_ALLOWED_EXTENSIONS='.tif'):
                    with rasterio.open(url) as src:
                        win = from_bounds(lon0 + c0 * dx, lat1 - r1 * dy, lon0 + c1 * dx, lat1 - r0 * dy, src.transform)
                        data = src.read(1, window=win, out_shape=(r1 - r0, c1 - c0), boundless=True, fill_value=0)
                        out[r0:r1, c0:c1] = data
            except Exception as e:  # ô toàn biển không có file
                if 'No such file' not in str(e) and '404' not in str(e) and 'not recognized' not in str(e):
                    print('[worldcover]', _wc_name(tlat, tlon), e)
    np.save(key, out)
    return out


def _tile_xy(lon: float, lat: float, z: int) -> tuple[float, float]:
    n = 2 ** z
    x = (lon + 180) / 360 * n
    lr = math.radians(lat)
    y = (1 - math.log(math.tan(lr) + 1 / math.cos(lr)) / math.pi) / 2 * n
    return x, y


_tiles: dict[tuple[int, int, int], np.ndarray] = {}


def _terrarium(z: int, x: int, y: int) -> np.ndarray:
    k = (z, x, y)
    if k in _tiles:
        return _tiles[k]
    path = CACHE / f'terrarium_{z}_{x}_{y}.png'
    if not path.exists():
        with urllib.request.urlopen(TERRARIUM_URL.format(z=z, x=x, y=y), timeout=60) as res:
            path.write_bytes(res.read())
    rgb = np.asarray(Image.open(io.BytesIO(path.read_bytes())).convert('RGB'), dtype=np.float32)
    elev = rgb[..., 0] * 256 + rgb[..., 1] + rgb[..., 2] / 256 - 32768
    _tiles[k] = elev
    return elev


def elevation(lons: np.ndarray, lats: np.ndarray, z: int) -> np.ndarray:
    """Độ cao (m) tại từng điểm (mảng cùng kích thước)."""
    out = np.zeros(lons.shape, dtype=np.float32)
    flat_lon = lons.ravel()
    flat_lat = lats.ravel()
    res = out.ravel()
    for i in range(flat_lon.size):
        x, y = _tile_xy(float(flat_lon[i]), float(flat_lat[i]), z)
        tile = _terrarium(z, int(x), int(y))
        px = min(255, int((x - int(x)) * 256))
        py = min(255, int((y - int(y)) * 256))
        res[i] = tile[py, px]
    return res.reshape(lons.shape)
