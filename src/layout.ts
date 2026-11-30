// Bố cục màn hình. Mặc định dọc 9:16 (khung TikTok LIVE).
// Thêm ?layout=landscape vào URL để xem bản ngang 16:9.

export interface Rect {
  x: number;
  y: number;
  w: number;
  h: number;
}

export interface Layout {
  name: 'portrait' | 'landscape';
  width: number;
  height: number;
  /** Vùng hiển thị bản đồ. */
  map: Rect;
  /** Vùng bảng 5 nước. */
  hud: Rect;
  /** Vùng thanh dưới (FPS, nút thử). */
  footer: Rect;
}

const PORTRAIT: Layout = {
  name: 'portrait',
  width: 720,
  height: 1280,
  hud: { x: 0, y: 0, w: 720, h: 190 },
  map: { x: 0, y: 190, w: 720, h: 940 },
  footer: { x: 0, y: 1130, w: 720, h: 150 },
};

const LANDSCAPE: Layout = {
  name: 'landscape',
  width: 1280,
  height: 720,
  hud: { x: 0, y: 0, w: 1280, h: 170 },
  map: { x: 0, y: 170, w: 1280, h: 420 },
  footer: { x: 0, y: 590, w: 1280, h: 130 },
};

export function pickLayout(search = typeof location !== 'undefined' ? location.search : ''): Layout {
  const p = new URLSearchParams(search);
  return p.get('layout') === 'landscape' ? LANDSCAPE : PORTRAIT;
}

export const LAYOUT = pickLayout();
