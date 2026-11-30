import { describe, expect, it } from 'vitest';
import { cliffTileIndex, landTileIndex } from '../src/map/europe';

describe('chọn ô tileset theo ô kề', () => {
  it('ô giữa khối đất là ô (1,1)', () => expect(landTileIndex(true, true, true, true)).toBe(1 * 9 + 1));
  it('ô đứng một mình là ô (3,3)', () => expect(landTileIndex(false, false, false, false)).toBe(3 * 9 + 3));
  it('góc trên trái là ô (0,0)', () => expect(landTileIndex(false, true, true, false)).toBe(0));
  it('đầu dưới của dải dọc là ô (3,2)', () => expect(landTileIndex(true, false, false, false)).toBe(2 * 9 + 3));
  it('mặt núi dùng nửa phải tileset', () => expect(landTileIndex(true, true, true, true, true)).toBe(9 + 6));
  it('vách đá giữa là ô (6,4)', () => expect(cliffTileIndex(true, true)).toBe(4 * 9 + 6));
});
