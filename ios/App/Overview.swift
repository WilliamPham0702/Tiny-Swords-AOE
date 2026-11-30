import GameCore
import SpriteKit
import UIKit

/// Ảnh pixel vẽ từ lưới ô (mỗi ô `scale` x `scale` điểm), dùng cho toàn cảnh châu Âu và bản đồ nhỏ.
enum PixelImage {
    static func make(cols: Int, rows: Int, scale: Int = 1, _ fill: (Int, Int) -> UIColor?) -> UIImage {
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        fmt.opaque = false
        let size = CGSize(width: cols * scale, height: rows * scale)
        return UIGraphicsImageRenderer(size: size, format: fmt).image { ctx in
            for r in 0..<rows {
                for c in 0..<cols {
                    guard let color = fill(c, r) else { continue }
                    color.setFill()
                    ctx.fill(CGRect(x: c * scale, y: r * scale, width: scale, height: scale))
                }
            }
        }
    }

    /// Màu địa hình (giống bản đồ nhỏ của bản web).
    static func terrainColor(_ t: Terrain) -> UIColor {
        switch t {
        case .sea: return UIColor(rgb: 0x2C6F86)
        case .foreign: return UIColor(rgb: 0x6D7A80)
        case .lake: return UIColor(rgb: 0x4FA3C7)
        case .river: return UIColor(rgb: 0x3D8FD1)
        case .plain: return UIColor(rgb: 0x9CC25A)
        case .forest: return UIColor(rgb: 0x3F7F3A)
        case .mountain: return UIColor(rgb: 0x8B7B68)
        case .steppe: return UIColor(rgb: 0xC9BD6A)
        case .dry: return UIColor(rgb: 0xD6A866)
        }
    }

    /// Bản đồ nhỏ châu Âu (1 điểm mỗi ô).
    static let minimap: UIImage = {
        guard let m = EuropeMap.shared else { return UIImage() }
        return make(cols: m.cols, rows: m.rows) { terrainColor(m.terrainAt($0, $1)) }
    }()
}

/// Toàn cảnh châu Âu: địa hình thật có đường biên giới, các nước trong trận tô màu đội, thành chính,
/// tên nước, và đoàn quân hành quân giữa hai thủ đô.
final class OverviewView {
    /// Điểm ảnh cảnh cho mỗi ô của lưới châu Âu.
    static let px: CGFloat = 16
    let map: EuropeMap
    let root = SKNode()
    private let tint = SKSpriteNode()
    private var matchNodes: [SKNode] = []
    private var castles: [String: SKSpriteNode] = [:]
    private var names: [String: SKLabelNode] = [:]
    private var marchers: [SKSpriteNode] = []
    private var path: [(col: Int, row: Int)] = []
    private var colors: [Int: UIColor] = [:]

    init(map: EuropeMap) {
        self.map = map
        // Mỗi ô vẽ 4x4 điểm, viền tối giữa hai nước khác nhau.
        let k = 4
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        let img = UIGraphicsImageRenderer(size: CGSize(width: map.cols * k, height: map.rows * k), format: fmt).image { ctx in
            for r in 0..<map.rows {
                for c in 0..<map.cols {
                    PixelImage.terrainColor(map.terrainAt(c, r)).setFill()
                    ctx.fill(CGRect(x: c * k, y: r * k, width: k, height: k))
                }
            }
            UIColor(white: 0.12, alpha: 1).setFill()
            for r in 0..<map.rows {
                for c in 0..<map.cols {
                    let me = map.countryAt(c, r)
                    guard me >= 0 else { continue }
                    if map.countryAt(c + 1, r) != me && !map.terrainAt(c + 1, r).isWater { ctx.fill(CGRect(x: c * k + k - 1, y: r * k, width: 1, height: k)) }
                    if map.countryAt(c, r + 1) != me && !map.terrainAt(c, r + 1).isWater { ctx.fill(CGRect(x: c * k, y: r * k + k - 1, width: k, height: 1)) }
                }
            }
        }
        let base = SKSpriteNode(texture: SKTexture(image: img))
        base.texture?.filteringMode = .nearest
        base.anchorPoint = CGPoint(x: 0, y: 1)
        base.size = CGSize(width: CGFloat(map.cols) * OverviewView.px, height: CGFloat(map.rows) * OverviewView.px)
        base.zPosition = -100
        root.addChild(base)
        tint.anchorPoint = CGPoint(x: 0, y: 1)
        tint.size = base.size
        tint.zPosition = -90
        tint.alpha = 0.5
        root.addChild(tint)
    }

    var width: CGFloat { CGFloat(map.cols) * OverviewView.px }
    var height: CGFloat { CGFloat(map.rows) * OverviewView.px }

    /// Tâm ô (toạ độ SpriteKit).
    func center(_ c: Int, _ r: Int) -> CGPoint {
        CGPoint(x: (CGFloat(c) + 0.5) * OverviewView.px, y: -(CGFloat(r) + 0.5) * OverviewView.px)
    }

    func applyMatch(_ match: MatchSetup) {
        endMarch()
        for n in matchNodes { n.removeFromParent() }
        matchNodes = []
        castles = [:]
        names = [:]
        colors = [:]
        for mc in match.countries {
            guard let info = map.info(mc.code) else { continue }
            colors[info.index] = UIColor(rgb: mc.color.rgb)
            let p = center(info.capital.col, info.capital.row)
            let castle = SKSpriteNode(texture: Art.texture("free/Buildings/\(mc.color.rawValue)_Buildings/Castle.png"))
            castle.anchorPoint = CGPoint(x: 0.5, y: 0.15)
            castle.setScale(0.16)
            castle.position = CGPoint(x: p.x, y: p.y - 6)
            castle.zPosition = 10
            root.addChild(castle)
            castles[mc.code] = castle
            let label = SKLabelNode()
            label.attributedText = Self.text("\(match.viewer == mc.code ? "★ " : "")\(info.name)", 15, match.viewer == mc.code ? UIColor(rgb: 0xFFE066) : .white)
            label.position = CGPoint(x: p.x, y: p.y + 40)
            label.zPosition = 20
            root.addChild(label)
            names[mc.code] = label
            matchNodes += [castle, label]
        }
        // Nước chơi được không tham gia trận: chỉ hiện tên mờ.
        for info in map.playable where match.country(info.code) == nil {
            let label = SKLabelNode()
            label.attributedText = Self.text(info.name, 11, UIColor(white: 0.92, alpha: 0.75))
            label.position = center(info.capital.col, info.capital.row)
            label.zPosition = 20
            root.addChild(label)
            matchNodes.append(label)
        }
        redrawTint()
    }

    static func text(_ s: String, _ size: CGFloat, _ color: UIColor) -> NSAttributedString {
        NSAttributedString(string: s, attributes: [
            .font: UIFont.systemFont(ofSize: size, weight: .heavy),
            .foregroundColor: color,
            .strokeColor: UIColor(rgb: 0x1B1B1B),
            .strokeWidth: -6,
        ])
    }

    private func redrawTint() {
        let img = PixelImage.make(cols: map.cols, rows: map.rows) { c, r in self.colors[self.map.countryAt(c, r)] }
        let tex = SKTexture(image: img)
        tex.filteringMode = .nearest
        tint.texture = tex
    }

    func eliminate(_ code: String) {
        guard let info = map.info(code) else { return }
        colors[info.index] = UIColor(rgb: 0x2A2A2A)
        redrawTint()
        castles[code]?.color = .gray
        castles[code]?.colorBlendFactor = 0.7
        names[code]?.attributedText = Self.text("✗ \(info.name)", 13, UIColor(white: 0.69, alpha: 1))
    }

    // MARK: - Hành quân

    func beginMarch(_ color: TeamColor, _ path: [(col: Int, row: Int)]) {
        endMarch()
        self.path = path
        let types = ["Warrior", "Lancer", "Archer"]
        for i in 0..<12 {
            let a = Art.unit(color, types[i % 3], "run")
            let s = SKSpriteNode(texture: a.frames[0])
            s.setScale(types[i % 3] == "Lancer" ? 0.13 : 0.2)
            s.zPosition = 30
            Art.animate(s, a.frames, fps: a.fps, start: i)
            root.addChild(s)
            marchers.append(s)
        }
    }

    private func point(_ d: Double) -> CGPoint {
        guard !path.isEmpty else { return .zero }
        let clamped = max(0, min(Double(path.count - 1), d))
        let i = Int(clamped)
        let a = center(path[i].col, path[i].row)
        let b = center(path[min(i + 1, path.count - 1)].col, path[min(i + 1, path.count - 1)].row)
        let f = CGFloat(clamped - Double(i))
        return CGPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f)
    }

    /// `lead`: ô đầu đoàn quân trên đường đi.
    func updateMarch(lead: Double, marching: Bool) {
        for (i, s) in marchers.enumerated() {
            s.isHidden = !marching
            guard marching else { continue }
            var p = point(lead - Double(i % 6) * 0.45)
            p.y -= (CGFloat(i / 6) - 0.5) * 12
            if abs(p.x - s.position.x) > 0.3 { s.xScale = abs(s.xScale) * (p.x < s.position.x ? -1 : 1) }
            s.position = p
        }
    }

    func endMarch() {
        for s in marchers { s.removeFromParent() }
        marchers = []
        path = []
    }
}

extension UIColor {
    convenience init(rgb: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((rgb >> 16) & 0xFF) / 255, green: CGFloat((rgb >> 8) & 0xFF) / 255, blue: CGFloat(rgb & 0xFF) / 255, alpha: alpha)
    }
}
