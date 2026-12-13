import GameCore
import SpriteKit
import UIKit

/// Ảnh pixel vẽ từ lưới ô (mỗi ô `scale` x `scale` điểm ảnh), dùng cho toàn cảnh và bản đồ nhỏ.
/// Ghi thẳng vào bộ đệm điểm ảnh nên vẽ nhanh cả lưới thế giới (gần 900 x 570 ô).
enum PixelImage {
    /// `fill` trả về màu 0xRRGGBBAA, nil = trong suốt. `border` (nếu có) vẽ thêm lên bộ đệm.
    static func make(cols: Int, rows: Int, scale: Int = 1, _ fill: (Int, Int) -> UInt32?,
                     border: ((inout [UInt32], Int) -> Void)? = nil) -> UIImage {
        let w = cols * scale, h = rows * scale
        var buf = [UInt32](repeating: 0, count: w * h)
        for r in 0..<rows {
            for c in 0..<cols {
                guard let rgba = fill(c, r) else { continue }
                // Bộ đệm theo thứ tự byte RGBA (little-endian: A B G R).
                let v = ((rgba & 0xFF) << 24) | (((rgba >> 8) & 0xFF) << 16) | (((rgba >> 16) & 0xFF) << 8) | (rgba >> 24)
                for y in 0..<scale {
                    let row = (r * scale + y) * w + c * scale
                    for x in 0..<scale { buf[row + x] = v }
                }
            }
        }
        border?(&buf, w)
        let data = buf.withUnsafeBufferPointer { Data(buffer: $0) }
        guard let provider = CGDataProvider(data: data as CFData),
              let cg = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                               space: CGColorSpaceCreateDeviceRGB(),
                               bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                               provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        else { return UIImage() }
        return UIImage(cgImage: cg)
    }

    /// Màu một điểm ảnh trong bộ đệm (đã đảo byte) từ 0xRRGGBB.
    static func pixel(_ rgb: UInt32, alpha: UInt32 = 0xFF) -> UInt32 {
        (alpha << 24) | ((rgb & 0xFF) << 16) | (rgb & 0xFF00) | ((rgb >> 16) & 0xFF)
    }

    /// Màu địa hình 0xRRGGBB (giống bản đồ nhỏ của bản web).
    static func terrainRGB(_ t: Terrain) -> UInt32 {
        switch t {
        case .sea: return 0x2C6F86
        case .foreign: return 0x6D7A80
        case .lake: return 0x4FA3C7
        case .river: return 0x3D8FD1
        case .plain: return 0x9CC25A
        case .forest: return 0x3F7F3A
        case .mountain: return 0x8B7B68
        case .steppe: return 0xC9BD6A
        case .dry: return 0xD6A866
        case .ice: return 0xE6F0F3
        }
    }

    /// Bản đồ nhỏ: cả thế giới, 1 điểm ảnh mỗi ô.
    static let minimap: UIImage = {
        guard let m = EuropeMap.world ?? EuropeMap.shared else { return UIImage() }
        return make(cols: m.cols, rows: m.rows) { (terrainRGB(m.terrainAt($0, $1)) << 8) | 0xFF }
    }()
}

/// Toàn cảnh (bản đồ thế giới, dựng giống hệt bản đồ châu Âu): địa hình thật có đường biên giới,
/// các nước trong trận tô màu đội, thành chính, tên nước, và đoàn quân hành quân giữa hai thủ đô.
final class OverviewView {
    /// Điểm ảnh cảnh cho mỗi ô của lưới.
    static let px: CGFloat = 16
    let map: EuropeMap
    let root = SKNode()
    /// Sương mù Thám hiểm trên bản đồ thế giới.
    let fog: FogLayer
    private let tint = SKSpriteNode()
    private var matchNodes: [SKNode] = []
    private var castles: [String: SKSpriteNode] = [:]
    private var names: [String: SKLabelNode] = [:]
    private var marchers: [SKSpriteNode] = []
    private var marchHasKing = false
    private var marchFlag: SKLabelNode?
    private var marchLine: SKShapeNode?
    private var path: [(col: Int, row: Int)] = []
    private var colors: [Int: UInt32] = [:]
    /// Nhãn giữ cùng cỡ trên màn hình (tên châu lục).
    private var fixedLabels: [SKNode] = []
    /// Tên mờ các nước chơi được không tham gia trận.
    private var faint: [SKNode] = []
    /// Bản đồ vẽ bằng tile Tiny Swords khi zoom vào (mức Châu lục trở xuống).
    let detail: WorldDetail

    init(map: EuropeMap) {
        self.map = map
        fog = FogLayer(cols: map.cols, rows: map.rows, cellW: OverviewView.px, cellH: OverviewView.px)
        detail = WorldDetail(map: map, px: OverviewView.px)
        // Mỗi ô vẽ 4x4 điểm ảnh, viền tối giữa hai nước khác nhau.
        let k = 4
        let img = PixelImage.make(cols: map.cols, rows: map.rows, scale: k, { (PixelImage.terrainRGB(map.terrainAt($0, $1)) << 8) | 0xFF },
                                  border: { buf, w in
            let dark = PixelImage.pixel(0x1F1F1F)
            for r in 0..<map.rows {
                for c in 0..<map.cols {
                    let me = map.countryAt(c, r)
                    guard me >= 0 else { continue }
                    let e = map.countryAt(c + 1, r), s = map.countryAt(c, r + 1)
                    if e != me && e >= 0 { for y in 0..<k { buf[(r * k + y) * w + c * k + k - 1] = dark } }
                    if s != me && s >= 0 { for x in 0..<k { buf[(r * k + k - 1) * w + c * k + x] = dark } }
                }
            }
        })
        let base = SKSpriteNode(texture: SKTexture(image: img))
        base.texture?.filteringMode = .nearest
        base.anchorPoint = CGPoint(x: 0, y: 1)
        base.size = CGSize(width: CGFloat(map.cols) * OverviewView.px, height: CGFloat(map.rows) * OverviewView.px)
        base.zPosition = -100
        root.addChild(base)
        fog.node.position = .zero
        root.addChild(fog.node)
        detail.root.zPosition = -95
        root.addChild(detail.root)
        tint.anchorPoint = CGPoint(x: 0, y: 1)
        tint.size = base.size
        tint.zPosition = -90
        tint.alpha = 0.5
        root.addChild(tint)
        for c in Continent.all {
            let p = point(lon: c.label.lon, lat: c.label.lat)
            let n = SKNode()
            n.position = p
            n.zPosition = 25
            let l = SKLabelNode()
            l.attributedText = Self.text(c.name.uppercased(), 15, UIColor(white: 1, alpha: 0.8))
            l.verticalAlignmentMode = .center
            n.addChild(l)
            root.addChild(n)
            fixedLabels.append(n)
        }
    }

    /// Điểm cảnh của một kinh độ, vĩ độ.
    func point(lon: Double, lat: Double) -> CGPoint {
        let p = map.point(lon: lon, lat: lat)
        return CGPoint(x: CGFloat(p.x) * OverviewView.px, y: -CGFloat(p.y) * OverviewView.px)
    }

    private var flagNode: SKLabelNode?

    /// Cắm cờ 🚩 tại điểm cảnh `p` (chỉ giữ một cờ; cờ vẫy và tự tắt sau 30 giây).
    func plantFlag(at p: CGPoint) {
        flagNode?.removeFromParent()
        let f = SKLabelNode(text: "🚩")
        f.fontSize = 34
        f.verticalAlignmentMode = .bottom
        f.horizontalAlignmentMode = .left
        f.position = p
        f.zPosition = 60
        f.setScale(0.1)
        f.run(.sequence([.scale(to: 1.3, duration: 0.18), .scale(to: 1, duration: 0.1)]))
        f.run(.sequence([.wait(forDuration: 30), .fadeOut(withDuration: 1), .removeFromParent()]))
        root.addChild(f)
        flagNode = f
    }

    private var kingLabel: SKLabelNode?

    /// Vua đi xa: 👑 chạy trên đường giữa hai thủ đô (`progress` 0...1).
    func showKing(path: [(col: Int, row: Int)], progress: Double) {
        guard !path.isEmpty else { hideKing(); return }
        let l: SKLabelNode
        if let have = kingLabel { l = have } else {
            l = SKLabelNode(text: "👑")
            l.fontSize = 30
            l.zPosition = 70
            root.addChild(l)
            kingLabel = l
        }
        let d = max(0, min(1, progress)) * Double(path.count - 1)
        let i = Int(d)
        let a = center(path[i].col, path[i].row)
        let b = center(path[min(i + 1, path.count - 1)].col, path[min(i + 1, path.count - 1)].row)
        let f = CGFloat(d - Double(i))
        l.position = CGPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f)
    }

    func hideKing() {
        kingLabel?.removeFromParent()
        kingLabel = nil
    }

    /// Kinh độ, vĩ độ của một điểm cảnh.
    func lonLat(_ p: CGPoint) -> (lon: Double, lat: Double) {
        map.lonLat(x: Double(p.x / OverviewView.px), y: Double(-p.y / OverviewView.px))
    }

    /// Tên châu lục giữ cùng cỡ trên màn hình (ẩn khi zoom gần); tên nước, thành, quân to lên khi zoom xa
    /// để vẫn đọc được trên bản đồ thế giới.
    func fit(camScale s: CGFloat) {
        for n in fixedLabels {
            n.setScale(s)
            n.isHidden = s < 2.5
        }
        let k = max(1, s / 1.6)
        for l in names.values { l.setScale(k) }
        for c in castles.values { c.setScale(0.16 * k) }
        for l in faint { l.setScale(k); l.isHidden = s > 6 }
    }

    /// Gọi mỗi khung hình: `rect` là vùng màn hình (toạ độ cảnh), `screenScale` điểm ảnh thật mỗi điểm.
    func updateDetail(view rect: CGRect, camScale s: CGFloat, screenScale: CGFloat) {
        detail.update(view: rect, devicePxPerTile: OverviewView.px * screenScale / s)
        // Bản đồ chi tiết đã có màu đội và viền đội, bỏ lớp tô màu phẳng.
        tint.isHidden = detail.visible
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
        faint = []
        colors = [:]
        for mc in match.countries {
            guard let info = map.info(mc.code) else { continue }
            colors[info.index] = (mc.color.rgb << 8) | 0xFF
            let p = center(info.capital.col, info.capital.row)
            let castle = SKSpriteNode(texture: Art.texture(LocalView.buildingImage(.castle, 1, mc.color)))
            castle.anchorPoint = CGPoint(x: 0.5, y: 0.15)
            castle.setScale(mc.goblin ? 0.34 : 0.16)
            castle.position = CGPoint(x: p.x, y: p.y - 6)
            castle.zPosition = 10
            root.addChild(castle)
            castles[mc.code] = castle
            let label = SKLabelNode()
            label.attributedText = Self.text("\(match.viewer == mc.code ? "★ " : "")\(mc.goblin ? "👹 Goblin" : info.name)", 15, match.viewer == mc.code ? UIColor(rgb: 0xFFE066) : .white)
            label.position = CGPoint(x: p.x, y: p.y + 40)
            label.zPosition = 20
            root.addChild(label)
            names[mc.code] = label
            matchNodes += [castle, label]
        }
        // Nước chơi được không tham gia trận: chỉ hiện tên mờ.
        for info in map.pool where match.country(info.code) == nil {
            let label = SKLabelNode()
            label.attributedText = Self.text(info.name, 11, UIColor(white: 0.92, alpha: 0.75))
            label.position = center(info.capital.col, info.capital.row)
            label.zPosition = 20
            root.addChild(label)
            matchNodes.append(label)
            faint.append(label)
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
        detail.setTeams(colors.mapValues { $0 >> 8 })
        let img = PixelImage.make(cols: map.cols, rows: map.rows) { c, r in self.colors[self.map.countryAt(c, r)] }
        tint.texture = nil
        let tex = SKTexture(image: img)
        tex.filteringMode = .nearest
        tint.texture = tex
    }

    /// Thuộc địa: đất của nước bị thắng đổi sang màu nước chủ (bờ cõi nước chủ mở rộng).
    func colonize(_ code: String, by owner: String) {
        guard let info = map.info(code), let ownerInfo = map.info(owner) else { return }
        colors[info.index] = colors[ownerInfo.index] ?? 0x2A2A2AFF
        redrawTint()
        // Thành chính đổi sang màu nước thắng.
        if let ownerTexture = castles[owner]?.texture { castles[code]?.texture = ownerTexture }
        castles[code]?.colorBlendFactor = 0
        names[code]?.attributedText = Self.text("🏳 \(info.name) · thuộc \(ownerInfo.name)", 13, UIColor(white: 0.85, alpha: 1))
    }

    func eliminate(_ code: String) {
        guard let info = map.info(code) else { return }
        colors[info.index] = 0x2A2A2AFF
        redrawTint()
        castles[code]?.color = .gray
        castles[code]?.colorBlendFactor = 0.7
        names[code]?.attributedText = Self.text("✗ \(info.name)", 13, UIColor(white: 0.69, alpha: 1))
    }

    // MARK: - Hành quân

    /// Đoàn quân đi đánh: mỗi lính thật (tối đa 30 hình) là một hình đi bộ trên đường, cùng loại và tỉ lệ.
    func beginMarch(_ color: TeamColor, _ path: [(col: Int, row: Int)], force: [SoldierType: Int], king: SoldierType? = nil, caption: String = "") {
        endMarch()
        self.path = path
        // Vua đi đầu đoàn quân (to hơn), kèm cờ ghi nước đánh nước.
        if let k = king {
            let a = Art.unit(color, k.rawValue, "run")
            let s = SKSpriteNode(texture: a.frames[0])
            s.setScale(k == .lancer ? 0.3 : 0.45)
            s.zPosition = 31
            Art.animate(s, a.frames, fps: a.fps, start: 0)
            root.addChild(s)
            marchers.append(s)
            marchHasKing = true
            let crown = SKLabelNode(text: "👑")
            crown.fontSize = 14
            crown.position = CGPoint(x: 0, y: 22)
            s.addChild(crown)
        }
        // Vạch đường hành quân (nét đứt) từ nước mình tới nước bị đánh, mũi tên ở cuối.
        if path.count > 1 {
            let line = CGMutablePath()
            line.move(to: center(path[0].col, path[0].row))
            for c in path.dropFirst() { line.addLine(to: center(c.col, c.row)) }
            let dashed = line.copy(dashingWithPhase: 0, lengths: [10, 7])
            let shape = SKShapeNode(path: dashed)
            shape.strokeColor = UIColor(rgb: color.rgb)
            shape.lineWidth = 4
            shape.alpha = 0.9
            shape.zPosition = 20
            root.addChild(shape)
            marchLine = shape
            let end = SKLabelNode(text: "⚔️")
            end.fontSize = 22
            end.position = center(path[path.count - 1].col, path[path.count - 1].row)
            end.zPosition = 21
            shape.addChild(end)
        }
        if !caption.isEmpty {
            let l = SKLabelNode(text: caption)
            l.fontName = "AvenirNext-Heavy"
            l.fontSize = 13
            l.fontColor = .white
            l.zPosition = 32
            root.addChild(l)
            marchFlag = l
        }
        let total = force.values.reduce(0, +)
        let n = min(30, max(1, total))
        var types: [SoldierType] = []
        for t in [SoldierType.warrior, .lancer, .archer] {
            let k = total > 0 ? Int((Double(force[t] ?? 0) / Double(total) * Double(n)).rounded()) : 0
            types += Array(repeating: t, count: k)
        }
        if types.isEmpty { types = [.warrior] }
        for (i, t) in types.prefix(n).enumerated() {
            let a = Art.unit(color, t.rawValue, "run")
            let s = SKSpriteNode(texture: a.frames[0])
            s.setScale(t == .lancer ? 0.19 : 0.3)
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
    /// Ván mới: sương phủ lại hết.
    func resetFog() { fog.reset() }

    /// Mở sương quanh mọi ô của một nước (lãnh thổ của mình luôn thấy).
    func exploreCountry(_ code: String) {
        guard let idx = map.info(code)?.index else { return }
        for r in 0..<map.rows {
            for c in 0..<map.cols where map.countryAt(c, r) == idx { fog.reveal(c, r, radius: 0) }
        }
    }

    /// Mỗi khung hình: dựng lại sương nếu có ô mới; tắt Thám hiểm thì mở hết.
    func tickFog(_ dt: Double) {
        if !LocalView.exploring { fog.revealAll() }
        fog.update(dt)
    }

    func updateMarch(lead: Double, marching: Bool) {
        // Đoàn quân đi tới đâu thì ô đó sáng.
        if marching, !path.isEmpty {
            let i = min(path.count - 1, max(0, Int(lead.rounded())))
            fog.reveal(path[i].col, path[i].row, radius: 2)
        }
        for (i, s) in marchers.enumerated() {
            s.isHidden = !marching
            guard marching else { continue }
            // Đoàn quân dàn hàng dọc đường, mỗi lính lệch một chút sang hai bên: không dồn thành một cụm.
            // Vua ở đầu, lính theo sau cách một đoạn, dàn ba hàng.
            let k = marchHasKing ? i - 1 : i
            var p = point(i == 0 && marchHasKing ? lead : lead - 0.7 - Double(max(0, k / 2)) * 0.45)
            if !(i == 0 && marchHasKing) {
                p.x += k % 2 == 0 ? -9 : 9
                p.y += CGFloat(k % 2) * 3
            }
            if abs(p.x - s.position.x) > 0.3 { s.xScale = abs(s.xScale) * (p.x < s.position.x ? -1 : 1) }
            s.position = p
        }
        marchLine?.isHidden = !marching
        if let f = marchFlag, let first = marchers.first {
            f.isHidden = !marching
            f.position = CGPoint(x: first.position.x, y: first.position.y + 34)
        }
    }

    /// Số ô của đường đang hành quân.
    var marchLength: Int { path.count }

    func endMarch() {
        for s in marchers { s.removeFromParent() }
        marchFlag?.removeFromParent()
        marchFlag = nil
        marchLine?.removeFromParent()
        marchLine = nil
        marchHasKing = false
        marchers = []
        path = []
    }
}

extension UIColor {
    convenience init(rgb: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((rgb >> 16) & 0xFF) / 255, green: CGFloat((rgb >> 8) & 0xFF) / 255, blue: CGFloat(rgb & 0xFF) / 255, alpha: alpha)
    }
}
