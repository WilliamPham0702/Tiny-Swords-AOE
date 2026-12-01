import GameCore
import SpriteKit
import UIKit

/// Cấp zoom "Thế giới": bản đồ thật cả thế giới (biên giới, sa mạc, rừng, băng, núi), các nước trong trận
/// tô màu đội, thành chính, tên châu lục. Chữ và viền luôn giữ cùng cỡ trên màn hình dù zoom xa hay gần.
final class WorldView {
    /// Điểm ảnh cảnh cho mỗi ô của lưới thế giới (1 độ vĩ = 64 điểm, bằng toàn cảnh châu Âu).
    static let px: CGFloat = 32
    let map: WorldMap
    let root = SKNode()
    private let tint = SKSpriteNode()
    private var labels: [SKNode] = []
    private var matchNodes: [SKNode] = []
    private let europeFrame: SKShapeNode
    private var frameRect = CGRect.zero

    var width: CGFloat { CGFloat(map.cols) * WorldView.px }
    var height: CGFloat { CGFloat(map.rows) * WorldView.px }

    static func color(_ t: WorldTerrain) -> UIColor {
        switch t {
        case .sea: return UIColor(rgb: 0x2C6F86)
        case .lake: return UIColor(rgb: 0x4FA3C7)
        case .ice: return UIColor(rgb: 0xE6F0F3)
        case .mountain: return UIColor(rgb: 0x8B7B68)
        case .desert: return UIColor(rgb: 0xE0BF7A)
        case .tundra: return UIColor(rgb: 0xA9B89A)
        case .forest: return UIColor(rgb: 0x3F7F3A)
        case .jungle: return UIColor(rgb: 0x2E6B3A)
        case .steppe: return UIColor(rgb: 0xC9BD6A)
        case .plain: return UIColor(rgb: 0x9CC25A)
        }
    }

    init(map: WorldMap) {
        self.map = map
        let k = 4
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        let img = UIGraphicsImageRenderer(size: CGSize(width: map.cols * k, height: map.rows * k), format: fmt).image { ctx in
            for r in 0..<map.rows {
                for c in 0..<map.cols {
                    WorldView.color(map.terrainAt(c, r)).setFill()
                    ctx.fill(CGRect(x: c * k, y: r * k, width: k, height: k))
                }
            }
            // Đường biên giới tối giữa hai nước khác nhau.
            UIColor(white: 0.12, alpha: 0.85).setFill()
            for r in 0..<map.rows {
                for c in 0..<map.cols {
                    let me = map.countryAt(c, r)
                    guard me >= 0 else { continue }
                    let e = map.countryAt(c + 1, r), s = map.countryAt(c, r + 1)
                    if e != me && e >= 0 { ctx.fill(CGRect(x: c * k + k - 1, y: r * k, width: 1, height: k)) }
                    if s != me && s >= 0 { ctx.fill(CGRect(x: c * k, y: r * k + k - 1, width: k, height: 1)) }
                }
            }
        }
        let tex = SKTexture(image: img)
        tex.filteringMode = .nearest
        let base = SKSpriteNode(texture: tex)
        base.anchorPoint = CGPoint(x: 0, y: 1)
        base.size = CGSize(width: CGFloat(map.cols) * WorldView.px, height: CGFloat(map.rows) * WorldView.px)
        base.zPosition = -10
        root.addChild(base)
        tint.anchorPoint = CGPoint(x: 0, y: 1)
        tint.size = base.size
        tint.zPosition = -9
        root.addChild(tint)

        europeFrame = SKShapeNode()
        europeFrame.strokeColor = SKColor(rgb: 0xFFE066)
        europeFrame.fillColor = .clear
        europeFrame.zPosition = 5
        root.addChild(europeFrame)
        if let e = EuropeMap.shared {
            let a = e.lonLat(x: 0, y: 0), b = e.lonLat(x: Double(e.cols), y: Double(e.rows))
            let p0 = scenePoint(lon: a.lon, lat: a.lat), p1 = scenePoint(lon: b.lon, lat: b.lat)
            frameRect = CGRect(x: p0.x, y: p1.y, width: p1.x - p0.x, height: p0.y - p1.y)
            europeFrame.path = CGPath(rect: frameRect, transform: nil)
            addLabel("CHÂU ÂU", at: CGPoint(x: frameRect.midX, y: frameRect.maxY), size: 13, color: SKColor(rgb: 0xFFE066), below: true)
        }
        for (name, lon, lat) in [("BẮC MỸ", -100.0, 47.0), ("NAM MỸ", -60.0, -12.0), ("CHÂU PHI", 18.0, 6.0), ("CHÂU Á", 92.0, 46.0),
                                 ("CHÂU ĐẠI DƯƠNG", 134.0, -25.0), ("TRUNG ĐÔNG", 46.0, 27.0)] {
            addLabel(name, at: scenePoint(lon: lon, lat: lat), size: 15, color: SKColor(white: 1, alpha: 0.85))
        }
    }

    /// Điểm cảnh của một kinh độ, vĩ độ.
    func scenePoint(lon: Double, lat: Double) -> CGPoint {
        let p = map.point(lon: lon, lat: lat)
        return CGPoint(x: CGFloat(p.x) * WorldView.px, y: -CGFloat(p.y) * WorldView.px)
    }

    /// Kinh độ, vĩ độ của một điểm cảnh.
    func lonLat(_ p: CGPoint) -> (lon: Double, lat: Double) {
        map.lonLat(x: Double(p.x / WorldView.px), y: Double(-p.y / WorldView.px))
    }

    /// Khung châu Âu (điểm cảnh).
    var europeRect: CGRect { frameRect }

    @discardableResult
    private func addLabel(_ text: String, at p: CGPoint, size: CGFloat, color: SKColor, below: Bool = false, match: Bool = false) -> SKNode {
        let holder = SKNode()
        holder.position = p
        holder.zPosition = 20
        let l = SKLabelNode()
        l.attributedText = NSAttributedString(string: text, attributes: [
            .font: UIFont.systemFont(ofSize: size, weight: .heavy),
            .foregroundColor: color,
            .strokeColor: SKColor(rgb: 0x1B1B1B),
            .strokeWidth: -5,
        ])
        l.verticalAlignmentMode = below ? .bottom : .center
        l.position = CGPoint(x: 0, y: below ? 4 : 0)
        holder.addChild(l)
        root.addChild(holder)
        labels.append(holder)
        if match { matchNodes.append(holder) }
        return holder
    }

    /// Tô màu các nước trong trận (nước bị loại tô xám), đặt thành chính và tên nước.
    func applyMatch(_ m: MatchSetup, out: Set<String> = [], names: (String) -> String) {
        for n in matchNodes { n.removeFromParent() }
        labels.removeAll { l in matchNodes.contains { $0 === l } }
        matchNodes = []
        var colors: [Int: UIColor] = [:]
        for mc in m.countries {
            if let i = map.codes.firstIndex(of: mc.code) {
                colors[i] = out.contains(mc.code) ? UIColor(rgb: 0x2A2A2A, alpha: 0.6) : UIColor(rgb: mc.color.rgb, alpha: 0.6)
            }
        }
        let img = PixelImage.make(cols: map.cols, rows: map.rows) { c, r in colors[self.map.countryAt(c, r)] }
        let tex = SKTexture(image: img)
        tex.filteringMode = .nearest
        tint.texture = tex
        for mc in m.countries {
            guard let cap = playableCapitals[mc.code] else { continue }
            let p = scenePoint(lon: cap.lon, lat: cap.lat)
            let dead = out.contains(mc.code)
            let dot = SKShapeNode(circleOfRadius: 5)
            dot.fillColor = dead ? .gray : SKColor(rgb: mc.color.rgb)
            dot.strokeColor = mc.code == m.viewer ? SKColor(rgb: 0xFFE066) : .white
            dot.lineWidth = 2
            let title = (dead ? "✗ " : mc.code == m.viewer ? "★ " : "") + names(mc.code)
            let color: SKColor = dead ? SKColor(white: 0.69, alpha: 1) : mc.code == m.viewer ? SKColor(rgb: 0xFFE066) : .white
            let holder = addLabel(title, at: p, size: 12, color: color, below: true, match: true)
            holder.addChild(dot)
        }
    }

    /// Giữ chữ và viền cùng cỡ trên màn hình với mọi mức zoom.
    func fit(camScale s: CGFloat) {
        for l in labels { l.setScale(s) }
        europeFrame.lineWidth = 2.5 * s
    }
}
