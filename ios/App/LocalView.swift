import GameCore
import SpriteKit
import UIKit

/// Bản đồ riêng của một nước trong trận (port từ src/scenes/LocalView.ts): địa hình thật, thành chính có
/// quầng sáng, hạt lấp lánh, đuốc; nhà dân có bếp; doanh trại, tháp, tu viện; rừng, mỏ vàng, đống gỗ/thịt,
/// ruộng bí; đàn cừu, trại quái; dân đi chặt gỗ; Vua, lính tuần tra (logic ở GameCore/Units.swift).
///
/// Toạ độ: viết theo kiểu bản web (x sang phải, y xuống dưới, điểm ảnh tranh, ô 64) rồi đổi sang SpriteKit
/// bằng `pt(x, y)` = (x, -y). Độ sâu (vẽ trước/sau) = y / 10 như `setDepth(y)` của bản web.
final class LocalView {
    static let tile: CGFloat = 64
    static let castleScale: CGFloat = 0.5
    /// Chân công trình (ô).
    static let footprint: [String: (Int, Int)] = ["castle": (3, 2), "house": (3, 2), "Barracks": (2, 2), "Archery": (2, 2), "Tower": (1, 1), "Monastery": (2, 2), "Fort": (1, 1)]
    /// Phần có hình (px ảnh gốc) của từng công trình, để không công trình nào to hơn thành chính.
    static let visible: [String: (CGFloat, CGFloat)] = [
        "Castle": (312, 208), "House1": (112, 157), "House2": (128, 155), "House3": (122, 135),
        "Barracks": (184, 187), "Archery": (183, 179), "Tower": (120, 184), "Monastery": (160, 265), "Fort": (114, 183),
    ]

    let code: String
    let name: String
    let color: TeamColor
    let viewer: Bool
    let map: LocalMap
    let root = SKNode()
    let sim: LocalSim
    /// Chân thành chính (toạ độ kiểu web).
    private(set) var castlePos = CGPoint.zero
    private var used = TileSet()
    private var castle: SKSpriteNode?
    private let label = SKLabelNode()
    private var unitNodes: [Int: UnitNode] = [:]
    private let crown = SKSpriteNode(texture: Art.crown)
    /// Sao của Vua (trên vương miện) và của thành chính (trên mái thành).
    private let kingStars = SKSpriteNode()
    private let castleStars = SKSpriteNode()
    private var kingStarCount = -1
    /// Mã công trình thành chính trong `Town` (để chạm vào thành mở bảng thăng cấp).
    private var castleId = 0
    private let kingBar = HPBar(width: 80, height: 9, color: SKColor(rgb: 0xFFD23F))
    private var pawns: [SKSpriteNode] = []
    private var eliminated = false
    private var clock = 0.0
    private var fight: LocalBattle?
    /// Chỗ dành sẵn cho từng loại công trình (xây dần trong trận).
    private var slots: [BuildingKind: [(col: Int, row: Int)]] = [:]
    private var buildingNodes: [Int: (node: SKNode, level: Int)] = [:]
    private var castleLevel = 1
    private let marker = SKNode()
    /// Chỗ (ô) của từng công trình đã xây, loại và cấp của nó; chỗ còn để dành cho công trình sắp xây.
    private var spotOf: [Int: (col: Int, row: Int)] = [:]
    private var built: [Int: Building] = [:]
    private var freeSlots: [BuildingKind: [(col: Int, row: Int)]] = [:]
    /// Nhà đang được nhấc lên để dời chỗ: chỗ định đặt và đặt được hay không.
    private var lifted: (id: Int, spot: (col: Int, row: Int), ok: Bool)?
    /// Vua đang được chọn để ra lệnh (vẽ vòng dưới chân).
    var kingPicked = false
    /// Chỗ người chơi chỉ cho dân làng tới làm (toạ độ kiểu web); nil = chặt gỗ ở rừng gần thành.
    private(set) var villagerSite: CGPoint?
    private var forestSites: [CGPoint] = []
    private var pawnHome = CGPoint.zero
    private var pawnRand = Mulberry32(1)
    var castleBuildingId: Int { castleId }

    init?(code: String, name: String, color: TeamColor, viewer: Bool) {
        guard let m = LocalMaps.all[code] else { return nil }
        self.code = code
        self.name = name
        self.color = color
        self.viewer = viewer
        map = m
        let seed = codeSeed(code)
        sim = LocalSim(
            grid: SimGrid(cols: m.cols, rows: m.rows,
                          step: { m.step($0, $1, $2, $3) },
                          own: { m.ownerAt($0, $1) == .own && m.walkable($0, $1) }),
            castle: m.capital, rand: Mulberry32(seed + 9))
        drawTerrain()
        drawTown(Mulberry32(seed + 1))
        drawNature(Mulberry32(seed + 2))
        addWorkers(Mulberry32(seed + 3))
        addGoblinCamps(Mulberry32(seed + 4))
        let kingRand = Mulberry32(seed + 5)
        sim.addKing(SoldierType.allCases[Int(kingRand.next() * 3)], strength: 100)
        crown.zPosition = 2000
        root.addChild(crown)
        kingStars.zPosition = 2001
        root.addChild(kingStars)
        kingBar.zPosition = 1990
        root.addChild(kingBar)
        setSoldiers(Economy())
    }

    var width: CGFloat { CGFloat(map.cols) * LocalView.tile }
    var height: CGFloat { CGFloat(map.rows) * LocalView.tile }

    // MARK: - Toạ độ

    @inline(__always) func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: -y) }
    /// Tâm ô (kiểu web).
    func tileXY(_ c: Int, _ r: Int) -> CGPoint { CGPoint(x: CGFloat(c) * 64 + 32, y: CGFloat(r) * 64 + 32) }
    /// Giữa cạnh dưới ô (chân công trình).
    func at(_ c: Int, _ r: Int) -> CGPoint { CGPoint(x: CGFloat(c) * 64 + 32, y: CGFloat(r + 1) * 64) }

    /// Ảnh đứng yên. `origin` như bản web (0.5, 0.9 = chân ảnh); `depth` mặc định = y.
    @discardableResult
    private func still(_ tex: SKTexture, _ x: CGFloat, _ y: CGFloat, origin: CGPoint = CGPoint(x: 0.5, y: 0.5), scale: CGFloat = 1, depth: CGFloat? = nil, in parent: SKNode? = nil) -> SKSpriteNode {
        let n = SKSpriteNode(texture: tex)
        n.anchorPoint = CGPoint(x: origin.x, y: 1 - origin.y)
        n.position = pt(x, y)
        n.setScale(scale)
        n.zPosition = (depth ?? y) / 10
        (parent ?? root).addChild(n)
        return n
    }

    private func path(_ p: String) -> SKTexture { Art.texture(p) }

    // MARK: - Mặt đất, biên giới

    @discardableResult
    private func tileNode(_ sheet: String, _ index: Int, _ c: Int, _ r: Int, z: CGFloat) -> SKSpriteNode {
        let n = SKSpriteNode(texture: Art.frame("free/Terrain/Tileset/\(sheet).png", cols: tilesetCols, rows: 6, index: index))
        n.size = CGSize(width: 64, height: 64)
        n.position = pt(tileXY(c, r).x, tileXY(c, r).y)
        n.zPosition = z
        root.addChild(n)
        return n
    }

    private func drawTerrain() {
        let m = map
        func mask(_ f: (Int, Int) -> Bool, _ c: Int, _ r: Int, elevated: Bool = false) -> Int {
            landTileIndex(n: f(c, r - 1), e: f(c + 1, r), s: f(c, r + 1), w: f(c - 1, r), elevated: elevated)
        }
        let ground = { (c: Int, r: Int) in m.isGround(c, r) }
        let high = { (c: Int, r: Int) in m.heightAt(c, r) == .high }
        let mountain = { (c: Int, r: Int) in m.terrainAt(c, r) == .mountain }
        let dry = { (c: Int, r: Int) in m.terrainAt(c, r) == .dry }
        let own = { (c: Int, r: Int) in m.ownerAt(c, r) == .own }
        let lowTint = SKColor(red: 0.87, green: 0.90, blue: 0.84, alpha: 1)
        let team = SKColor(rgb: color.rgb)

        for r in 0..<m.rows {
            for c in 0..<m.cols where ground(c, r) {
                let t = m.terrainAt(c, r)
                let g = tileNode(t == .foreign ? "Tilemap_color5" : "Tilemap_color1", mask(ground, c, r), c, r, z: -100)
                if t == .foreign { g.alpha = 0.6 }
                if !high(c, r) { g.color = lowTint; g.colorBlendFactor = 1 }
                if t == .dry && !high(c, r) {
                    let d = tileNode("Tilemap_color4", mask(dry, c, r), c, r, z: -99)
                    d.color = SKColor(red: 0.96, green: 0.86, blue: 0.68, alpha: 1)
                    d.colorBlendFactor = 0.5
                }
                if t == .mountain {
                    tileNode("Tilemap_color2", mask(mountain, c, r, elevated: true), c, r, z: -96)
                    if !mountain(c, r + 1), r + 1 < m.rows {
                        tileNode("Tilemap_color2", cliffTileIndex(e: mountain(c + 1, r), w: mountain(c - 1, r)), c, r + 1, z: -97)
                    }
                }
                if high(c, r) {
                    tileNode("Tilemap_color1", mask(high, c, r, elevated: true), c, r, z: -98)
                    if r + 1 < m.rows, !high(c, r + 1) {
                        if m.heightAt(c, r + 1) == .stairs {
                            let s = SKSpriteNode(texture: Art.frame("update010/Terrain/Ground/Tilemap_Elevation.png", cols: 4, rows: 8, index: 31))
                            let p = tileXY(c, r + 1)
                            s.position = pt(p.x, p.y)
                            s.zPosition = -97.5
                            root.addChild(s)
                        } else {
                            tileNode("Tilemap_color1", cliffTileIndex(e: high(c + 1, r), w: high(c - 1, r)), c, r + 1, z: -97.5)
                        }
                    }
                }
                let p = tileXY(c, r)
                if !own(c, r) {
                    // Đất nước khác: phủ tối.
                    let shade = SKSpriteNode(color: SKColor(rgb: 0x18222B), size: CGSize(width: 64, height: 64))
                    shade.alpha = 0.45
                    shade.position = pt(p.x, p.y)
                    shade.zPosition = -90
                    root.addChild(shade)
                    continue
                }
                // Viền biên giới nước mình theo màu đội.
                let sides: [(Int, Int, CGFloat, CGFloat, Bool)] = [(0, -1, 0, -30, true), (0, 1, 0, 30, true), (-1, 0, -30, 0, false), (1, 0, 30, 0, false)]
                for (dc, dr, ox, oy, horizontal) in sides where ground(c + dc, r + dr) && !own(c + dc, r + dr) {
                    let edge = SKSpriteNode(color: team, size: horizontal ? CGSize(width: 64, height: 5) : CGSize(width: 5, height: 64))
                    edge.alpha = 0.9
                    edge.position = pt(p.x + ox, p.y + oy)
                    edge.zPosition = -88
                    root.addChild(edge)
                }
            }
        }
        for b in m.bridges {
            let n = SKSpriteNode(texture: Art.frame("update010/Terrain/Bridge/Bridge_All.png", cols: 3, rows: 4, index: b.vertical ? 6 : 1))
            let p = tileXY(b.col, b.row)
            n.position = pt(p.x, p.y)
            n.zPosition = -95
            root.addChild(n)
        }
    }

    // MARK: - Thành và công trình

    private func idx(_ c: Int, _ r: Int) -> Int { r * map.cols + c }

    private func fits(_ col: Int, _ row: Int, _ w: Int, _ h: Int) -> Bool {
        let c0 = col - w / 2
        let level = map.heightAt(col, row)
        for r in (row - h + 1)...row {
            for c in c0..<(c0 + w) {
                if map.heightAt(c, r) != level { return false }
                if !map.buildable(c, r) || map.bridgeAt(c, r) != nil { return false }
                if map.terrainAt(c, r) == .river { return false }
                if used.contains(idx(c, r)) { return false }
            }
        }
        return true
    }

    private func claim(_ col: Int, _ row: Int, _ w: Int, _ h: Int, pad: Int = 0) {
        let c0 = col - w / 2
        for r in (row - h + 1 - pad)...(row + pad) { for c in (c0 - pad)..<(c0 + w + pad) { used.insert(idx(c, r)) } }
    }

    /// Bóng đổ dẹt dưới chân công trình (2,5D).
    private func dropShadow(_ x: CGFloat, _ y: CGFloat, _ widthTiles: CGFloat, in parent: SKNode? = nil) {
        let s = still(path("free/Terrain/Tileset/Shadow.png"), x + 14, y - 6, depth: -800, in: parent)
        s.xScale = widthTiles * 64 / 150
        s.yScale = 0.32
        s.alpha = 0.75
    }

    private func findSpot(_ w: Int, _ h: Int, _ rand: Mulberry32) -> (col: Int, row: Int)? {
        let cap = map.capital
        var best: (col: Int, row: Int, d: Double)?
        for row in (cap.row - 9)...(cap.row + 10) {
            for col in (cap.col - 10)...(cap.col + 10) where fits(col, row, w, h) {
                let d = hypot(Double(col - cap.col), Double(row - cap.row) * 1.2) + rand.next() * 1.5
                if best == nil || d < best!.d { best = (col, row, d) }
            }
        }
        return best.map { ($0.col, $0.row) }
    }

    private func buildingScale(_ name: String) -> CGFloat {
        let (cw, ch) = LocalView.visible["Castle"]!
        let (w, h) = LocalView.visible[name] ?? (192, 256)
        // Nhà khác ở cấp cao nhất (x1.12) vẫn nhỏ hơn thành chính cấp 1.
        let cap: CGFloat = name.hasPrefix("House") ? 0.72 : 0.8
        return min(cap * ch * LocalView.castleScale / h, cap * cw * LocalView.castleScale / w)
    }

    private func drawTown(_ rand: Mulberry32) {
        let cap = map.capital
        let b = "free/Buildings/\(color.rawValue)_Buildings"
        claim(cap.col, cap.row, 3, 2, pad: 1)
        // Sân trước cổng để trống cho Vua đi dạo và lính hộ tống (7 x 3 ô).
        for r in (cap.row + 1)...(cap.row + 3) { for c in (cap.col - 3)...(cap.col + 3) { used.insert(idx(c, r)) } }
        let p = at(cap.col, cap.row)
        castlePos = p
        dropShadow(p.x, p.y, 3)
        castleEffects(p)
        castle = still(path("\(b)/Castle.png"), p.x, p.y, origin: CGPoint(x: 0.5, y: 0.9), scale: LocalView.castleScale)
        castleTorches(p)
        castleStars.zPosition = 1885
        root.addChild(castleStars)
        placeCastleStars()

        // Dành sẵn chỗ cho mọi công trình có thể xây trong trận (để cây cối, tài nguyên không mọc vào đó).
        let plan: [BuildingKind] = [.house, .barracks, .house, .archery, .house, .tower, .monastery, .fort, .house, .house, .house, .house]
        for kind in plan {
            let fp = LocalView.footprint[LocalView.footKey(kind)]!
            guard let spot = findSpot(fp.0, fp.1, rand) else { continue }
            claim(spot.col, spot.row, fp.0, fp.1, pad: 1)
            slots[kind, default: []].append(spot)
        }

        freeSlots = slots
        updateLabel()
        placeCastleStars()
        label.verticalAlignmentMode = .bottom
        label.zPosition = 1900
        root.addChild(label)
    }

    private func updateLabel() {
        if eliminated {
            setLabel("✗ \(name) · Bị loại", color: SKColor(white: 0.69, alpha: 1))
        } else {
            setLabel("\(viewer ? "★ " : "")\(name)", color: viewer ? SKColor(rgb: 0xFFE066) : .white)
        }
    }

    static func footKey(_ k: BuildingKind) -> String {
        switch k {
        case .castle: return "castle"
        case .house: return "house"
        case .barracks: return "Barracks"
        case .archery: return "Archery"
        case .tower: return "Tower"
        case .monastery: return "Monastery"
        case .fort: return "Fort"
        }
    }

    /// Cỡ thành chính theo cấp: mỗi cấp to thêm 7% (cấp 5 to gấp 1,28 lần cấp 1).
    static func castleScaleAt(_ level: Int) -> CGFloat { castleScale * (1 + 0.07 * CGFloat(max(1, level) - 1)) }

    /// Sao cấp thành (1 đến 5) ngay trên mái thành, tên nước phía trên sao.
    private func placeCastleStars() {
        let s = LocalView.castleScaleAt(castleLevel)
        let roof = castlePos.y - LocalView.visible["Castle"]!.1 * s
        castleStars.texture = Art.stars(castleLevel)
        // Đặt cỡ khi tỉ lệ = 1 (SpriteKit tính size theo tỉ lệ đang có).
        castleStars.setScale(1)
        castleStars.size = castleStars.texture?.size() ?? .zero
        castleStars.setScale(2.6)
        castleStars.anchorPoint = CGPoint(x: 0.5, y: 0)
        castleStars.position = pt(castlePos.x, roof + 10)
        label.position = pt(castlePos.x, roof - 30)
    }

    /// Công trình ở điểm chạm (toạ độ cảnh của bản đồ này): mã công trình trong `Town`, nil nếu không trúng.
    func buildingId(at p: CGPoint) -> Int? {
        if let c = castle, c.frame.insetBy(dx: c.frame.width * 0.08, dy: 0).contains(p) { return castleId }
        for (id, b) in buildingNodes {
            for case let sprite as SKSpriteNode in b.node.children where sprite.texture != nil && sprite.zPosition < 1000 {
                if sprite.frame.contains(p) { return id }
            }
        }
        return nil
    }

    /// Vẽ công trình theo thành phố trong trận: công trình mới hiện ra (có hiệu ứng), lên cấp thì vẽ lại.
    /// Nhà dân cấp 1/2/3 dùng ba kiểu nhà; công trình khác có sao cấp trên mái.
    func syncTown(_ town: Town) {
        castleId = town.buildings.first { $0.kind == .castle }?.id ?? 0
        sim.setKingStars(town.kingStars)
        if town.castleLevel != castleLevel {
            castleLevel = town.castleLevel
            updateLabel()
            // Thành to dần theo cấp (luôn to hơn mọi nhà khác).
            let s = LocalView.castleScaleAt(castleLevel)
            castle?.run(.sequence([.scale(to: s * 1.08, duration: 0.15), .scale(to: s, duration: 0.25)]))
            placeCastleStars()
        }
        // Công trình đã bị phá: gỡ hình, trả chỗ về cho công trình sau.
        let ids = Set(town.buildings.map(\.id))
        for (id, have) in buildingNodes where !ids.contains(id) {
            have.node.removeFromParent()
            buildingNodes[id] = nil
            if let sp = spotOf.removeValue(forKey: id), let b = built.removeValue(forKey: id) { freeSlots[b.kind, default: []].insert(sp, at: 0) }
            if lifted?.id == id { lifted = nil }
        }
        for b in town.buildings where b.kind != .castle {
            built[b.id] = b
            if let have = buildingNodes[b.id], have.level == b.level { continue }
            if lifted?.id == b.id { continue }
            let spot: (col: Int, row: Int)
            if let sp = spotOf[b.id] {
                spot = sp
            } else {
                guard var list = freeSlots[b.kind], !list.isEmpty else { continue }
                spot = list.removeFirst()
                freeSlots[b.kind] = list
                spotOf[b.id] = spot
            }
            let fresh = buildingNodes[b.id] == nil
            buildingNodes[b.id]?.node.removeFromParent()
            let n = drawBuilding(b, at: spot)
            buildingNodes[b.id] = (n, b.level)
            if fresh {
                n.alpha = 0
                n.run(.fadeIn(withDuration: 0.5))
            }
        }
    }

    // MARK: - Dời nhà (giữ rồi kéo)

    private func unclaim(_ col: Int, _ row: Int, _ w: Int, _ h: Int, pad: Int = 0) {
        let c0 = col - w / 2
        for r in (row - h + 1 - pad)...(row + pad) { for c in (c0 - pad)..<(c0 + w + pad) { used.remove(idx(c, r)) } }
    }

    /// Đặt được công trình `id` ở chỗ mới không: đất bằng trong lãnh thổ, không đè công trình, cây, mỏ khác.
    private func canPlace(_ id: Int, _ spot: (col: Int, row: Int)) -> Bool {
        guard let b = built[id], let from = spotOf[id] else { return false }
        let fp = LocalView.footprint[LocalView.footKey(b.kind)]!
        let c0 = spot.col - fp.0 / 2
        guard c0 >= 1, spot.row - fp.1 + 1 >= 1, c0 + fp.0 < map.cols - 1, spot.row < map.rows - 1 else { return false }
        for r in (spot.row - fp.1 + 1)...spot.row {
            for c in c0..<(c0 + fp.0) where map.ownerAt(c, r) != .own || !flat(map.terrainAt(c, r)) { return false }
        }
        unclaim(from.col, from.row, fp.0, fp.1, pad: 1)
        let ok = fits(spot.col, spot.row, fp.0, fp.1)
        claim(from.col, from.row, fp.0, fp.1, pad: 1)
        return ok
    }

    /// Ô đặt công trình khi ngón tay ở điểm `p` (toạ độ cảnh): chân nhà ngay dưới ngón tay.
    private func spotUnder(_ p: CGPoint, _ kind: BuildingKind) -> (col: Int, row: Int) {
        let fp = LocalView.footprint[LocalView.footKey(kind)]!
        return (Int(floor(p.x / 64)), Int(floor(-p.y / 64)) + fp.1 / 2 + 1)
    }

    /// Nhấc nhà lên (mờ đi) để kéo.
    func beginMove(_ id: Int) -> Bool {
        guard let n = buildingNodes[id]?.node, let sp = spotOf[id] else { return false }
        n.alpha = 0.75
        n.zPosition = 5
        lifted = (id, sp, true)
        return true
    }

    func dragMove(_ id: Int, to p: CGPoint) {
        guard let n = buildingNodes[id]?.node, let b = built[id], let from = spotOf[id] else { return }
        let spot = spotUnder(p, b.kind)
        let q0 = at(from.col, from.row), q1 = at(spot.col, spot.row)
        n.position = CGPoint(x: q1.x - q0.x, y: -(q1.y - q0.y))
        let ok = (spot == from) || canPlace(id, spot)
        for case let sp as SKSpriteNode in n.children where sp.texture != nil {
            sp.color = SKColor(rgb: 0xE2504C)
            sp.colorBlendFactor = ok ? 0 : 0.6
        }
        lifted = (id, spot, ok)
    }

    /// Thả nhà: đặt được thì dời hẳn sang chỗ mới, không thì về chỗ cũ. Trả về false nếu không đặt được.
    func endMove(_ id: Int, at p: CGPoint) -> Bool {
        dragMove(id, to: p)
        guard let l = lifted, l.id == id, let b = built[id], let from = spotOf[id] else {
            cancelMove(id)
            return false
        }
        lifted = nil
        if !l.ok || l.spot == from {
            redraw(b, at: from)
            return l.ok
        }
        let fp = LocalView.footprint[LocalView.footKey(b.kind)]!
        unclaim(from.col, from.row, fp.0, fp.1, pad: 1)
        claim(l.spot.col, l.spot.row, fp.0, fp.1, pad: 1)
        spotOf[id] = l.spot
        redraw(b, at: l.spot)
        return true
    }

    func cancelMove(_ id: Int) {
        lifted = nil
        if let b = built[id], let from = spotOf[id] { redraw(b, at: from) }
    }

    private func redraw(_ b: Building, at spot: (col: Int, row: Int)) {
        buildingNodes[b.id]?.node.removeFromParent()
        let n = drawBuilding(b, at: spot)
        buildingNodes[b.id] = (n, b.level)
        n.alpha = 0.6
        n.run(.fadeIn(withDuration: 0.2))
    }

    private func drawBuilding(_ b: Building, at spot: (col: Int, row: Int)) -> SKNode {
        let n = SKNode()
        root.addChild(n)
        let fp = LocalView.footprint[LocalView.footKey(b.kind)]!
        let q = at(spot.col, spot.row)
        var x = q.x
        let img: String
        switch b.kind {
        case .house: img = "House\(min(3, b.level))"
        case .barracks: img = "Barracks"
        case .archery: img = "Archery"
        case .tower: img = "Tower"
        case .monastery: img = "Monastery"
        case .fort: img = "Fort"
        case .castle: img = "Castle"
        }
        if b.kind == .house {
            // Nhà ở hai ô bên trái, ô bên phải là bếp.
            x = q.x - 32
            dropShadow(x, q.y, 1.5, in: n)
            kitchen(houseX: x, x: q.x + 64 * 0.7, y: q.y, Mulberry32(codeSeed(code) &+ 17 &* (b.id + 1)), in: n)
        } else {
            dropShadow(x, q.y, CGFloat(fp.0), in: n)
        }
        let sc = buildingScale(img) * (b.kind == .house ? 1 : 1 + 0.06 * CGFloat(b.level - 1))
        let sprite = still(path(LocalView.buildingImage(b.kind, b.level, color)), x, q.y, origin: CGPoint(x: 0.5, y: 0.92), scale: sc, in: n)
        if b.kind == .fort && color == .black {
            sprite.color = SKColor(white: 0.25, alpha: 1)
            sprite.colorBlendFactor = 0.55
        }
        // Sao cấp (pixel) sát mái: phần có hình của ảnh, không theo khung ảnh có viền trống.
        let stars = SKSpriteNode(texture: Art.stars(b.level))
        stars.anchorPoint = CGPoint(x: 0.5, y: 0)
        stars.setScale(1.6)
        let visibleH = (LocalView.visible[img]?.1 ?? sprite.size.height / sc) * sc
        stars.position = pt(x, q.y - visibleH * 0.92 - 4)
        stars.zPosition = 1880
        n.addChild(stars)
        return n
    }

    /// Ảnh công trình theo màu đội (Đồn gác dùng tháp của bộ Knights; đội đen dùng tháp xanh tô tối).
    static func buildingImage(_ kind: BuildingKind, _ level: Int, _ color: TeamColor) -> String {
        switch kind {
        case .fort: return "update010/Factions/Knights/Buildings/Tower/Tower_\(color == .black ? "Blue" : color.rawValue).png"
        case .house: return "free/Buildings/\(color.rawValue)_Buildings/House\(max(1, min(3, level))).png"
        case .castle: return "free/Buildings/\(color.rawValue)_Buildings/Castle.png"
        case .barracks: return "free/Buildings/\(color.rawValue)_Buildings/Barracks.png"
        case .archery: return "free/Buildings/\(color.rawValue)_Buildings/Archery.png"
        case .tower: return "free/Buildings/\(color.rawValue)_Buildings/Tower.png"
        case .monastery: return "free/Buildings/\(color.rawValue)_Buildings/Monastery.png"
        }
    }

    private func setLabel(_ text: String, color: SKColor) {
        label.attributedText = NSAttributedString(string: text, attributes: [
            .font: UIFont.systemFont(ofSize: 34, weight: .heavy),
            .foregroundColor: color,
            .strokeColor: SKColor(rgb: 0x1B1B1B),
            .strokeWidth: -7,
        ])
    }

    /// Quầng sáng màu đội nhấp nháy dưới thành và hạt lấp lánh bay lên quanh thành.
    private func castleEffects(_ p: CGPoint) {
        let glow = SKSpriteNode(texture: Art.glow)
        glow.color = SKColor(rgb: color.rgb)
        glow.colorBlendFactor = 1
        glow.blendMode = .add
        glow.position = pt(p.x, p.y - 20)
        glow.xScale = 1.25
        glow.yScale = 0.6
        glow.alpha = 0.55
        glow.zPosition = -85
        root.addChild(glow)
        let up = SKAction.group([.fadeAlpha(to: 0.25, duration: 1.4), .scaleX(to: 1.45, y: 0.7, duration: 1.4)])
        let down = SKAction.group([.fadeAlpha(to: 0.55, duration: 1.4), .scaleX(to: 1.25, y: 0.6, duration: 1.4)])
        up.timingMode = .easeInEaseOut
        down.timingMode = .easeInEaseOut
        glow.run(.repeatForever(.sequence([up, down])))

        let e = SKEmitterNode()
        e.particleTexture = Art.spark
        e.particleBirthRate = 7
        e.particleLifetime = 2.1
        e.particleLifetimeRange = 1
        e.particlePositionRange = CGVector(dx: 220, dy: 50)
        e.emissionAngle = .pi / 2
        e.emissionAngleRange = 0.4
        e.particleSpeed = 30
        e.particleSpeedRange = 24
        e.particleScale = 0.9
        e.particleScaleSpeed = -0.38
        e.particleAlpha = 0.95
        e.particleAlphaSpeed = -0.45
        e.particleColor = SKColor(rgb: 0xFFE066)
        e.particleColorBlendFactor = 1
        e.particleColorSequence = SKKeyframeSequence(keyframeValues: [SKColor(rgb: 0xFFF3B0), SKColor(rgb: 0xFFE066), SKColor(rgb: color.rgb)], times: [0, 0.5, 1])
        e.particleBlendMode = .add
        e.position = pt(p.x, p.y - 30)
        e.zPosition = (p.y + 5) / 10
        e.advanceSimulationTime(2)
        root.addChild(e)
    }

    /// Hai đuốc lửa trên tường sát hai bên cổng thành.
    private func castleTorches(_ p: CGPoint) {
        let fire = Art.strip("update010/Effects/Fire/Fire.png", size: 128)
        for side: CGFloat in [-1, 1] {
            let f = still(fire[0], p.x + side * 42 * LocalView.castleScale, p.y - 14 * LocalView.castleScale,
                          origin: CGPoint(x: 0.5, y: 0.9), scale: 0.2, depth: p.y + 6)
            Art.animate(f, fire, fps: 10, start: side < 0 ? 0 : 3)
        }
    }

    /// Khu bếp cạnh nhà dân: đống thịt (hoặc gỗ), bí ngô, bếp lửa, khói bốc lên từ mái.
    private func kitchen(houseX: CGFloat, x: CGFloat, y: CGFloat, _ rand: Mulberry32, in parent: SKNode) {
        let fy = y - 64 * 0.35
        still(path(rand.next() < 0.6 ? "update010/Resources/Resources/M_Idle.png" : "update010/Resources/Resources/W_Idle.png"), x - 6, fy - 4, scale: 0.42, in: parent)
        still(path("update010/Deco/12.png"), x + 18, y - 8, in: parent)
        let fire = Art.strip("update010/Effects/Fire/Fire.png", size: 128)
        let f = still(fire[0], x + 2, y + 2, origin: CGPoint(x: 0.5, y: 0.9), scale: 0.26, in: parent)
        Art.animate(f, fire, fps: 10, start: rand.int(7))
        let smokeFrames = Art.strip("free/Particle_FX/Dust_01.png", size: 64)
        let sy = y - 108
        let smoke = still(smokeFrames[0], houseX + 14, sy, scale: 0.7, depth: y + 1, in: parent)
        smoke.alpha = 0.85
        Art.animate(smoke, smokeFrames, fps: 8, start: rand.int(8))
        let start = smoke.position
        let rise = SKAction.group([.moveBy(x: 0, y: 46, duration: 2.2), .fadeOut(withDuration: 2.2), .scale(to: 1.2, duration: 2.2)])
        let reset = SKAction.group([.move(to: start, duration: 0), .fadeAlpha(to: 0.85, duration: 0), .scale(to: 0.7, duration: 0)])
        smoke.run(.sequence([.wait(forDuration: rand.next() * 1.5), .repeatForever(.sequence([rise, reset]))]))
    }

    // MARK: - Thiên nhiên và tài nguyên

    private func tree(_ x: CGFloat, _ y: CGFloat, _ scale: CGFloat, _ rand: Mulberry32) {
        let i = 1 + rand.int(4)
        let frames = Art.strip("free/Terrain/Resources/Wood/Trees/Tree\(i).png", size: 192)
        let frame = rand.int(6) % frames.count
        let n = still(frames[frame], x, y, origin: CGPoint(x: 0.5, y: 0.9), scale: scale)
        // Một phần cây đung đưa, còn lại đứng yên cho nhẹ máy.
        if rand.next() < 0.25 { Art.animate(n, frames, fps: 7, start: frame) }
    }

    private func drawNature(_ rand: Mulberry32) {
        let m = map
        for r in 0..<m.rows {
            for c in 0..<m.cols {
                let i = idx(c, r)
                if used.contains(i) || m.bridgeAt(c, r) != nil { continue }
                let h = m.heightAt(c, r)
                if h == .cliff || h == .stairs { continue }
                let t = m.terrainAt(c, r)
                if t.isWater || t == .foreign { continue }
                let p = tileXY(c, r)
                let jitter = { CGFloat((rand.next() - 0.5) * 44) }
                let density = m.treesAt(c, r)
                if t == .forest {
                    let n = 1 + Int((Double(density) / 3).rounded())
                    for _ in 0..<n { tree(p.x + jitter(), p.y + jitter(), CGFloat(0.5 + rand.next() * 0.15), rand) }
                    continue
                }
                if t == .mountain {
                    let roll = rand.next()
                    if roll < 0.12 {
                        still(path("free/Terrain/Resources/Gold/Gold_Stones/Gold_Stone_\(1 + rand.int(6)).png"), p.x, p.y, scale: 0.55, depth: p.y + 10)
                    } else if roll < 0.45 {
                        still(path("free/Terrain/Decorations/Rocks/Rock\(1 + rand.int(4)).png"), p.x + jitter(), p.y + jitter())
                    }
                    if rand.next() < Double(density) / 12 { tree(p.x + jitter(), p.y + jitter(), 0.45, rand) }
                    continue
                }
                if t == .dry && rand.next() < 0.03 {
                    still(path("free/Terrain/Decorations/Rocks/Rock\(1 + rand.int(4)).png"), p.x + jitter(), p.y + jitter())
                }
            }
        }
        drawResources(rand)
        addHerds(rand)
    }

    /// Vùng giữa màn hình mặc định quanh thành (cột ±5, hàng -6..+8) để trống cho xây dựng.
    private func inCore(_ dc: Int, _ dr: Int) -> Bool { abs(dc) <= 5 && dr >= -6 && dr <= 8 }

    private func flat(_ t: Terrain) -> Bool { t == .plain || t == .steppe || t == .dry }

    private func freeSpots(_ ok: (Int, Int) -> Bool) -> [(c: Int, r: Int)] {
        let m = map, cap = m.capital
        var out: [(c: Int, r: Int)] = []
        for r in 1..<(m.rows - 1) {
            for c in 1..<(m.cols - 1) {
                if used.contains(idx(c, r)) || m.bridgeAt(c, r) != nil || !m.buildable(c, r) { continue }
                if !flat(m.terrainAt(c, r)) || inCore(c - cap.col, r - cap.row) { continue }
                if ok(c, r) { out.append((c, r)) }
            }
        }
        return out
    }

    private func pick(_ spots: [(c: Int, r: Int)], _ n: Int, _ gap: Double, _ rand: Mulberry32) -> [(c: Int, r: Int)] {
        var out: [(c: Int, r: Int)] = []
        var tries = 0
        while tries < 300 && out.count < n && !spots.isEmpty {
            tries += 1
            let s = spots[Int(rand.next() * Double(spots.count))]
            if out.contains(where: { hypot(Double($0.c - s.c), Double($0.r - s.r)) < gap }) { continue }
            out.append(s)
        }
        return out
    }

    private func free(_ c: Int, _ r: Int) -> Bool {
        let m = map
        guard c >= 0, r >= 0, c < m.cols, r < m.rows else { return false }
        return !used.contains(idx(c, r)) && m.bridgeAt(c, r) == nil && m.buildable(c, r) && flat(m.terrainAt(c, r))
            && !inCore(c - m.capital.col, r - m.capital.row)
    }

    /// Mỏ vàng (kèm đá vàng, túi vàng), gỗ (gốc cây, đống gỗ ở bìa rừng), đống thịt, ruộng bí có bù nhìn,
    /// biển chỉ đường, trang trí nhỏ. Tài nguyên lớn nằm ngoài vùng giữa để trống cho xây.
    private func drawResources(_ rand: Mulberry32) {
        let m = map, cap = m.capital
        func near(_ c: Int, _ r: Int, _ t: Terrain, _ d: Int) -> Bool {
            for dr in -d...d { for dc in -d...d where m.terrainAt(c + dc, r + dr) == t { return true } }
            return false
        }
        let view = { (c: Int, r: Int) in abs(c - cap.col) <= 6 && r - cap.row >= -11 && r - cap.row <= 13 }
        func put(_ c: Int, _ r: Int, _ p: String, _ scale: CGFloat = 1, _ dx: CGFloat = 0, _ dy: CGFloat = 0) {
            let q = tileXY(c, r)
            still(path(p), q.x + dx, q.y + dy, origin: CGPoint(x: 0.5, y: 0.8), scale: scale)
        }
        let rnd = { CGFloat(rand.next() - 0.5) }

        // Mỏ vàng: 2 mỏ, một trong khung nhìn mặc định nếu được, một gần núi.
        let mineSpots = freeSpots { c, r in [0, 1].allSatisfy { dc in [0, -1].allSatisfy { dr in self.free(c + dc, r + dr) } } }
        var mines = pick(mineSpots.filter { view($0.c, $0.r) }, 1, 0, rand) + pick(mineSpots.filter { near($0.c, $0.r, .mountain, 3) }, 1, 0, rand)
        mines = Array(mines.prefix(2))
        if mines.count < 2 { mines += pick(mineSpots, 2 - mines.count, 6, rand) }
        for k in mines {
            let q = tileXY(k.c, k.r)
            let mx = q.x + 32
            dropShadow(mx, q.y + 32, 2)
            still(path("update010/Resources/Gold_Mine/GoldMine_Active.png"), mx, q.y + 32, origin: CGPoint(x: 0.5, y: 0.92), scale: 0.8)
            for dc in [0, 1] { for dr in [0, -1] { used.insert(idx(k.c + dc, k.r + dr)) } }
            let around = freeSpots { c, r in abs(c - k.c) <= 2 && abs(r - k.r) <= 2 }
            for s in pick(around, 3, 1, rand) {
                let bag = rand.next() < 0.3
                put(s.c, s.r, bag ? "update010/Resources/Resources/G_Idle.png" : "free/Terrain/Resources/Gold/Gold_Stones/Gold_Stone_\(1 + rand.int(6)).png",
                    rand.next() < 0.3 ? 0.45 : 0.5, rnd() * 20)
                used.insert(idx(s.c, s.r))
            }
        }

        // Gỗ: gốc cây và đống gỗ ở bìa rừng.
        for s in pick(freeSpots { near($0, $1, .forest, 1) }, 10, 2, rand) {
            if rand.next() < 0.55 {
                put(s.c, s.r, "free/Terrain/Resources/Wood/Trees/Stump_\(1 + rand.int(4)).png", 0.5, rnd() * 30, 10)
            } else {
                put(s.c, s.r, "update010/Resources/Resources/W_Idle.png", 0.5, rnd() * 30)
            }
            used.insert(idx(s.c, s.r))
        }
        for s in pick(freeSpots(view), 2, 4, rand) { put(s.c, s.r, "update010/Resources/Resources/W_Idle.png", 0.5) }

        // Thịt: đống thịt ở đồng cỏ.
        for s in pick(freeSpots { m.terrainAt($0, $1) != .dry }, 4, 5, rand) {
            put(s.c, s.r, "update010/Resources/Resources/M_Idle.png", 0.5)
            used.insert(idx(s.c, s.r))
        }

        // Ruộng bí có bù nhìn.
        for f in pick(freeSpots { c, r in view(c, r) && [-1, 0, 1].allSatisfy { self.free(c + $0, r) } }, 1, 0, rand) {
            put(f.c, f.r, "update010/Deco/18.png", 0.55, 0, -6)
            for d in [-1, 1] {
                put(f.c + d, f.r, rand.next() < 0.5 ? "update010/Deco/13.png" : "update010/Deco/12.png", 1, rnd() * 16, 8)
                put(f.c + d, f.r, "update010/Deco/12.png", 0.8, rnd() * 30, -18)
            }
            for d in [-1, 0, 1] { used.insert(idx(f.c + d, f.r)) }
        }

        // Biển chỉ đường.
        for s in pick(freeSpots(view), 1, 0, rand) { put(s.c, s.r, "update010/Deco/17.png", 0.7) }

        // Trang trí nhỏ rải khắp nơi: nấm, bụi, cỏ, đá nhỏ.
        let small = [1, 2, 3, 4, 5, 7, 8, 9, 10, 11]
        for r in 1..<(m.rows - 1) {
            for c in 1..<(m.cols - 1) {
                if used.contains(idx(c, r)) || m.bridgeAt(c, r) != nil || !m.walkable(c, r) { continue }
                let t = m.terrainAt(c, r)
                if !flat(t) && t != .forest { continue }
                let prob = inCore(c - cap.col, r - cap.row) ? 0.04 : t == .forest ? 0.12 : 0.08
                if rand.next() >= prob { continue }
                let q = tileXY(c, r)
                let dx = rnd() * 44, dy = rnd() * 44
                let k = small[Int(rand.next() * Double(small.count))]
                still(path(String(format: "update010/Deco/%02d.png", k)), q.x + dx, q.y + dy, origin: CGPoint(x: 0.5, y: 0.8))
            }
        }
    }

    /// Vài đàn cừu (ba kiểu) thả trên đồng cỏ, cách xa thành.
    private func addHerds(_ rand: Mulberry32) {
        let m = map, cap = m.capital
        var spots: [(c: Int, r: Int)] = []
        for r in 1..<(m.rows - 1) {
            for c in 1..<(m.cols - 1) {
                let t = m.terrainAt(c, r)
                if used.contains(idx(c, r)) || (t != .plain && t != .steppe) || !m.buildable(c, r) { continue }
                if hypot(Double(c - cap.col), Double(r - cap.row)) < 6 { continue }
                spots.append((c, r))
            }
        }
        var herds: [(c: Int, r: Int)] = []
        let seen = spots.filter { abs($0.c - cap.col) <= 6 && ($0.r - cap.row <= -7 || $0.r - cap.row >= 9) && abs($0.r - cap.row) <= 12 }
        if !seen.isEmpty { herds.append(seen[Int(rand.next() * Double(seen.count))]) }
        var tries = 0
        while tries < 200 && herds.count < 5 && !spots.isEmpty {
            tries += 1
            let s = spots[Int(rand.next() * Double(spots.count))]
            if herds.contains(where: { hypot(Double($0.c - s.c), Double($0.r - s.r)) < 6 }) { continue }
            herds.append(s)
        }
        for h in herds { for _ in 0..<(3 + rand.int(3)) { sim.addSheep(h.c, h.r) } }
    }

    /// Hai trại quái (goblin) ở rìa lãnh thổ, xa thành, mỗi trại 3 con.
    private func addGoblinCamps(_ rand: Mulberry32) {
        let m = map, cap = m.capital
        var spots: [(c: Int, r: Int, score: Double)] = []
        for r in 2..<(m.rows - 1) {
            for c in 1..<(m.cols - 1) {
                if used.contains(idx(c, r)) || !m.buildable(c, r) || m.terrainAt(c, r) == .forest { continue }
                let d = hypot(Double(c - cap.col), Double(r - cap.row))
                if d < 7 || d > 13 { continue }
                if inCore(c - cap.col, r - cap.row) { continue }
                var forest = 0
                for dr in -2...2 { for dc in -2...2 where m.terrainAt(c + dc, r + dr) == .forest { forest += 1 } }
                spots.append((c, r, Double(forest) + rand.next() * 3))
            }
        }
        spots.sort { $0.score > $1.score }
        var camps: [(c: Int, r: Int)] = []
        for s in spots {
            if camps.count >= 2 { break }
            if camps.contains(where: { hypot(Double($0.c - s.c), Double($0.r - s.r)) < 8 }) { continue }
            camps.append((s.c, s.r))
        }
        for k in camps {
            let q = tileXY(k.c, k.r)
            still(path("update010/Factions/Goblins/Buildings/Wood_House/Goblin_House.png"), q.x, q.y + 32, origin: CGPoint(x: 0.5, y: 0.9))
            used.insert(idx(k.c, k.r))
            still(path("update010/Deco/16.png"), q.x - 58, q.y + 20, origin: CGPoint(x: 0.5, y: 0.9), scale: 0.8)
            still(path("update010/Deco/14.png"), q.x + 46, q.y + 40)
            still(path("update010/Deco/15.png"), q.x - 20, q.y + 54)
            for _ in 0..<3 { sim.addGoblin(k.c, k.r + 1) }
        }
    }

    /// Dân làng đi chặt gỗ ở khu rừng gần thành rồi mang về. Số dân theo kinh tế (`setVillagers`):
    /// mỗi cấp nhà dân có một dân.
    private func addWorkers(_ rand: Mulberry32) {
        let m = map, cap = m.capital
        var forests: [(c: Int, r: Int, d: Double)] = []
        for r in 0..<m.rows {
            for c in 0..<m.cols where m.treesAt(c, r) >= 4 && m.ownerAt(c, r) == .own && m.walkable(c, r) {
                forests.append((c, r, hypot(Double(c - cap.col), Double(r - cap.row))))
            }
        }
        forests.sort { $0.d < $1.d }
        forestSites = forests.prefix(12).enumerated().filter { $0.offset % 2 == 0 }.map { tileXY($0.element.c, $0.element.r) }
        pawnHome = castlePos
        pawnRand = rand
    }

    /// Đồng bộ số dân làng đang đi lại trên bản đồ.
    func setVillagers(_ n: Int) {
        let want = eliminated ? 0 : max(0, min(24, n))
        while pawns.count < want { addPawn(pawns.count) }
        while pawns.count > want { pawns.removeLast().removeFromParent() }
    }

    private func addPawn(_ k: Int) {
        let idle = Art.unit(color, "Pawn", "idle")
        let pawn = SKSpriteNode(texture: idle.frames[0])
        pawn.setScale(0.8)
        pawn.position = pt(pawnHome.x + CGFloat(pawnRand.next() - 0.5) * 100, pawnHome.y + 40)
        root.addChild(pawn)
        pawns.append(pawn)
        Art.animate(pawn, idle.frames, fps: idle.fps, start: k)
        pawn.run(.wait(forDuration: Double(k % 4) * 0.7)) { [weak self, weak pawn] in
            guard let self, let pawn else { return }
            self.walk(pawn, k, toSite: true)
        }
    }

    /// Một chuyến đi của dân: tới chỗ làm (rừng, hoặc chỗ người chơi chỉ) rồi về thành, lặp lại.
    private func walk(_ pawn: SKSpriteNode, _ k: Int, toSite: Bool) {
        guard pawn.parent != nil else { return }
        let run = Art.unit(color, "Pawn", "run"), idle = Art.unit(color, "Pawn", "idle")
        let site = villagerSite ?? (forestSites.isEmpty ? pawnHome : forestSites[k % forestSites.count])
        let spread: CGFloat = villagerSite == nil ? 40 : 90
        let to = toSite
            ? CGPoint(x: site.x + CGFloat(pawnRand.next() - 0.5) * spread, y: site.y + 20 + CGFloat(pawnRand.next() - 0.5) * spread * 0.5)
            : CGPoint(x: pawnHome.x + CGFloat(pawnRand.next() - 0.5) * 120, y: pawnHome.y + 40)
        let dest = pt(to.x, to.y)
        pawn.xScale = (dest.x < pawn.position.x ? -1 : 1) * 0.8
        Art.animate(pawn, run.frames, fps: run.fps)
        let d = hypot(dest.x - pawn.position.x, dest.y - pawn.position.y)
        pawn.run(.move(to: dest, duration: max(0.6, Double(d) / 110))) { [weak self, weak pawn] in
            guard let self, let pawn else { return }
            Art.animate(pawn, idle.frames, fps: idle.fps)
            pawn.run(.wait(forDuration: 1.2 + self.pawnRand.next() * 1.5)) { [weak self, weak pawn] in
                guard let self, let pawn else { return }
                self.walk(pawn, k, toSite: !toSite)
            }
        }
    }

    /// Người chơi chỉ chỗ cho dân làng tới làm (toạ độ cảnh của bản đồ này).
    func sendVillagers(at p: CGPoint) -> Bool {
        let c = Int(floor(p.x / 64)), r = Int(floor(-p.y / 64))
        guard c >= 0, r >= 0, c < map.cols, r < map.rows, map.walkable(c, r), map.ownerAt(c, r) == .own, !pawns.isEmpty else { return false }
        villagerSite = tileXY(c, r)
        for (k, pawn) in pawns.enumerated() {
            pawn.removeAllActions()
            walk(pawn, k, toSite: true)
        }
        showMarker(CGPoint(x: CGFloat(c) * 64 + 32, y: CGFloat(r) * 64 + 40))
        return true
    }

    /// Dân làng về chặt gỗ ở rừng gần thành như cũ.
    func freeVillagers() { villagerSite = nil }

    /// Người chơi ra lệnh cho Vua đi tới chỗ chạm.
    func commandKing(at p: CGPoint) -> Bool {
        let c = Int(floor(p.x / 64)), r = Int(floor(-p.y / 64))
        guard c >= 0, r >= 0, c < map.cols, r < map.rows, sim.commandKing(to: (c, r)) else { return false }
        showMarker(CGPoint(x: CGFloat(c) * 64 + 32, y: CGFloat(r) * 64 + 40))
        return true
    }

    // MARK: - Lính, Vua (vẽ theo mô phỏng)

    /// Số lính từng loại theo kinh tế của nước.
    /// Đồng bộ số lính với kinh tế. Lính mới có sao theo cấp công trình ra loại lính đó (`town`).
    func setSoldiers(_ e: Economy, town: Town? = nil) {
        for t in SoldierType.allCases {
            let want = eliminated ? 0 : e.count(t)
            var have = sim.soldiers.filter { $0.type == t }.count
            while have < want { sim.addSoldier(t, stars: town?.stars(for: t) ?? 0); have += 1 }
            while have > want { sim.removeSoldier(t); have -= 1 }
        }
    }

    /// Ra lệnh cho lính đi tới chỗ chạm (toạ độ cảnh SpriteKit của bản đồ này). `type` nil = tất cả.
    @discardableResult
    func command(_ type: SoldierType?, at p: CGPoint) -> Int {
        let c = Int(floor(p.x / 64)), r = Int(floor(-p.y / 64))
        guard c >= 0, r >= 0, c < map.cols, r < map.rows else { return 0 }
        let n = sim.command(type, to: (c, r))
        if n > 0 { showMarker(CGPoint(x: CGFloat(c) * 64 + 32, y: CGFloat(r) * 64 + 40)) }
        return n
    }

    /// Dấu đích đến: lá cờ pixel màu đội cắm xuống chỗ chạm (bay phấp phới), kèm vòng sáng co lại.
    private func showMarker(_ p: CGPoint) {
        marker.removeAllChildren()
        marker.removeAllActions()
        if marker.parent == nil { root.addChild(marker) }
        marker.position = pt(p.x, p.y)
        marker.zPosition = (p.y + 8) / 10
        marker.alpha = 1
        let ring = SKShapeNode(ellipseOf: CGSize(width: 70, height: 30))
        ring.strokeColor = SKColor(rgb: 0xFFE066)
        ring.lineWidth = 4
        ring.fillColor = SKColor(rgb: 0xFFE066, alpha: 0.2)
        ring.setScale(1.8)
        marker.addChild(ring)
        ring.run(.sequence([.scale(to: 1, duration: 0.25), .wait(forDuration: 0.6), .fadeOut(withDuration: 0.4), .removeFromParent()]))
        let frames = Art.flag(color)
        let flag = SKSpriteNode(texture: frames[0])
        flag.anchorPoint = CGPoint(x: 1.0 / 12, y: 0)
        flag.setScale(4)
        flag.position = CGPoint(x: 0, y: 40)
        flag.alpha = 0
        marker.addChild(flag)
        // Cờ cắm từ trên xuống rồi bay.
        flag.run(.group([.fadeIn(withDuration: 0.12), .move(to: .zero, duration: 0.18)]))
        flag.run(.repeatForever(.animate(with: frames, timePerFrame: 0.3)))
    }

    /// Gỡ lá cờ đích đến (bỏ chọn quân).
    func clearMarker() {
        marker.removeAllActions()
        marker.run(.sequence([.fadeOut(withDuration: 0.25), .removeFromParent()]))
    }

    /// Máu và sức mạnh Vua bằng sức mạnh nước.
    func setStrength(_ s: Double) { sim.setKingStrength(s) }

    /// Chạy mô phỏng; vẽ lại nếu đang hiện.
    func update(_ dt: Double, war: Bool, visible: Bool, now: Double, selected: ((SoldierType) -> Bool)? = nil) {
        sim.step(dt, war: war)
        clock = now
        var alive = Set<Int>()
        for u in sim.units {
            alive.insert(u.id)
            let n: UnitNode
            if let have = unitNodes[u.id] {
                n = have
            } else {
                n = UnitNode()
                unitNodes[u.id] = n
                root.addChild(n.node)
            }
            if visible {
                draw(n, u)
                let picked = u.kind == .king ? kingPicked : (u.type.map { selected?($0) ?? false } ?? false)
                n.ring.isHidden = !((u.kind == .soldier || u.kind == .king) && u.state != .dead && picked)
                n.ring.strokeColor = u.order != nil ? SKColor(rgb: 0xFFE066) : .white
                n.ring.setScale(u.kind == .king ? 1.6 : 1)
            }
        }
        for (id, n) in unitNodes where !alive.contains(id) {
            n.node.removeFromParent()
            unitNodes[id] = nil
        }
        guard visible else { return }
        for p in pawns { p.zPosition = -p.position.y / 10 }
        drawKingExtras()
    }

    private func draw(_ n: UnitNode, _ u: SimUnit) {
        let x = CGFloat(u.x) * 64, y = CGFloat(u.y) * 64
        var anim: Art.Anim
        var key: String
        var scale: CGFloat = 0.9
        switch u.kind {
        case .sheep:
            switch u.id % 3 {
            case 0: key = u.moving ? "hsheep-bounce" : "hsheep-idle"
            case 1: key = u.moving ? "sheep-move" : "sheep-graze"
            default: key = u.moving ? "sheep-move" : "sheep"
            }
            anim = Art.creature(key)
            scale = 0.6
        case .goblin:
            key = u.swing > 0 ? "goblin-attack" : u.moving ? "goblin-run" : "goblin-idle"
            anim = Art.creature(key)
            scale = 0.85
        case .soldier, .king:
            let t = (u.type ?? .warrior).rawValue
            let a = u.swing > 0 ? "attack" : u.moving ? "run" : "idle"
            key = "\(t)-\(a)"
            anim = Art.unit(color, t, a)
            if u.type == .lancer { scale = 0.55 }
            if u.kind == .king { scale *= 2 }
        }
        let dead = u.state == .dead
        n.node.isHidden = dead
        if dead { return }
        if n.animKey != key {
            n.animKey = key
            // Đặt cỡ khi tỉ lệ = 1: SpriteKit tính `size` theo tỉ lệ đang có, nếu không Vua (x2) lúc to lúc nhỏ.
            n.sprite.setScale(1)
            n.sprite.size = anim.frames[0].size()
            Art.animate(n.sprite, anim.frames, fps: anim.fps)
        }
        n.node.position = pt(x, y)
        // Hạ được quái thì nhảy lên mừng.
        if u.cheer > 0 { n.node.position.y += CGFloat(sin((0.8 - u.cheer) / 0.8 * .pi)) * 22 }
        // Vua trên tường thành vẽ đè lên thành.
        n.node.zPosition = (u.onWall ? castlePos.y + 3 : y) / 10
        n.sprite.xScale = scale * (u.faceLeft ? -1 : 1)
        n.sprite.yScale = scale
        let hurt = u.kind != .sheep && u.kind != .king && u.hp < u.maxHp
        n.hp.isHidden = !hurt
        if hurt {
            n.hp.fg.color = u.kind == .goblin ? SKColor(rgb: 0xE2504C) : SKColor(rgb: 0x6AD35A)
            n.hp.set(u.hp / u.maxHp)
        }
        n.pk.isHidden = !(u.kind == .soldier && u.pk)
        n.flag.isHidden = true
        // Sao nhỏ trên đầu lính (Vua có sao riêng trên vương miện).
        let st = u.kind == .soldier ? u.stars : 0
        if n.starCount != st {
            n.starCount = st
            n.stars.texture = Art.stars(st)
            // Đặt cỡ khi tỉ lệ = 1 (SpriteKit tính size theo tỉ lệ đang có).
            n.stars.setScale(1)
            n.stars.size = n.stars.texture.map { $0.size() } ?? .zero
            n.stars.setScale(0.9)
            n.stars.isHidden = st == 0
        }
        n.stars.position = CGPoint(x: 0, y: u.type == .lancer ? 50 : 46)
    }

    private func headOffset(_ u: SimUnit, _ scale: CGFloat) -> CGFloat { u.type == .lancer ? 112 * scale : 48 * scale }

    /// Vương miện xoay tròn và thanh máu vàng trên đầu Vua.
    private func drawKingExtras() {
        guard let k = sim.king, k.state != .dead else {
            kingStars.isHidden = true
            crown.isHidden = true
            kingBar.isHidden = true
            return
        }
        crown.isHidden = false
        kingBar.isHidden = false
        let t = clock
        let s: CGFloat = k.type == .lancer ? 1.1 : 1.8
        let x = CGFloat(k.x) * 64, y = CGFloat(k.y) * 64
        let head = y - headOffset(k, s)
        // Vương miện pixel đứng yên (chỉ nhấp nhô nhẹ), không xoay để không lúc to lúc nhỏ.
        crown.setScale(3)
        crown.anchorPoint = CGPoint(x: 0.5, y: 0)
        crown.position = pt(x, head - 12 + CGFloat(sin(t * 3)) * 2)
        if kingStarCount != k.stars {
            kingStarCount = k.stars
            kingStars.texture = Art.stars(k.stars)
            // Đặt cỡ khi tỉ lệ = 1 (SpriteKit tính size theo tỉ lệ đang có).
            kingStars.setScale(1)
            kingStars.size = kingStars.texture.map { $0.size() } ?? .zero
            kingStars.setScale(1.1)
            kingStars.anchorPoint = CGPoint(x: 0.5, y: 0)
        }
        kingStars.isHidden = k.stars == 0
        kingStars.position = CGPoint(x: crown.position.x, y: crown.position.y + 11 * 3 + 3)
        kingBar.position = pt(x - 40, head - 6)
        kingBar.set(k.hp / k.maxHp)
    }

    // MARK: - Trận đánh

    /// Chỗ quân địch tiến vào: mép bản đồ theo hướng tới nước đánh mình (kiểu web).
    func entryPoint(_ dirX: Double, _ dirY: Double) -> CGPoint {
        let len = max(0.0001, hypot(dirX, dirY))
        let dx = dirX / len, dy = dirY / len
        let cap = map.capital
        var best = (c: cap.col, r: cap.row)
        var s = 0.0
        while s < 60 {
            let c = Int((Double(cap.col) + dx * s).rounded()), r = Int((Double(cap.row) + dy * s).rounded())
            if c < 0 || r < 0 || c >= map.cols || r >= map.rows { break }
            if map.walkable(c, r) { best = (c, r) }
            s += 0.5
        }
        return tileXY(best.c, best.r)
    }

    private static let armyTypes = ["Warrior", "Lancer", "Archer"]

    private func soldierSprite(_ color: TeamColor, _ type: String, _ anim: String, at p: CGPoint) -> SKSpriteNode {
        let a = Art.unit(color, type, anim)
        let s = SKSpriteNode(texture: a.frames[0])
        s.setScale(type == "Lancer" ? 0.55 : 0.9)
        s.position = pt(p.x, p.y)
        s.isHidden = true
        Art.animate(s, a.frames, fps: a.fps, start: Int.random(in: 0..<a.frames.count))
        root.addChild(s)
        return s
    }

    /// Quân địch (màu bên tấn công) vào từ mép bản đồ; quân thủ đứng quanh thành.
    func beginBattle(attacker: TeamColor, from dir: (Double, Double)) {
        clearBattle()
        let entry = entryPoint(dir.0, dir.1)
        let home = castlePos
        let attackers = (0..<12).map { soldierSprite(attacker, LocalView.armyTypes[$0 % 3], "run", at: entry) }
        let defenders = (0..<10).map { i -> SKSpriteNode in
            let a = Double(i) / 10 * .pi * 2
            return soldierSprite(color, LocalView.armyTypes[i % 3], "run", at: CGPoint(x: home.x + CGFloat(cos(a)) * 150, y: home.y + 110 + CGFloat(sin(a)) * 70))
        }
        let clash = SKLabelNode(text: "⚔️")
        clash.fontSize = 110
        clash.verticalAlignmentMode = .center
        clash.position = pt(home.x, home.y - 120)
        clash.zPosition = 1950
        clash.isHidden = true
        root.addChild(clash)
        fight = LocalBattle(attackers: attackers, defenders: defenders, entry: entry, clash: clash)
    }

    /// Đặt vị trí quân theo tiến độ lượt đánh (giống updateArmy của bản web).
    func updateBattle(marching: Bool, progress: Double, now t: Double) {
        guard let b = fight else { return }
        let home = castlePos
        let approach = min(1, progress / 0.35)
        for (i, s) in b.attackers.enumerated() {
            s.isHidden = marching
            if marching { continue }
            let ang = Double(i) / Double(b.attackers.count) * .pi * 2 + t * 0.6
            let ringX = home.x + CGFloat(cos(ang) * (120 + 30 * sin(t * 5 + Double(i))))
            let ringY = home.y + 110 + CGFloat(sin(ang) * 70)
            let sx = b.entry.x + CGFloat(i % 4 - 2) * 40 + 20
            let sy = b.entry.y + CGFloat(i / 4 - 1) * 40
            let x = sx + (ringX - sx) * CGFloat(approach), y = sy + (ringY - sy) * CGFloat(approach)
            place(s, x, y)
        }
        for (i, s) in b.defenders.enumerated() {
            s.isHidden = marching
            if marching || approach < 1 { continue }
            let ang = Double(i) / Double(b.defenders.count) * .pi * 2 - t * 0.6
            let x = home.x + CGFloat(cos(ang) * (80 + 25 * sin(t * 6 + Double(i))))
            let y = home.y + 110 + CGFloat(sin(ang) * 50)
            place(s, x, y)
        }
        b.clash.isHidden = marching || approach < 1
        b.clash.setScale(1 + 0.15 * CGFloat(sin(t * 8)))
    }

    private func place(_ s: SKSpriteNode, _ x: CGFloat, _ y: CGFloat) {
        let p = pt(x, y)
        if abs(p.x - s.position.x) > 0.5 { s.xScale = abs(s.xScale) * (p.x < s.position.x ? -1 : 1) }
        s.position = p
        s.zPosition = y / 10
    }

    /// Bên thua ngã rồi mờ dần; bên thắng ở lại chốc lát.
    func endBattle(attackerLost: Bool) {
        guard let b = fight else { return }
        fight = nil
        b.clash.removeFromParent()
        let losers = attackerLost ? b.attackers : b.defenders
        let winners = attackerLost ? b.defenders : b.attackers
        for s in losers { s.run(.sequence([.group([.fadeOut(withDuration: 0.9), .rotate(byAngle: -.pi / 2, duration: 0.9)]), .removeFromParent()])) }
        for s in winners { s.run(.sequence([.wait(forDuration: 1.8), .fadeOut(withDuration: 0.7), .removeFromParent()])) }
    }

    func clearBattle() {
        guard let b = fight else { return }
        fight = nil
        for s in b.attackers + b.defenders { s.removeFromParent() }
        b.clash.removeFromParent()
    }

    func eliminate() {
        eliminated = true
        setSoldiers(Economy())
        sim.removeKing()
        castle?.color = .gray
        castle?.colorBlendFactor = 0.7
        updateLabel()
    }
}

private struct LocalBattle {
    let attackers: [SKSpriteNode]
    let defenders: [SKSpriteNode]
    let entry: CGPoint
    let clash: SKLabelNode
}

/// Một lính / quái / cừu trên bản đồ: hình, thanh máu, dấu chiến đấu.
final class UnitNode {
    let node = SKNode()
    let sprite = SKSpriteNode()
    let hp = HPBar(width: 44, height: 7, color: SKColor(rgb: 0x6AD35A))
    let pk = SKLabelNode(text: "⚔")
    /// Vòng chọn dưới chân (lính đang được chọn để ra lệnh).
    let ring = SKShapeNode(ellipseOf: CGSize(width: 58, height: 24))
    /// Cờ nhỏ trên đầu lính đang theo lệnh.
    let flag = SKLabelNode(text: "🚩")
    /// Sao 1 đến 3 nhỏ trên đầu.
    let stars = SKSpriteNode()
    var starCount = 0
    var animKey = ""

    init() {
        ring.lineWidth = 3
        ring.strokeColor = .white
        ring.fillColor = SKColor(white: 1, alpha: 0.15)
        ring.position = CGPoint(x: 0, y: -26)
        ring.zPosition = -1
        ring.isHidden = true
        node.addChild(ring)
        flag.fontSize = 18
        flag.position = CGPoint(x: 16, y: 58)
        flag.zPosition = 50
        flag.isHidden = true
        node.addChild(flag)
        node.addChild(sprite)
        stars.anchorPoint = CGPoint(x: 0.5, y: 0)
        stars.zPosition = 49
        stars.isHidden = true
        node.addChild(stars)
        hp.position = CGPoint(x: -22, y: 62)
        hp.zPosition = 50
        hp.isHidden = true
        node.addChild(hp)
        pk.fontSize = 22
        pk.fontColor = SKColor(rgb: 0xFFE066)
        pk.position = CGPoint(x: 0, y: 72)
        pk.zPosition = 50
        pk.isHidden = true
        node.addChild(pk)
    }
}

/// Thanh máu: nền tối, phần màu co theo tỉ lệ máu.
final class HPBar: SKNode {
    let fg: SKSpriteNode

    init(width: CGFloat, height: CGFloat, color: SKColor) {
        let bg = SKSpriteNode(color: SKColor(white: 0.07, alpha: 0.85), size: CGSize(width: width, height: height))
        bg.anchorPoint = CGPoint(x: 0, y: 0.5)
        fg = SKSpriteNode(color: color, size: CGSize(width: width - 2, height: height - 2))
        fg.anchorPoint = CGPoint(x: 0, y: 0.5)
        fg.position = CGPoint(x: 1, y: 0)
        fg.zPosition = 0.1
        super.init()
        addChild(bg)
        addChild(fg)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func set(_ f: Double) { fg.xScale = CGFloat(max(0, min(1, f))) }
}

/// Tập ô đã có chỗ (đếm số lần giữ, để dời / phá nhà trả lại đúng các ô của nó).
struct TileSet {
    private var n: [Int: Int] = [:]

    func contains(_ i: Int) -> Bool { (n[i] ?? 0) > 0 }

    mutating func insert(_ i: Int) { n[i, default: 0] += 1 }

    mutating func remove(_ i: Int) {
        guard let v = n[i] else { return }
        n[i] = v > 1 ? v - 1 : nil
    }
}
