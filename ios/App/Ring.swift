// Vòng vũ khí quay quanh Vua: vũ khí của loại Vua (kiếm, tên, giáo) xếp thành vòng, sao tướng càng cao vòng càng rộng.
// Chỉ là hình vẽ; đòn đánh nằm trong GameCore (LocalSim.ringStep và MatchFlow.ringBonus).

import GameCore
import SpriteKit

final class RingFX {
    let node = SKNode()
    var strikes = 0
    private var built: (type: SoldierType, n: Int, r: Double) = (.warrior, -1, -1)
    private var spokes: [SKNode] = []

    /// Một vũ khí, đầu nhọn hướng theo +x.
    private static func weapon(_ type: SoldierType) -> SKNode {
        let root = SKNode()
        func shape(_ pts: [CGPoint], fill: UInt32, stroke: UInt32) {
            let p = CGMutablePath()
            p.addLines(between: pts)
            p.closeSubpath()
            let s = SKShapeNode(path: p)
            s.fillColor = SKColor(rgb: fill)
            s.strokeColor = SKColor(rgb: stroke)
            s.lineWidth = 2
            root.addChild(s)
        }
        switch type {
        case .archer:
            shape([CGPoint(x: -14, y: -2), CGPoint(x: 38, y: -2), CGPoint(x: 38, y: 2), CGPoint(x: -14, y: 2)], fill: 0x8B5A2B, stroke: 0x4A2F14)
            shape([CGPoint(x: 38, y: -8), CGPoint(x: 56, y: 0), CGPoint(x: 38, y: 8)], fill: 0xDDE6EE, stroke: 0x5B6B7A)
            shape([CGPoint(x: -14, y: 0), CGPoint(x: -22, y: -8), CGPoint(x: -8, y: 0), CGPoint(x: -22, y: 8)], fill: 0xE8E2D0, stroke: 0x8A8470)
        case .lancer:
            shape([CGPoint(x: -22, y: -2.5), CGPoint(x: 42, y: -2.5), CGPoint(x: 42, y: 2.5), CGPoint(x: -22, y: 2.5)], fill: 0x8B5A2B, stroke: 0x4A2F14)
            shape([CGPoint(x: 40, y: -9), CGPoint(x: 66, y: 0), CGPoint(x: 40, y: 9)], fill: 0xDDE6EE, stroke: 0x5B6B7A)
            shape([CGPoint(x: 30, y: -6), CGPoint(x: 38, y: -6), CGPoint(x: 38, y: 6), CGPoint(x: 30, y: 6)], fill: 0xD64545, stroke: 0x7A1F1F)
        default:
            shape([CGPoint(x: -16, y: -3), CGPoint(x: -6, y: -3), CGPoint(x: -6, y: 3), CGPoint(x: -16, y: 3)], fill: 0x6B4423, stroke: 0x3A2411)
            shape([CGPoint(x: -6, y: -11), CGPoint(x: 0, y: -11), CGPoint(x: 0, y: 11), CGPoint(x: -6, y: 11)], fill: 0xF2C14E, stroke: 0x8A6A12)
            shape([CGPoint(x: 0, y: -5), CGPoint(x: 38, y: -5), CGPoint(x: 54, y: 0), CGPoint(x: 38, y: 5), CGPoint(x: 0, y: 5)], fill: 0xE8EEF4, stroke: 0x5B6B7A)
        }
        return root
    }

    func hide() { node.isHidden = true }

    /// `center`: tâm vòng (toạ độ cảnh, y hướng lên); `z`: độ sâu của Vua; `radius`: ô; `angle`: góc quay (radian).
    func update(on: Bool, parent: SKNode, center: CGPoint, z: CGFloat, radius: Double, type: SoldierType, stars: Int, angle: Double) {
        guard on else { node.isHidden = true; return }
        if node.parent == nil { parent.addChild(node) }
        node.isHidden = false
        let n = min(16, 6 + stars)
        if built.type != type || built.n != n || built.r != radius {
            built = (type, n, radius)
            node.removeAllChildren()
            spokes = []
            let w = CGFloat(radius) * 64 * 2, h = w * 0.6
            let base = SKShapeNode(ellipseOf: CGSize(width: w, height: h))
            base.fillColor = SKColor(rgb: 0xFFFFFF, alpha: 0.06)
            base.strokeColor = SKColor(rgb: 0xFFFFFF, alpha: 0.35)
            base.lineWidth = 2
            base.zPosition = -3
            node.addChild(base)
            for _ in 0..<n {
                let wp = RingFX.weapon(type)
                wp.setScale(0.8)
                node.addChild(wp)
                spokes.append(wp)
            }
        }
        node.position = center
        node.zPosition = z
        let rx = CGFloat(radius) * 64, ry = rx * 0.6
        for (i, w) in spokes.enumerated() {
            let a = angle + Double(i) / Double(spokes.count) * .pi * 2
            let y = CGFloat(sin(a)) * ry
            w.position = CGPoint(x: CGFloat(cos(a)) * rx, y: y)
            w.zRotation = CGFloat(atan2(0.6 * cos(a), -sin(a)))
            // Nửa dưới vòng (gần người xem) vẽ đè lên Vua, nửa trên nằm sau.
            w.zPosition = y < 0 ? 2 : -2
            w.alpha = y < 0 ? 1 : 0.75
        }
    }

    /// Tia sáng ở chỗ vũ khí trúng quái (toạ độ cảnh).
    func burst(at points: [CGPoint], in parent: SKNode) {
        for p in points.prefix(6) {
            let l = SKLabelNode(text: "✦")
            l.fontSize = 30
            l.fontColor = SKColor(rgb: 0xFFF3B0)
            l.position = p
            l.zPosition = 8000
            parent.addChild(l)
            l.run(.sequence([.group([.scale(to: 1.8, duration: 0.25), .fadeOut(withDuration: 0.25)]), .removeFromParent()]))
        }
    }
}
