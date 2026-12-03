import SpriteKit
import UIKit

/// Sương mù Thám hiểm: ô chưa từng có lính/dân tới thì tối; đã tới thì sáng và giữ luôn.
/// Vẽ thành một ảnh phủ lên bản đồ (mỗi ô một khối nhỏ), được dựng lại khi có ô mới được khám phá.
final class FogLayer {
    let cols: Int
    let rows: Int
    /// Số điểm ảnh cho mỗi ô của ảnh phủ.
    private let k = 4
    private var known: [Bool]
    private var dirty = true
    private var pending = 0.0
    /// Nút hiển thị ảnh phủ; đặt đúng kích thước bản đồ (ô `cellW` x `cellH` điểm).
    let node = SKSpriteNode()

    init(cols: Int, rows: Int, cellW: CGFloat, cellH: CGFloat) {
        self.cols = cols
        self.rows = rows
        known = Array(repeating: false, count: cols * rows)
        node.anchorPoint = CGPoint(x: 0, y: 1)
        node.size = CGSize(width: CGFloat(cols) * cellW, height: CGFloat(rows) * cellH)
        node.zPosition = 1500
        node.isUserInteractionEnabled = false
    }

    /// Đánh dấu các ô trong bán kính `radius` quanh (c, r) là đã khám phá.
    func reveal(_ c: Int, _ r: Int, radius: Int) {
        for dr in -radius...radius {
            for dc in -radius...radius where dc * dc + dr * dr <= radius * radius {
                let cc = c + dc, rr = r + dr
                guard cc >= 0, rr >= 0, cc < cols, rr < rows else { continue }
                let i = rr * cols + cc
                if !known[i] { known[i] = true; dirty = true }
            }
        }
    }

    /// Xoá toàn bộ sương (dùng khi tắt chế độ Thám hiểm: coi như đã khám phá hết).
    func revealAll() {
        for i in known.indices where !known[i] { known[i] = true; dirty = true }
    }

    /// Ván mới: quên hết các ô đã khám phá.
    func reset() {
        known = Array(repeating: false, count: cols * rows)
        dirty = true
    }

    func isKnown(_ c: Int, _ r: Int) -> Bool {
        guard c >= 0, r >= 0, c < cols, r < rows else { return false }
        return known[r * cols + c]
    }

    /// Dựng lại ảnh phủ nếu có ô mới (gom lại, tối đa 4 lần mỗi giây).
    func update(_ dt: Double) {
        pending += dt
        guard dirty, pending >= 0.25 else { return }
        pending = 0
        dirty = false
        rebuild()
    }

    private func rebuild() {
        let w = cols * k, h = rows * k
        var px = [UInt8](repeating: 0, count: w * h * 4)
        for r in 0..<rows {
            for c in 0..<cols where !known[r * cols + c] {
                for y in 0..<k {
                    for x in 0..<k {
                        let o = ((r * k + y) * w + (c * k + x)) * 4
                        // Màu xanh đen mờ (đã nhân alpha sẵn).
                        px[o] = 6; px[o + 1] = 10; px[o + 2] = 18; px[o + 3] = 170
                    }
                }
            }
        }
        let data = Data(px)
        guard let provider = CGDataProvider(data: data as CFData),
              let cg = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                               space: CGColorSpaceCreateDeviceRGB(),
                               bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                               provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return }
        let tex = SKTexture(cgImage: cg)
        tex.filteringMode = .linear
        node.texture = tex
    }
}
