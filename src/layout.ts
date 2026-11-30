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
  /** Vùng hiển thị bản đồ: toàn màn hình, các bảng thông số nằm đè lên trên. */
  map: Rect;
  /** Phần bản đồ không bị bảng che (để đặt danh sách nước, bản đồ nhỏ, thông báo). */
  play: Rect;
  /** Vùng bảng 5 nước. */
  hud: Rect;
  /** Vùng thanh dưới (FPS, nút thử), bên trái bản đồ nhỏ. */
  footer: Rect;
  /** Bản đồ toàn châu Âu thu nhỏ, góc dưới bên phải. */
  mini: Rect;
}

const PORTRAIT: Layout = {
  name: 'portrait',
  width: 720,
  height: 1280,
  hud: { x: 0, y: 0, w: 720, h: 122 },
  map: { x: 0, y: 0, w: 720, h: 1280 },
  play: { x: 0, y: 122, w: 720, h: 1102 },
  footer: { x: 0, y: 1224, w: 562, h: 56 },
  mini: { x: 572, y: 1112, w: 140, h: 160 },
};

const LANDSCAPE: Layout = {
  name: 'landscape',
  width: 1280,
  height: 720,
  hud: { x: 0, y: 0, w: 1280, h: 122 },
  map: { x: 0, y: 0, w: 1280, h: 720 },
  play: { x: 0, y: 122, w: 1280, h: 542 },
  footer: { x: 0, y: 664, w: 1122, h: 56 },
  mini: { x: 1132, y: 552, w: 140, h: 160 },
};

/**
 * Bản dọc kéo cao theo tỉ lệ màn hình máy (ví dụ iPhone dài hơn 9:16) để bản đồ phủ kín màn hình,
 * không còn dải đen trên dưới. Màn hình 9:16 (TikTok LIVE) giữ nguyên 720x1280.
 */
export function stretchPortrait(base: Layout, screenW: number, screenH: number): Layout {
  if (screenW <= 0 || screenH <= screenW) return base;
  const height = Math.round(Math.min(1800, Math.max(base.height, (base.width * screenH) / screenW)));
  const extra = height - base.height;
  return {
    ...base,
    height,
    map: { ...base.map, h: height },
    play: { ...base.play, h: base.play.h + extra },
    footer: { ...base.footer, y: base.footer.y + extra },
    mini: { ...base.mini, y: base.mini.y + extra },
  };
}

/** Điểm (x, y) trên màn hình có nằm trên lớp bảng/nút đè lên bản đồ không. */
export function overUi(l: Layout, x: number, y: number): boolean {
  const inside = (r: Rect) => x >= r.x && x < r.x + r.w && y >= r.y && y < r.y + r.h;
  return inside(l.hud) || inside(l.footer) || inside(l.mini);
}

export function pickLayout(search = typeof location !== 'undefined' ? location.search : ''): Layout {
  const p = new URLSearchParams(search);
  if (p.get('layout') === 'landscape') return LANDSCAPE;
  if (typeof window === 'undefined') return PORTRAIT;
  return stretchPortrait(PORTRAIT, window.innerWidth, window.innerHeight);
}

export const LAYOUT = pickLayout();
