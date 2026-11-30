// Camera tự động khi live (PLAN mục 3): bám nước của người xem, thỉnh thoảng lướt sang
// các nước còn lại rồi quay về. Không phụ thuộc Phaser để kiểm thử được.

import type { MatchFlow } from './flow';

export type CameraTarget = { kind: 'country'; code: string } | { kind: 'battle' } | { kind: 'overview' };

/** Mỗi bấy nhiêu giây (thật) thì lướt sang một nước khác. */
export const VISIT_EVERY = 30;
/** Ở lại nước được ghé bấy nhiêu giây. */
export const VISIT_FOR = 6;
/** Khi một lượt đánh bắt đầu, cho xem quân xuất phát bấy nhiêu giây. */
export const BATTLE_INTRO = 6;
/** Người xem tự kéo hoặc chạm thẻ: camera tự động nghỉ bấy nhiêu giây. */
export const MANUAL_HOLD = 12;

export class CameraDirector {
  private clock = 0;
  private nextVisit = VISIT_EVERY;
  private visit: { code: string; until: number } | null = null;
  private visitIndex = 0;
  private battleIntroUntil = -1;
  private manual: { target: CameraTarget | null; until: number } | null = null;

  /** Người xem tự điều khiển (target null = kéo tay, giữ nguyên chỗ đang xem). */
  takeManual(target: CameraTarget | null): void {
    this.manual = { target, until: this.clock + MANUAL_HOLD };
  }

  /** Gọi khi một lượt đánh mới bắt đầu. */
  onBattle(): void {
    this.battleIntroUntil = this.clock + BATTLE_INTRO;
  }

  /** Trả về chỗ camera nên nhìn; null = để yên (đang điều khiển tay). */
  update(realSeconds: number, flow: MatchFlow): CameraTarget | null {
    this.clock += realSeconds;
    if (this.manual) {
      if (this.clock < this.manual.until) return this.manual.target;
      this.manual = null;
    }
    const viewer = flow.setup.viewer;
    if (flow.phase === 'over') return flow.winner ? { kind: 'country', code: flow.winner } : { kind: 'overview' };

    const b = flow.battle;
    if (b) {
      if (!flow.viewerAlive || b.attacker === viewer || b.defender === viewer) return { kind: 'battle' };
      if (this.clock < this.battleIntroUntil) return { kind: 'battle' };
    } else if (!flow.viewerAlive) {
      return { kind: 'overview' };
    }

    // Bám nước chính, định kỳ ghé nước khác (hoặc ghé trận đang đánh).
    if (this.visit && this.clock >= this.visit.until) this.visit = null;
    if (!this.visit && this.clock >= this.nextVisit) {
      const others = flow.alive.filter((c) => c !== viewer);
      if (b) this.visit = { code: '@battle', until: this.clock + VISIT_FOR };
      else if (others.length) {
        const code = others[this.visitIndex++ % others.length];
        this.visit = { code, until: this.clock + VISIT_FOR };
      }
      this.nextVisit = this.clock + VISIT_EVERY;
    }
    if (this.visit) return this.visit.code === '@battle' ? { kind: 'battle' } : { kind: 'country', code: this.visit.code };
    return { kind: 'country', code: viewer };
  }
}
