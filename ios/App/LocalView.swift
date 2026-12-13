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
    /// Vua to gấp bấy nhiêu lần lính thường (user 2026-12-05: x2, trước là x3).
    static let kingScale: CGFloat = 2
    /// Chân công trình (ô).
    static let footprint: [String: (Int, Int)] = ["castle": (3, 2), "house": (3, 2), "Barracks": (2, 2), "Archery": (2, 2), "Tower": (1, 1), "Monastery": (2, 2), "Fort": (1, 1), "Storage": (2, 2), "Wall": (1, 1), "Gate": (2, 1), "Fortress": (2, 2)]
    /// Phần có hình (px ảnh gốc) của từng công trình, để không công trình nào to hơn thành chính.
    static let visible: [String: (CGFloat, CGFloat)] = [
        "Castle": (312, 208), "House1": (112, 157), "House2": (128, 155), "House3": (122, 135),
        "Barracks": (184, 187), "Archery": (183, 179), "Tower": (120, 184), "Monastery": (160, 265), "Fort": (114, 183), "Storage": (112, 157), "Wall": (64, 64), "Gate": (128, 120), "Fortress": (312, 208),
        // Nước Goblin: tháp gỗ (khung 256 x 192), nhà quái (128 x 192).
        "GTower": (130, 155), "GHouse": (113, 145),
    ]

    let code: String
    let name: String
    private(set) var color: TeamColor
    let viewer: Bool
    let map: LocalMap
    /// Sương mù Thám hiểm của nước này.
    let fog: FogLayer
    let root = SKNode()
    let sim: LocalSim
    /// Chân thành chính (toạ độ kiểu web).
    private(set) var castlePos = CGPoint.zero
    /// Bản đồ này đang hiện trên màn hình (chỉ phát âm thanh của nước đang xem).
    private(set) var onScreen = false
    private let bornAt = ProcessInfo.processInfo.systemUptime
    private var swordFlip = false

    /// Chạy `f` sau `delay` giây (gắn vào gốc bản đồ để hủy theo bản đồ).
    private func run(after delay: Double, _ f: @escaping () -> Void) {
        root.run(.sequence([.wait(forDuration: delay), .run(f)]))
    }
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
    private(set) var castleId = 0
    private let kingBar = HPBar(width: 80, height: 9, color: SKColor(rgb: 0xFFD23F))
    private var eliminated = false
    /// Tên nước thắng khi đây là thuộc địa (nil = không phải thuộc địa).
    private var colonyOwner: String?
    private var clock = 0.0
    private var fight: LocalBattle?
    /// Vua đang dẫn quân đi đánh nước khác: ẩn Vua ở nhà.
    var kingAway = false { didSet { sim.kingAway = kingAway } }
    private let ownRing = RingFX()
    private let guestRing = RingFX()
    private var guestNode: SKSpriteNode?
    private var guestKey = ""
    /// Vua người chơi đang ghé bản đồ này (hành quân sang): vẽ thêm Vua và vòng vũ khí (chỉ là hình).
    var guest: (color: TeamColor, type: SoldierType, stars: Int, ring: Bool)?
    /// Mọi hình của thành chính (bóng, quầng sáng, thành, đuốc) gom chung để dời thành một lần.
    private let castleNode = SKNode()
    /// Ô thành chính đang đứng; chân thành lúc vẽ lần đầu (toạ độ kiểu web).
    private var castleSpot = (col: 0, row: 0)
    private var castleOrigin = CGPoint.zero
    private var castleGlow = SKNode()
    private var castleSparks: SKEmitterNode?
    /// Hiệu ứng thêm theo sao thành (vòng vàng, tia sáng).
    private let castleHalo = SKNode()
    /// Chọn chỗ cho công trình mới khi nó được xây.
    private var slotRand = Mulberry32(1)
    /// Vòng hào quang dưới chân Vua.
    private let aura = SKNode()
    private var auraDrawn = (r: -1.0, type: SoldierType.warrior)
    /// Cấp từng loại lính đã vẽ (để chúc mừng khi nâng cấp).
    private var unitLevelsDrawn: [SoldierType: Int] = [:]
    /// Lần lượt chọn cửa nhà luyện cho lính mới.
    private var doorTurn = 0
    private var liftBase = CGPoint.zero
    private var buildingNodes: [Int: (node: SKNode, level: Int)] = [:]
    /// Phế tích sau trận: nhà đổ giữ chỗ và hình tới hết ván (không gắn với id công trình để id mới không đụng).
    private var ruins: [(node: SKNode, col: Int, row: Int, w: Int, h: Int)] = []
    /// Nhà đang ở trạng thái sập (nhà vẫn còn, hình đổ nát, chờ chủ sửa).
    private var ruinedIds: Set<Int> = []
    private var ruinMarks: [Int: SKNode] = [:]
    /// Nhà đang hiện hư hại (để xoá khi trận kết thúc).
    private var damagedIds: Set<Int> = []
    private var castleLevel = 1
    private let marker = SKNode()
    /// Chỗ (ô) của từng công trình đã xây, loại và cấp của nó; chỗ còn để dành cho công trình sắp xây.
    private var spotOf: [Int: (col: Int, row: Int)] = [:]
    private var built: [Int: Building] = [:]
    /// Nhà đang được nhấc lên để dời chỗ: chỗ định đặt và đặt được hay không.
    private var lifted: (id: Int, spot: (col: Int, row: Int), ok: Bool)?
    /// Vua đang được chọn để ra lệnh (vẽ vòng dưới chân).
    var kingPicked = false
    /// Chỗ người chơi chỉ cho dân làng tới làm (toạ độ kiểu web); nil = chặt gỗ ở rừng gần thành.
    var villagerSite: Pt? { sim.villagerSite }
    /// Dân làng đang được chọn để ra lệnh (vẽ vòng dưới chân).
    var villagersPicked = false
    var castleBuildingId: Int { castleId }

    init?(code: String, name: String, color: TeamColor, viewer: Bool) {
        guard let m = LocalMaps.map(for: code) else { return nil }
        self.code = code
        self.name = name
        self.color = color
        self.viewer = viewer
        map = m
        fog = FogLayer(cols: m.cols, rows: m.rows, cellW: LocalView.tile, cellH: LocalView.tile)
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
        // Nước Goblin là quái cả: không có trại quái hoang (không thì lính quái đánh nhau với quái hoang).
        if color != .goblin { addGoblinCamps(Mulberry32(seed + 4)) }
        let kingRand = Mulberry32(seed + 5)
        sim.addKing(SoldierType.allCases[Int(kingRand.next() * 3)], strength: 100)
        crown.zPosition = 2000
        root.addChild(crown)
        kingStars.zPosition = 2001
        root.addChild(kingStars)
        kingBar.zPosition = 1990
        root.addChild(kingBar)
        aura.zPosition = -80
        root.addChild(aura)
        setSoldiers(Economy())
        root.addChild(fog.node)
        fog.node.position = .zero
    }

    /// Chế độ Thám hiểm (sương mù trên bản đồ nước và bản đồ thế giới). Bật mặc định.
    static var exploring = UserDefaults.standard.object(forKey: "explore") as? Bool ?? true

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
    /// Ô đã có tường hoặc cổng (để tường mới nối tiếp).
    private var wallCells = Set<Int>()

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

    private func findSpot(_ w: Int, _ h: Int, _ rand: Mulberry32, wall: Bool = false) -> (col: Int, row: Int)? {
        let cap = castleSpot
        var best: (col: Int, row: Int, d: Double)?
        for row in 1..<(map.rows - 1) {
            for col in 1..<(map.cols - 1) where inMap(col, row, w, h) && fits(col, row, w, h) && ownLand(col, row, w, h) {
                var d = hypot(Double(col - cap.col), Double(row - cap.row) * 1.2) + rand.next() * 1.5
                if wall {
                    // Tường, cổng thành nối nhau thành vòng quanh thành chính, cách thành chừng 7 ô.
                    d = abs(hypot(Double(col - cap.col), Double(row - cap.row) * 1.2) - 7) + rand.next() * 0.3
                    if wallCells.contains(idx(col + 1, row)) || wallCells.contains(idx(col - 1, row))
                        || wallCells.contains(idx(col, row + 1)) || wallCells.contains(idx(col, row - 1)) { d -= 3 }
                }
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
        castleSpot = (cap.col, cap.row)
        claim(cap.col, cap.row, 3, 2, pad: 0)
        claimYard(castleSpot, true)
        let p = at(cap.col, cap.row)
        castlePos = p
        castleOrigin = p
        root.addChild(castleNode)
        castleHalo.zPosition = (p.y - 2) / 10
        castleNode.addChild(castleHalo)
        dropShadow(p.x, p.y, 3, in: castleNode)
        castleEffects(p)
        // Nước Goblin: thành chính là tháp gỗ quái, phóng to cho bằng thành thường.
        castle = still(path(LocalView.buildingImage(.castle, 1, color)), p.x, p.y, origin: CGPoint(x: 0.5, y: 0.9),
                       scale: LocalView.castleScale * goblinCastleK, in: castleNode)
        castleTorches(p)
        // Cờ đội vẫy ở góc phải mái thành chính: nhận ra nước nào ngay trên bản đồ.
        let frames = Art.flag(color)
        let flag = SKSpriteNode(texture: frames.first)
        flag.name = "castle-flag"
        flag.anchorPoint = CGPoint(x: 1.0 / 12, y: 0)
        flag.setScale(2.2)
        let sc = LocalView.castleScale * goblinCastleK
        let roofY = p.y - LocalView.visible["Castle"]!.1 * LocalView.castleScale * goblinCastleK
        flag.position = CGPoint(x: p.x + LocalView.visible["Castle"]!.0 * sc * 0.3, y: roofY)
        flag.zPosition = (p.y - 1) / 10
        castleNode.addChild(flag)
        flag.run(.repeatForever(.animate(with: frames, timePerFrame: 0.3)))
        castleStars.zPosition = 1885
        root.addChild(castleStars)
        // Chỗ cho công trình mới chọn lúc xây (không giữ chỗ sẵn), nên dời nhà đặt được khắp đất trống.
        slotRand = rand
        updateLabel()
        placeCastleStars()
        applyCastleLevel()
        label.verticalAlignmentMode = .bottom
        label.zPosition = 1900
        root.addChild(label)
    }

    /// Sân trước cổng để trống cho Vua đi dạo và lính hộ tống (7 x 3 ô).
    private func claimYard(_ spot: (col: Int, row: Int), _ add: Bool) {
        for r in (spot.row + 1)...(spot.row + 3) {
            for c in (spot.col - 3)...(spot.col + 3) {
                if add { used.insert(idx(c, r)) } else { used.remove(idx(c, r)) }
            }
        }
    }

    private func inMap(_ col: Int, _ row: Int, _ w: Int, _ h: Int) -> Bool {
        let c0 = col - w / 2
        return c0 >= 1 && row - h + 1 >= 1 && c0 + w < map.cols - 1 && row < map.rows - 1
    }

    /// Chân nhà nằm trọn trong lãnh thổ, đất bằng.
    private func ownLand(_ col: Int, _ row: Int, _ w: Int, _ h: Int) -> Bool {
        let c0 = col - w / 2
        for r in (row - h + 1)...row {
            for c in c0..<(c0 + w) where map.ownerAt(c, r) != .own || !flat(map.terrainAt(c, r)) { return false }
        }
        return true
    }

    private func updateLabel() {
        if eliminated {
            setLabel("✗ \(name) · Bị loại", color: SKColor(white: 0.69, alpha: 1))
        } else if let owner = colonyOwner {
            setLabel("\(name) · thuộc địa của \(owner)", color: .white)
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
        case .storage: return "Storage"
        case .wall: return "Wall"
        case .gate: return "Gate"
        case .fortress: return "Fortress"
        }
    }

    /// Cỡ thành chính theo cấp: cấp 1 đến 5 mỗi cấp to thêm 7%, cấp 6 đến 10 mỗi cấp thêm 3%.
    static func castleScaleAt(_ level: Int) -> CGFloat {
        let l = CGFloat(max(1, level))
        return castleScale * (1 + 0.07 * (min(l, 5) - 1) + 0.03 * max(0, l - 5))
    }

    /// Sao cấp thành (1 đến 5) ngay trên mái thành, tên nước phía trên sao.
    private func placeCastleStars() {
        let s = LocalView.castleScaleAt(castleLevel)
        let roof = castlePos.y - (color == .goblin ? LocalView.visible["GHouse"]!.1 * goblinCastleK : LocalView.visible["Castle"]!.1) * s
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
        if let c = castle, c.frame.offsetBy(dx: castleNode.position.x, dy: castleNode.position.y).insetBy(dx: c.frame.width * 0.08, dy: 0).contains(p) { return castleId }
        for (id, b) in buildingNodes {
            for case let sprite as SKSpriteNode in b.node.children where sprite.texture != nil && sprite.zPosition < 1000 {
                if sprite.frame.contains(p) { return id }
            }
        }
        return nil
    }

    /// Vẽ công trình theo thành phố trong trận: công trình mới hiện ra (có hiệu ứng), lên cấp thì vẽ lại.
    /// Nhà dân cấp 1/2/3 dùng ba kiểu nhà; công trình khác có sao cấp trên mái.
    /// `demolished`: nhà tự phá (gỡ hình, trả chỗ). Nhà mất vì bị đánh thì đổ sập thành phế tích.
    func syncTown(_ town: Town, demolished: Bool = false) {
        castleId = town.buildings.first { $0.kind == .castle }?.id ?? 0
        if let c = town.buildings.first(where: { $0.kind == .castle }) {
            built[c.id] = c
            spotOf[c.id] = castleSpot
        }
        sim.setKingStars(town.kingStars)
        if town.castleLevel != castleLevel {
            let up = town.castleLevel > castleLevel
            castleLevel = town.castleLevel
            updateLabel()
            // Thành to dần theo cấp (luôn to hơn mọi nhà khác).
            let s = LocalView.castleScaleAt(castleLevel) * goblinCastleK
            castle?.run(.sequence([.scale(to: s * 1.08, duration: 0.15), .scale(to: s, duration: 0.25)]))
            placeCastleStars()
            applyCastleLevel()
            if up { celebrate(at: CGPoint(x: castlePos.x, y: castlePos.y - 90), text: "Thành chính lên \(castleLevel) sao!", big: true) }
        }
        // Công trình đã bị phá: đánh nhau thì sập đổ có lửa, còn lại gỡ hình ngay; rồi trả chỗ.
        let ids = Set(town.buildings.map(\.id))
        for (id, have) in buildingNodes where !ids.contains(id) {
            buildingNodes[id] = nil
            let sp = spotOf.removeValue(forKey: id)
            let b = built.removeValue(forKey: id)
            if demolished {
                // Tự phá: gỡ hình và trả chỗ ngay.
                have.node.removeFromParent()
                if let sp = sp, let b = b {
                    let fp = LocalView.footprint[LocalView.footKey(b.kind)]!
                    unclaim(sp.col, sp.row, fp.0, fp.1, pad: 0)
                }
            } else {
                // Bị đánh sập: đổ xuống, thành phế tích giữ chỗ tới hết ván.
                collapse(have.node, remove: false)
                makeRuin(have.node)
                if let sp = sp, let b = b {
                    let fp = LocalView.footprint[LocalView.footKey(b.kind)]!
                    ruins.append((have.node, sp.col, sp.row, fp.0, fp.1))
                }
            }
            if lifted?.id == id { lifted = nil }
        }
        sim.houses = town.buildings.filter { $0.kind == .house && !$0.ruined }.compactMap { spotOf[$0.id] }.map { sp in
            let q = at(sp.col, sp.row)
            return Pt(Double(q.x - 32) / 64, Double(q.y) / 64 + 0.25)
        }
        for b in town.buildings where b.kind != .castle {
            built[b.id] = b
            let wasRuined = ruinedIds.contains(b.id)
            // Vừa bị đánh sập: đổ xuống thành đống đổ nát nhưng nhà vẫn còn đó (sửa được).
            if b.ruined, !wasRuined, let have = buildingNodes[b.id] {
                ruinedIds.insert(b.id)
                collapse(have.node, remove: false)
                makeRuin(have.node)
                markRuin(b.id, on: have.node)
                if lifted?.id == b.id { lifted = nil }
                continue
            }
            if let have = buildingNodes[b.id], have.level == b.level, wasRuined == b.ruined { continue }
            if lifted?.id == b.id { continue }
            let fp = LocalView.footprint[LocalView.footKey(b.kind)]!
            let spot: (col: Int, row: Int)
            if let sp = spotOf[b.id] {
                spot = sp
            } else {
                let isWall = b.kind == .wall || b.kind == .gate
                guard let sp = findSpot(fp.0, fp.1, slotRand, wall: isWall) else { continue }
                if isWall { for c in (sp.col - fp.0 / 2)..<(sp.col - fp.0 / 2 + fp.0) { wallCells.insert(idx(c, sp.row)) } }
                claim(sp.col, sp.row, fp.0, fp.1, pad: 0)
                spot = sp
                spotOf[b.id] = spot
            }
            let before = buildingNodes[b.id]?.level
            buildingNodes[b.id]?.node.removeFromParent()
            let n = drawBuilding(b, at: spot)
            buildingNodes[b.id] = (n, b.level)
            if b.ruined {
                // Nhà sập có sẵn (mở ván lưu, nước mới thành thuộc địa): vẽ thẳng dáng đổ nát.
                ruinedIds.insert(b.id)
                for sp in topSprites(n) { sp.yScale *= 0.45; sp.zRotation = 0.3 }
                makeRuin(n)
                markRuin(b.id, on: n)
                continue
            }
            ruinedIds.remove(b.id)
            ruinMarks.removeValue(forKey: b.id)?.removeFromParent()
            if wasRuined {
                if onScreen { Sound.shared.play("build", volume: 0.7) }
                let q = at(spot.col, spot.row)
                celebrate(at: CGPoint(x: q.x, y: q.y - 70), text: "Đã sửa \(b.kind.title)", big: false)
            } else if before == nil {
                n.alpha = 0
                n.run(.fadeIn(withDuration: 0.5))
                if onScreen && ProcessInfo.processInfo.systemUptime - bornAt > 3 { Sound.shared.play("build", volume: 0.7) }
            } else if let before, b.level > before {
                if onScreen { Sound.shared.play("levelup", volume: 0.6) }
                let q = at(spot.col, spot.row)
                celebrate(at: CGPoint(x: q.x, y: q.y - 70), text: "\(b.kind.title) lên \(b.level) sao!", big: false)
            }
        }
        syncWalls(town)
        syncTraining(town)
        syncStores(town)
    }

    private var wallSignature = ""
    private lazy var wallLayer: SKNode = {
        let l = SKNode()
        root.addChild(l)
        return l
    }()

    /// Bờ tường: mỗi tường 1 ô đá; các ô nằm cạnh nhau (cả cổng thành) nối thành một dải tường chắn liền, có mặt đá phía dưới.
    private func syncWalls(_ town: Town) {
        var cells: [Int: (level: Int, ruined: Bool)] = [:]
        var gates = Set<Int>()
        for b in town.buildings where b.kind == .wall || b.kind == .gate {
            guard let sp = spotOf[b.id] else { continue }
            let width = LocalView.footprint[LocalView.footKey(b.kind)]!.0
            for c in (sp.col - width / 2)..<(sp.col - width / 2 + width) {
                cells[idx(c, sp.row)] = (b.level, b.ruined)
                if b.kind == .gate { gates.insert(idx(c, sp.row)) }
            }
        }
        let sig = cells.keys.sorted().map { "\($0):\(cells[$0]!.level)\(cells[$0]!.ruined ? "x" : "")\(gates.contains($0) ? "g" : "")" }.joined(separator: ",")
        guard sig != wallSignature else { return }
        wallSignature = sig
        wallLayer.removeAllChildren()
        let isWall = { (c: Int, r: Int) in c >= 0 && r >= 0 && c < self.map.cols && r < self.map.rows && cells[self.idx(c, r)] != nil }
        for (key, info) in cells {
            let c = key % map.cols, r = key / map.cols
            let tint: SKColor = info.ruined ? SKColor(white: 0.35, alpha: 1) : SKColor(white: min(1, 0.82 + 0.06 * CGFloat(info.level)), alpha: 1)
            // Đỉnh tường: ô đá nối với ô tường kế bên.
            let top = SKSpriteNode(texture: Art.frame("free/Terrain/Tileset/Tilemap_color2.png", cols: tilesetCols, rows: 6,
                                                      index: landTileIndex(n: isWall(c, r - 1), e: isWall(c + 1, r), s: isWall(c, r + 1), w: isWall(c - 1, r), elevated: true)))
            top.size = CGSize(width: 64, height: 64)
            top.position = pt(tileXY(c, r).x, tileXY(c, r).y)
            top.zPosition = -94
            top.color = tint
            top.colorBlendFactor = info.ruined ? 0.6 : 0.12
            wallLayer.addChild(top)
            // Mặt tường đá phía dưới (chỉ khi ô dưới không phải tường).
            if !isWall(c, r + 1), r + 1 < map.rows {
                let face = SKSpriteNode(texture: Art.frame("free/Terrain/Tileset/Tilemap_color2.png", cols: tilesetCols, rows: 6,
                                                           index: cliffTileIndex(e: isWall(c + 1, r), w: isWall(c - 1, r))))
                face.size = CGSize(width: 64, height: 64)
                face.position = pt(tileXY(c, r + 1).x, tileXY(c, r + 1).y)
                face.zPosition = -93.5
                face.color = tint
                face.colorBlendFactor = info.ruined ? 0.6 : 0.12
                wallLayer.addChild(face)
            }
        }
    }

    /// Nhà kho: đống tài nguyên trước cửa theo độ đầy; kho còn chỗ thì dân mang đồ vào kho.
    private func syncStores(_ town: Town) {
        var depots: [Pt] = []
        for b in town.buildings where b.kind == .storage {
            let cap = town.storeCapacity(b.id)
            let fill = cap > 0 ? town.stored(b.id).total / cap : 0
            if let n = buildingNodes[b.id]?.node {
                for i in 0..<3 { n.childNode(withName: "pile\(i)")?.isHidden = fill < [0.02, 0.4, 0.75][i] }
            }
            if fill < 0.999, let sp = spotOf[b.id] {
                let q = at(sp.col, sp.row)
                depots.append(Pt(Double(q.x) / 64, Double(q.y) / 64 + 0.25))
            }
        }
        sim.depots = depots
    }

    // MARK: - Dời nhà (giữ rồi kéo)

    private func unclaim(_ col: Int, _ row: Int, _ w: Int, _ h: Int, pad: Int = 0) {
        let c0 = col - w / 2
        for r in (row - h + 1 - pad)...(row + pad) { for c in (c0 - pad)..<(c0 + w + pad) { used.remove(idx(c, r)) } }
    }

    /// Đặt được công trình `id` ở chỗ mới không: đất bằng trong lãnh thổ, không đè công trình, cây, mỏ khác.
    /// Thành chính cần thêm sân trước cổng còn trống.
    private func canPlace(_ id: Int, _ spot: (col: Int, row: Int)) -> Bool {
        guard let b = built[id], let from = spotOf[id] else { return false }
        let fp = LocalView.footprint[LocalView.footKey(b.kind)]!
        let isCastle = b.kind == .castle
        guard inMap(spot.col, spot.row, fp.0, fp.1), ownLand(spot.col, spot.row, fp.0, fp.1) else { return false }
        if isCastle && (spot.row + 4 >= map.rows || spot.col - 4 < 0 || spot.col + 4 >= map.cols) { return false }
        unclaim(from.col, from.row, fp.0, fp.1, pad: 0)
        if isCastle { claimYard(from, false) }
        var ok = fits(spot.col, spot.row, fp.0, fp.1)
        if ok && isCastle {
            yard: for r in (spot.row + 1)...(spot.row + 3) {
                for c in (spot.col - 3)...(spot.col + 3) where used.contains(idx(c, r)) || !map.walkable(c, r) || map.ownerAt(c, r) != .own {
                    ok = false
                    break yard
                }
            }
        }
        claim(from.col, from.row, fp.0, fp.1, pad: 0)
        if isCastle { claimYard(from, true) }
        return ok
    }

    /// Ô đặt công trình khi ngón tay ở điểm `p` (toạ độ cảnh): chân nhà ngay dưới ngón tay.
    private func spotUnder(_ p: CGPoint, _ kind: BuildingKind) -> (col: Int, row: Int) {
        let fp = LocalView.footprint[LocalView.footKey(kind)]!
        return (Int(floor(p.x / 64)), Int(floor(-p.y / 64)) + fp.1 / 2 + 1)
    }

    private func liftNode(_ id: Int) -> SKNode? { id == castleId ? castleNode : buildingNodes[id]?.node }

    /// Nhấc nhà lên (mờ đi) để kéo, hiện lưới chỗ đặt được.
    func beginMove(_ id: Int) -> Bool {
        guard let n = liftNode(id), let sp = spotOf[id] else { return false }
        liftBase = n.position
        n.alpha = 0.75
        n.zPosition += 5
        lifted = (id, sp, true)
        showGrid(id)
        return true
    }

    private var gridNode: SKNode?
    private var footNode: SKShapeNode?

    /// Lưới ô trên lãnh thổ khi dời nhà: ô xanh là nơi đặt được công trình này, ô đỏ nhạt là bị chặn.
    /// Khung dưới chân nhà đang kéo xanh / đỏ theo chỗ đang trỏ.
    private func showGrid(_ id: Int) {
        hideGrid()
        guard let b = built[id] else { return }
        let fp = LocalView.footprint[LocalView.footKey(b.kind)]!
        var ok = Set<Int>()
        for r in 0..<map.rows {
            for c in 0..<map.cols where map.ownerAt(c, r) == .own {
                guard (c, r) == (spotOf[id]!.col, spotOf[id]!.row) || canPlace(id, (c, r)) else { continue }
                let c0 = c - fp.0 / 2
                for rr in (r - fp.1 + 1)...r { for cc in c0..<(c0 + fp.0) { ok.insert(idx(cc, rr)) } }
            }
        }
        let k = 8
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        fmt.opaque = false
        let img = UIGraphicsImageRenderer(size: CGSize(width: map.cols * k, height: map.rows * k), format: fmt).image { ctx in
            let g = ctx.cgContext
            for r in 0..<map.rows {
                for c in 0..<map.cols where map.ownerAt(c, r) == .own {
                    let good = ok.contains(idx(c, r))
                    g.setFillColor(good ? UIColor(red: 0.30, green: 0.85, blue: 0.35, alpha: 0.30).cgColor
                                        : UIColor(red: 0.90, green: 0.25, blue: 0.20, alpha: 0.16).cgColor)
                    g.fill(CGRect(x: c * k, y: r * k, width: k, height: k))
                    // Đường lưới mảnh ở cạnh trên và trái mỗi ô.
                    g.setFillColor(UIColor(white: 1, alpha: good ? 0.45 : 0.18).cgColor)
                    g.fill(CGRect(x: c * k, y: r * k, width: k, height: 1))
                    g.fill(CGRect(x: c * k, y: r * k, width: 1, height: k))
                }
            }
        }
        let tex = SKTexture(image: img)
        tex.filteringMode = .nearest
        let grid = SKSpriteNode(texture: tex)
        grid.anchorPoint = CGPoint(x: 0, y: 1)
        grid.position = .zero
        grid.setScale(CGFloat(64) / CGFloat(k))
        grid.zPosition = -70
        grid.alpha = 0
        grid.run(.fadeIn(withDuration: 0.15))
        root.addChild(grid)
        gridNode = grid
        let foot = SKShapeNode(rect: CGRect(x: 0, y: 0, width: CGFloat(fp.0) * 64, height: CGFloat(fp.1) * 64), cornerRadius: 6)
        foot.lineWidth = 4
        foot.zPosition = -69
        root.addChild(foot)
        footNode = foot
        placeFoot(spotOf[id]!, fp, true)
    }

    private func placeFoot(_ spot: (col: Int, row: Int), _ fp: (Int, Int), _ ok: Bool) {
        guard let f = footNode else { return }
        let c0 = spot.col - fp.0 / 2
        f.position = CGPoint(x: CGFloat(c0) * 64, y: -CGFloat(spot.row + 1) * 64)
        f.strokeColor = ok ? SKColor(rgb: 0x6AF27A) : SKColor(rgb: 0xFF5A4C)
        f.fillColor = ok ? SKColor(rgb: 0x6AF27A, alpha: 0.25) : SKColor(rgb: 0xFF5A4C, alpha: 0.3)
    }

    private func hideGrid() {
        gridNode?.removeFromParent()
        footNode?.removeFromParent()
        gridNode = nil
        footNode = nil
    }

    func dragMove(_ id: Int, to p: CGPoint) {
        guard let n = liftNode(id), let b = built[id], let from = spotOf[id] else { return }
        let spot = spotUnder(p, b.kind)
        let q0 = at(from.col, from.row), q1 = at(spot.col, spot.row)
        n.position = CGPoint(x: liftBase.x + q1.x - q0.x, y: liftBase.y - (q1.y - q0.y))
        let ok = (spot == from) || canPlace(id, spot)
        tint(n, ok ? 0 : 0.6)
        lifted = (id, spot, ok)
        placeFoot(spot, LocalView.footprint[LocalView.footKey(b.kind)]!, ok)
    }

    private func tint(_ n: SKNode, _ f: CGFloat) {
        for case let sp as SKSpriteNode in n.children where sp.texture != nil {
            sp.color = SKColor(rgb: 0xE2504C)
            sp.colorBlendFactor = f
        }
    }

    /// Thả nhà: đặt được thì dời hẳn sang chỗ mới, không thì về chỗ cũ. Trả về false nếu không đặt được.
    func endMove(_ id: Int, at p: CGPoint) -> Bool {
        dragMove(id, to: p)
        guard let l = lifted, l.id == id, let b = built[id], let from = spotOf[id] else {
            cancelMove(id)
            return false
        }
        lifted = nil
        hideGrid()
        if !l.ok || l.spot == from {
            cancelMove(id)
            return l.ok
        }
        if b.kind == .castle {
            moveCastle(to: l.spot)
            return true
        }
        let fp = LocalView.footprint[LocalView.footKey(b.kind)]!
        unclaim(from.col, from.row, fp.0, fp.1, pad: 0)
        claim(l.spot.col, l.spot.row, fp.0, fp.1, pad: 0)
        spotOf[id] = l.spot
        redraw(b, at: l.spot)
        dust(at(l.spot.col, l.spot.row))
        return true
    }

    func cancelMove(_ id: Int) {
        lifted = nil
        hideGrid()
        if id == castleId {
            placeCastleNode()
            return
        }
        if let b = built[id], let from = spotOf[id] { redraw(b, at: from) }
    }

    /// Đặt khối thành chính theo ô đang đứng.
    private func placeCastleNode() {
        let q = at(castleSpot.col, castleSpot.row)
        castleNode.position = CGPoint(x: q.x - castleOrigin.x, y: -(q.y - castleOrigin.y))
        castleNode.zPosition = (q.y - castleOrigin.y) / 10
        castleNode.alpha = 1
        tint(castleNode, 0)
        if eliminated {
            castle?.color = .gray
            castle?.colorBlendFactor = 0.7
        }
    }

    /// Dời thành chính: lính, Vua, dân lấy cổng mới làm nhà.
    private func moveCastle(to spot: (col: Int, row: Int)) {
        let from = castleSpot
        unclaim(from.col, from.row, 3, 2, pad: 0)
        claimYard(from, false)
        claim(spot.col, spot.row, 3, 2, pad: 0)
        claimYard(spot, true)
        castleSpot = spot
        spotOf[castleId] = spot
        castlePos = at(spot.col, spot.row)
        sim.moveCastle(to: spot)
        placeCastleNode()
        placeCastleStars()
        dust(castlePos)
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
        if b.kind == .wall || b.kind == .gate || b.kind == .fortress { return drawDefence(b, q: q, in: n) }
        var x = q.x
        let img: String
        switch b.kind {
        case .house: img = "House\(min(3, b.level))"
        case .barracks: img = "Barracks"
        case .archery: img = "Archery"
        case .tower: img = "Tower"
        case .monastery: img = "Monastery"
        case .fort: img = "Fort"
        case .storage: img = "Storage"
        case .castle, .fortress: img = "Castle"
        case .wall, .gate: img = "Tower"
        }
        if b.kind == .house {
            // Nhà ở hai ô bên trái, ô bên phải là bếp.
            x = q.x - 32
            dropShadow(x, q.y, 1.5, in: n)
            kitchen(houseX: x, x: q.x + 64 * 0.7, y: q.y, Mulberry32(codeSeed(code) &+ 17 &* (b.id + 1)), in: n)
        } else {
            dropShadow(x, q.y, CGFloat(fp.0), in: n)
        }
        let sc = buildingScale(color == .goblin ? LocalView.goblinKey(b.kind) : img) * (b.kind == .house ? 1 : 1 + 0.06 * CGFloat(b.level - 1))
        let sprite = still(path(LocalView.buildingImage(b.kind, b.level, color)), x, q.y, origin: CGPoint(x: 0.5, y: 0.92), scale: sc, in: n)
        if b.kind == .fort && color == .black {
            sprite.color = SKColor(white: 0.25, alpha: 1)
            sprite.colorBlendFactor = 0.55
        }
        if b.kind == .storage {
            // Nhà kho: nhà gỗ nâu, trước cửa có đống gỗ, thịt, vàng (hiện dần theo lượng trong kho).
            sprite.color = SKColor(rgb: 0x8A5A2B)
            sprite.colorBlendFactor = 0.45
            let piles = ["free/Terrain/Resources/Wood/Wood_Resource/Wood_Resource.png",
                         "free/Terrain/Resources/Meat/Meat_Resource/Meat_Resource.png",
                         "free/Terrain/Resources/Gold/Gold_Resource/Gold_Resource.png"]
            for (i, f) in piles.enumerated() {
                let pile = still(path(f), x - 50 + CGFloat(i) * 50, q.y + 18, origin: CGPoint(x: 0.5, y: 0.8), scale: i == 2 ? 0.55 : 0.9, depth: q.y + 20, in: n)
                pile.name = "pile\(i)"
                pile.isHidden = true
            }
        }
        // Sao cấp (pixel) sát mái: phần có hình của ảnh, không theo khung ảnh có viền trống.
        let stars = SKSpriteNode(texture: Art.stars(b.level))
        stars.anchorPoint = CGPoint(x: 0.5, y: 0)
        stars.setScale(1.6)
        let visibleH = (LocalView.visible[color == .goblin ? LocalView.goblinKey(b.kind) : img]?.1 ?? sprite.size.height / sc) * sc
        stars.position = pt(x, q.y - visibleH * 0.92 - 4)
        stars.zPosition = 1880
        n.addChild(stars)
        if b.kind.trains {
            // Bảng đếm ngược hàng chờ luyện lính (ẩn khi nhà không luyện gì).
            let tag = SKLabelNode()
            tag.name = "train"
            tag.horizontalAlignmentMode = .center
            tag.verticalAlignmentMode = .bottom
            tag.position = pt(x, q.y - visibleH * 0.92 - 34)
            tag.zPosition = 1890
            tag.isHidden = true
            n.addChild(tag)
        }
        return n
    }

    /// Tường thành, cổng thành, pháo đài: dựng từ hình có sẵn (đá, tháp, thành), nhỏ gọn đúng số ô.
    private func drawDefence(_ b: Building, q: CGPoint, in n: SKNode) -> SKNode {
        let lv = CGFloat(b.level)
        switch b.kind {
        case .wall:
            // Tường vẽ chung cả dãy trong `syncWalls` (các ô liền nhau nối thành một dải tường đá), ở đây không vẽ riêng.
            break
        case .gate:
            // Hai tháp nhỏ hai bên, giữa là cửa gỗ.
            let cx = q.x - 32
            dropShadow(cx, q.y, 2, in: n)
            let door = SKSpriteNode(color: SKColor(rgb: 0x6B4423), size: CGSize(width: 44, height: 38))
            door.anchorPoint = CGPoint(x: 0.5, y: 0)
            door.position = pt(cx, q.y - 6)
            door.zPosition = q.y / 10 - 0.1
            n.addChild(door)
            let sc = buildingScale(color == .goblin ? "GTower" : "Tower") * 0.7 * (1 + 0.06 * (lv - 1))
            for dx in [-32.0, 32.0] {
                still(path(LocalView.buildingImage(.gate, b.level, color)), cx + CGFloat(dx), q.y, origin: CGPoint(x: 0.5, y: 0.92), scale: sc, in: n)
            }
        default:
            // Pháo đài: thành thu nhỏ, đội đen tối màu.
            let cx = q.x - 32
            dropShadow(cx, q.y, 2, in: n)
            let sc = buildingScale(color == .goblin ? "GHouse" : "Castle") * 0.55 * (1 + 0.06 * (lv - 1))
            let sp = still(path(LocalView.buildingImage(.fortress, b.level, color)), cx, q.y, origin: CGPoint(x: 0.5, y: 0.92), scale: sc, in: n)
            sp.color = SKColor(white: 0.2, alpha: 1)
            sp.colorBlendFactor = 0.2
        }
        if b.kind != .wall {
            let stars = SKSpriteNode(texture: Art.stars(b.level))
            stars.anchorPoint = CGPoint(x: 0.5, y: 0)
            stars.setScale(1.2)
            stars.position = pt(q.x - 32, q.y - 78)
            stars.zPosition = 1880
            n.addChild(stars)
        }
        return n
    }

    /// Đếm ngược trên nhà luyện: số lính còn chờ ra và giây tới lính kế tiếp, ví dụ "⏳ 7 · 5s".
    private func syncTraining(_ town: Town) {
        for b in town.buildings where b.kind.trains {
            guard let tag = buildingNodes[b.id]?.node.childNode(withName: "train") as? SKLabelNode else { continue }
            let text = town.trainingStatus(b.id).map { "⏳ \($0.left) · \(Int(ceil($0.next)))s" } ?? ""
            let shown = tag.isHidden ? "" : (tag.attributedText?.string ?? "")
            if shown == text { continue }
            tag.isHidden = text.isEmpty
            // Không bao giờ gán chuỗi có định dạng RỖNG cho SKLabelNode: SpriteKit đọc thuộc tính ở ký tự 0
            // và văng app (NSMutableRLEArray out of bounds), gặp trên iPad thật. Hết lính chờ thì chỉ ẩn nhãn.
            if text.isEmpty { continue }
            tag.attributedText = NSAttributedString(string: text, attributes: [
                .font: UIFont.systemFont(ofSize: 26, weight: .heavy),
                .foregroundColor: SKColor(rgb: 0xFFE066),
                .strokeColor: SKColor(rgb: 0x1B1B1B),
                .strokeWidth: -7,
            ])
        }
    }

    /// Ảnh công trình theo màu đội (Đồn gác dùng tháp của bộ Knights; đội đen dùng tháp xanh tô tối).
    static func buildingImage(_ kind: BuildingKind, _ level: Int, _ color: TeamColor) -> String {
        if color == .goblin {
            // Nước Goblin: toàn nhà quái. Tháp gỗ là dải 4 khung (256 x 192): lấy khung 0.
            let g = "update010/Factions/Goblins/Buildings"
            switch kind {
            case .castle, .house, .storage, .monastery: return "\(g)/Wood_House/Goblin_House.png"
            case .fort: return "\(g)/Wood_Tower/Wood_Tower_Red.png#4#0"
            case .barracks: return "\(g)/Wood_Tower/Wood_Tower_Purple.png#4#0"
            case .archery: return "\(g)/Wood_Tower/Wood_Tower_Yellow.png#4#0"
            case .tower, .gate: return "\(g)/Wood_Tower/Wood_Tower_Blue.png#4#0"
            case .wall: return "free/Terrain/Decorations/Rocks/Rock3.png"
            case .fortress: return "\(g)/Wood_House/Goblin_House.png"
            }
        }
        switch kind {
        case .wall: return "free/Terrain/Decorations/Rocks/Rock3.png"
        case .gate, .fort: return "update010/Factions/Knights/Buildings/Tower/Tower_\(color == .black ? "Blue" : color.rawValue).png"
        case .storage: return "free/Buildings/\(color.rawValue)_Buildings/House1.png"
        case .house: return "free/Buildings/\(color.rawValue)_Buildings/House\(max(1, min(3, level))).png"
        case .castle, .fortress: return "free/Buildings/\(color.rawValue)_Buildings/Castle.png"
        case .barracks: return "free/Buildings/\(color.rawValue)_Buildings/Barracks.png"
        case .archery: return "free/Buildings/\(color.rawValue)_Buildings/Archery.png"
        case .tower: return "free/Buildings/\(color.rawValue)_Buildings/Tower.png"
        case .monastery: return "free/Buildings/\(color.rawValue)_Buildings/Monastery.png"
        }
    }

    /// Nhà chính nước Goblin (nhà quái, 128 x 192) to hơn nhà quái ở trại hoang.
    private var goblinCastleK: CGFloat { color == .goblin ? 1.2 / LocalView.castleScale : 1 }

    static func goblinKey(_ kind: BuildingKind) -> String {
        switch kind {
        case .house, .storage, .monastery: return "GHouse"
        default: return "GTower"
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
        // Quầng sáng nằm trong một nút giữ để phóng to theo sao mà không phá nhịp nhấp nháy.
        castleGlow.position = pt(p.x, p.y - 20)
        castleGlow.zPosition = -85
        castleNode.addChild(castleGlow)
        let glow = SKSpriteNode(texture: Art.glow)
        glow.color = SKColor(rgb: color.rgb)
        glow.colorBlendFactor = 1
        glow.blendMode = .add
        glow.xScale = 1.25
        glow.yScale = 0.6
        glow.alpha = 0.55
        castleGlow.addChild(glow)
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
        castleNode.addChild(e)
        castleSparks = e
    }

    /// Hiệu ứng thành theo sao: quầng sáng to dần, hạt lấp lánh dày hơn; 3 sao có vòng vàng quay,
    /// 4 sao trở lên hạt chuyển vàng. Không còn tia sáng (user thấy xấu). Từ cấp 6 hiệu ứng không to thêm.
    private func applyCastleLevel() {
        let l = CGFloat(min(castleLevel, 5))
        castleGlow.removeAction(forKey: "grow")
        castleGlow.run(.scale(to: 1 + 0.14 * (l - 1), duration: 0.6), withKey: "grow")
        if let e = castleSparks {
            e.particleBirthRate = 5 + 4 * l
            e.particlePositionRange = CGVector(dx: 200 + 25 * l, dy: 50)
            let tip = castleLevel >= 4 ? SKColor(rgb: 0xFFD23F) : SKColor(rgb: color.rgb)
            e.particleColorSequence = SKKeyframeSequence(keyframeValues: [SKColor(rgb: 0xFFF3B0), SKColor(rgb: 0xFFE066), tip], times: [0, 0.5, 1])
        }
        castleHalo.removeAllChildren()
        // Không còn vòng vàng quay quanh thành (user thấy xấu).
    }

    // MARK: - Hiệu ứng chúc mừng, bụi, cửa

    /// Chúc mừng lên cấp: pháo hoa hạt vàng, vòng sáng loang ra, chữ nổi bay lên.
    func celebrate(at p: CGPoint, text: String, big: Bool) {
        let node = SKNode()
        node.position = pt(p.x, p.y)
        node.zPosition = 1950
        root.addChild(node)
        let burst = SKEmitterNode()
        burst.particleTexture = Art.spark
        burst.numParticlesToEmit = big ? 140 : 60
        burst.particleBirthRate = big ? 600 : 400
        burst.particleLifetime = big ? 1.6 : 1.1
        burst.particleLifetimeRange = 0.5
        burst.emissionAngleRange = .pi * 2
        burst.particleSpeed = big ? 320 : 210
        burst.particleSpeedRange = 120
        burst.yAcceleration = -260
        burst.particleScale = big ? 2.2 : 1.6
        burst.particleScaleSpeed = -1
        burst.particleAlphaSpeed = -0.6
        burst.particleColorBlendFactor = 1
        burst.particleColorSequence = SKKeyframeSequence(keyframeValues: [SKColor.white, SKColor(rgb: 0xFFE066), SKColor(rgb: big ? 0xFF8A3D : color.rgb)], times: [0, 0.4, 1])
        burst.particleBlendMode = .add
        node.addChild(burst)
        let ring = SKShapeNode(circleOfRadius: 30)
        ring.strokeColor = SKColor(rgb: 0xFFE066)
        ring.lineWidth = 6
        ring.glowWidth = 4
        ring.yScale = 0.45
        node.addChild(ring)
        ring.run(.sequence([.group([.scale(to: big ? 9 : 5, duration: 0.7), .fadeOut(withDuration: 0.7)]), .removeFromParent()]))
        let label = SKLabelNode()
        label.attributedText = NSAttributedString(string: text, attributes: [
            .font: UIFont.systemFont(ofSize: big ? 46 : 32, weight: .black),
            .foregroundColor: SKColor(rgb: 0xFFE066),
            .strokeColor: SKColor(rgb: 0x3B2A1A),
            .strokeWidth: -6,
        ])
        label.verticalAlignmentMode = .center
        label.setScale(0.3)
        node.addChild(label)
        label.run(.sequence([
            .group([.scale(to: 1.15, duration: 0.25), .moveBy(x: 0, y: 40, duration: 0.25)]),
            .scale(to: 1, duration: 0.15),
            .moveBy(x: 0, y: 50, duration: big ? 1.8 : 1.2),
            .fadeOut(withDuration: 0.5),
        ]))
        node.run(.sequence([.wait(forDuration: big ? 3.2 : 2.4), .removeFromParent()]))
    }

    /// Bụi bốc lên khi đặt nhà xuống.
    private func dust(_ p: CGPoint) {
        let frames = Art.strip("free/Particle_FX/Dust_01.png", size: 64)
        for dx: CGFloat in [-50, 0, 50] {
            let d = still(frames[0], p.x + dx, p.y - 10, scale: 1.1, depth: p.y + 2)
            d.run(.sequence([.animate(with: frames, timePerFrame: 0.07), .removeFromParent()]))
        }
    }

    /// Nhà sập khi bị đánh: rung, nghiêng rồi đổ xuống đất; nổ và bụi bốc lên, lửa cháy trên đống đổ một lúc rồi tắt.
    /// `remove`: gỡ hình sau khi sập (nhà bị phá). Thành chính giữ hình, đổ bẹp (nước Goblin xây lại sẽ đặt lại).
    func collapse(_ n: SKNode, remove: Bool) {
        if onScreen { Sound.shared.play("collapse", volume: 0.8, gap: 0.3) }
        let p = n.parent.map { $0.convert(n.position, to: root) } ?? n.position
        let dir: CGFloat = Bool.random() ? 1 : -1
        let shake = SKAction.repeat(.sequence([.moveBy(x: 3, y: 0, duration: 0.04), .moveBy(x: -6, y: 0, duration: 0.08), .moveBy(x: 3, y: 0, duration: 0.04)]), count: 6)
        let fall = SKAction.group([.rotate(toAngle: dir * 0.45, duration: 0.8), .scaleY(to: remove ? 0.3 : 0.5, duration: 0.8), .fadeAlpha(to: remove ? 0.15 : 0.6, duration: 0.8)])
        // Nhà là nút gốc ở (0,0) với hình đặt theo toạ độ bản đồ: phải xoay/xẹp từng hình quanh chân nó, không xoay cả nút (sẽ văng đi chỗ khác).
        for sp in topSprites(n) { sp.run(.sequence(remove ? [shake, fall, .removeFromParent()] : [shake, fall])) }
        if remove { n.run(.sequence([.wait(forDuration: 1.8), .removeFromParent()])) }
        let boom = Art.strip("free/Particle_FX/Explosion_01.png", size: 192)
        let puff = SKSpriteNode(texture: boom[0])
        puff.position = CGPoint(x: p.x, y: p.y + 40)
        puff.zPosition = (p.y + 60) / 10
        puff.setScale(0.9)
        root.addChild(puff)
        puff.run(.sequence([.animate(with: boom, timePerFrame: 0.07), .removeFromParent()]))
        dust(p)
        let fire = Art.strip("free/Particle_FX/Fire_01.png", size: 64)
        let flame = SKSpriteNode(texture: fire[0])
        flame.position = CGPoint(x: p.x, y: p.y + 16)
        flame.setScale(1.5)
        flame.zPosition = (p.y + 30) / 10
        root.addChild(flame)
        flame.run(.sequence([
            .wait(forDuration: 0.8),
            .repeat(.animate(with: fire, timePerFrame: 0.09), count: 6),
            .fadeOut(withDuration: 0.6),
            .removeFromParent(),
        ]))
    }

    /// Các hình ngoài cùng của một công trình (không đi sâu vào hình con).
    private func topSprites(_ n: SKNode) -> [SKSpriteNode] {
        var out: [SKSpriteNode] = []
        func go(_ x: SKNode) {
            for c in x.children {
                if let s = c as? SKSpriteNode { out.append(s) } else { go(c) }
            }
        }
        go(n)
        return out
    }

    /// Chữ "-12" nổi lên từ đầu đơn vị bị đánh: đỏ khi phe ta mất máu, vàng khi quái mất máu.
    private func floatDamage(_ p: LocalSim.Pop) {
        let l = SKLabelNode(text: "-\(max(1, Int(p.amount.rounded())))")
        l.fontName = "AvenirNext-Heavy"
        l.fontSize = p.ours ? 15 : 13
        l.fontColor = p.ours ? SKColor(rgb: 0xFF4B3E) : SKColor(rgb: 0xFFE066)
        let base = pt(CGFloat(p.x) * 64 + CGFloat.random(in: -8...8), CGFloat(p.y) * 64 - 40)
        l.position = base
        l.zPosition = 3000
        root.addChild(l)
        l.run(.sequence([
            .group([.moveBy(x: 0, y: 34, duration: 0.8), .sequence([.wait(forDuration: 0.4), .fadeOut(withDuration: 0.4)])]),
            .removeFromParent(),
        ]))
    }

    /// Biển 🏚️ nằm trên nhà sập (không bị hiệu ứng đổ làm mờ), gỡ khi nhà được sửa.
    private func markRuin(_ id: Int, on n: SKNode) {
        ruinMarks[id]?.removeFromParent()
        if built[id]?.kind == .wall { return }
        guard let parent = n.parent else { return }
        let l = SKLabelNode(text: "🏚️")
        l.fontSize = 30
        l.position = CGPoint(x: n.position.x, y: n.position.y + 46)
        l.zPosition = n.zPosition + 500
        parent.addChild(l)
        ruinMarks[id] = l
        // Nhà sập bốc cháy liên tục tới khi sửa xong.
        let fire = Art.strip("free/Particle_FX/Fire_01.png", size: 64)
        let flame = SKSpriteNode(texture: fire[0])
        flame.position = CGPoint(x: 0, y: -52)
        flame.setScale(1.4)
        l.addChild(flame)
        flame.run(.repeatForever(.animate(with: fire, timePerFrame: 0.09)))
    }

    /// Nhà sập trong trận thì không mất: thành phế tích (tối, xẹp, mờ) nằm lại tới hết ván.
    private func makeRuin(_ n: SKNode) {
        func tint(_ node: SKNode) {
            if let s = node as? SKSpriteNode { s.color = SKColor(red: 0.2, green: 0.17, blue: 0.15, alpha: 1); s.colorBlendFactor = 0.75 }
            node.children.forEach(tint)
        }
        tint(n)
        n.run(.sequence([.wait(forDuration: 1.0), .fadeAlpha(to: 1, duration: 0.4)]))
    }

    /// Cửa mở: ô cửa tối mở ra rồi đóng lại, kèm chút bụi (toạ độ kiểu web, chân cửa).
    private func door(_ p: CGPoint) {
        // Cửa gỗ hai cánh: khung cửa hiện ra, hai cánh mở ra hai bên (bản lề ở mép ngoài), chờ người đi qua rồi đóng lại.
        let d = SKNode()
        d.position = pt(p.x, p.y)
        d.zPosition = (p.y + 1) / 10
        d.alpha = 0
        root.addChild(d)
        let w: CGFloat = 26, h: CGFloat = 30
        let frame = SKShapeNode(rect: CGRect(x: -w / 2 - 3, y: 0, width: w + 6, height: h + 3), cornerRadius: 2)
        frame.fillColor = SKColor(rgb: 0x5A3A1E)
        frame.strokeColor = SKColor(rgb: 0x2A1A0C)
        frame.lineWidth = 2
        d.addChild(frame)
        let inside = SKSpriteNode(color: SKColor(rgb: 0x1E140C), size: CGSize(width: w, height: h))
        inside.anchorPoint = CGPoint(x: 0.5, y: 0)
        d.addChild(inside)
        // Ánh đèn ấm hắt ra từ trong nhà khi cửa mở.
        let light = SKSpriteNode(color: SKColor(rgb: 0xFFC46B), size: CGSize(width: w - 6, height: h - 6))
        light.anchorPoint = CGPoint(x: 0.5, y: 0)
        light.alpha = 0
        light.blendMode = .add
        d.addChild(light)
        var leaves: [SKSpriteNode] = []
        for side: CGFloat in [-1, 1] {
            let leaf = SKSpriteNode(texture: Art.doorLeaf)
            leaf.anchorPoint = CGPoint(x: 0, y: 0)
            leaf.position = CGPoint(x: side * w / 2, y: 0)
            leaf.size = CGSize(width: w / 2, height: h)
            // Cánh trái bản lề bên trái mở sang trái; cánh phải lật ngang.
            leaf.xScale = side < 0 ? 1 : -1
            d.addChild(leaf)
            leaves.append(leaf)
        }
        let open = SKAction.group(leaves.enumerated().map { i, l in
            SKAction.run { l.run(.scaleX(to: (i == 0 ? 1 : -1) * 0.18, duration: 0.2)) }
        })
        let close = SKAction.group(leaves.enumerated().map { i, l in
            SKAction.run { l.run(.scaleX(to: i == 0 ? 1 : -1, duration: 0.2)) }
        })
        light.run(.sequence([.wait(forDuration: 0.18), .fadeAlpha(to: 0.35, duration: 0.15), .wait(forDuration: 0.55), .fadeOut(withDuration: 0.15)]))
        d.run(.sequence([
            .fadeIn(withDuration: 0.1), .wait(forDuration: 0.05), open,
            .wait(forDuration: 0.85), close,
            .wait(forDuration: 0.25), .fadeOut(withDuration: 0.2), .removeFromParent(),
        ]))
    }

    /// Hai đuốc lửa trên tường sát hai bên cổng thành.
    private func castleTorches(_ p: CGPoint) {
        let fire = Art.strip("update010/Effects/Fire/Fire.png", size: 128)
        for side: CGFloat in [-1, 1] {
            let f = still(fire[0], p.x + side * 42 * LocalView.castleScale, p.y - 14 * LocalView.castleScale,
                          origin: CGPoint(x: 0.5, y: 0.9), scale: 0.2, depth: p.y + 6, in: castleNode)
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

    @discardableResult
    private func tree(_ x: CGFloat, _ y: CGFloat, _ scale: CGFloat, _ rand: Mulberry32) -> SKNode {
        let i = 1 + rand.int(4)
        let frames = Art.strip("free/Terrain/Resources/Wood/Trees/Tree\(i).png", size: 192)
        let frame = rand.int(6) % frames.count
        let n = still(frames[frame], x, y, origin: CGPoint(x: 0.5, y: 0.9), scale: scale)
        // Một phần cây đung đưa, còn lại đứng yên cho nhẹ máy.
        if rand.next() < 0.25 { Art.animate(n, frames, fps: 7, start: frame) }
        return n
    }

    /// Hình cây theo ô rừng, để dọn khi cây đổ.
    private var treeNodes: [Int: [SKNode]] = [:]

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
                    let n = 1  // mỗi cây một ô (user 2026-12-12)
                    // Rừng: cây giữ đất, chưa đốn thì ô này chưa xây được; đốn đổ thì thành đất trống.
                    treeNodes[i] = (0..<n).map { _ in tree(p.x + jitter(), p.y + jitter(), CGFloat(0.5 + rand.next() * 0.15), rand) }
                    used.insert(i)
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
        @discardableResult func put(_ c: Int, _ r: Int, _ p: String, _ scale: CGFloat = 1, _ dx: CGFloat = 0, _ dy: CGFloat = 0) -> SKNode {
            let q = tileXY(c, r)
            return still(path(p), q.x + dx, q.y + dy, origin: CGPoint(x: 0.5, y: 0.8), scale: scale)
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
            let mineNode = still(path("update010/Resources/Gold_Mine/GoldMine_Active.png"), mx, q.y + 32, origin: CGPoint(x: 0.5, y: 0.92), scale: 0.8)
            let mineSite = Pt(Double(k.c) + 1, Double(k.r) + 1.6)
            sim.sites[.gold, default: []].append(mineSite)
            for dc in [0, 1] { for dr in [0, -1] { used.insert(idx(k.c + dc, k.r + dr)) } }
            registerWork([siteKey(.gold, mineSite)], nodes: [mineNode], cells: [0, 1].flatMap { dc in [0, -1].map { idx(k.c + dc, k.r + $0) } })
            let around = freeSpots { c, r in abs(c - k.c) <= 2 && abs(r - k.r) <= 2 }
            for s in pick(around, 3, 1, rand) {
                let bag = rand.next() < 0.3
                put(s.c, s.r, bag ? "update010/Resources/Resources/G_Idle.png" : "free/Terrain/Resources/Gold/Gold_Stones/Gold_Stone_\(1 + rand.int(6)).png",
                    rand.next() < 0.3 ? 0.45 : 0.5, rnd() * 20)
                used.insert(idx(s.c, s.r))
            }
        }

        // Mỏ đá: cụm đá to ở gần núi hoặc đồi, một mỏ trong khung nhìn mặc định.
        let quarrySpots = freeSpots { c, r in [0, 1].allSatisfy { dc in self.free(c + dc, r) } }
        var quarries = pick(quarrySpots.filter { s in view(s.c, s.r) && !mines.contains(where: { m in abs(m.c - s.c) < 4 && abs(m.r - s.r) < 4 }) }, 1, 0, rand)
        quarries += pick(quarrySpots.filter { near($0.c, $0.r, .mountain, 3) || near($0.c, $0.r, .steppe, 1) }, 1, 0, rand)
        if quarries.isEmpty { quarries = pick(quarrySpots, 2, 6, rand) }
        for k in quarries.prefix(2) {
            let q = tileXY(k.c, k.r)
            dropShadow(q.x + 32, q.y + 26, 1.6)
            let rocks: [(CGFloat, CGFloat, CGFloat, Int)] = [(0, 0, 1.7, 1), (50, 8, 1.4, 3), (24, -18, 1.2, 2), (-26, 14, 1.0, 4), (70, -10, 0.9, 2)]
            var rockNodes: [SKNode] = []
            for (dx, dy, sc, n) in rocks {
                rockNodes.append(still(path("free/Terrain/Decorations/Rocks/Rock\(n).png"), q.x + dx, q.y + 24 + dy, origin: CGPoint(x: 0.5, y: 0.85), scale: sc))
            }
            for dc in [0, 1] { used.insert(idx(k.c + dc, k.r)) }
            let quarrySite = Pt(Double(k.c) + 1, Double(k.r) + 1.4)
            sim.sites[.stone, default: []].append(quarrySite)
            registerWork([siteKey(.stone, quarrySite)], nodes: rockNodes, cells: [idx(k.c, k.r), idx(k.c + 1, k.r)])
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
            sim.sites[.hunt, default: []].append(Pt(Double(s.c) + 0.5, Double(s.r) + 1))
            used.insert(idx(s.c, s.r))
        }

        // Ruộng bí có bù nhìn.
        for f in pick(freeSpots { c, r in view(c, r) && [-1, 0, 1].allSatisfy { self.free(c + $0, r) } }, 1, 0, rand) {
            var fieldNodes: [SKNode] = [put(f.c, f.r, "update010/Deco/18.png", 0.55, 0, -6)]
            for d in [-1, 1] {
                fieldNodes.append(put(f.c + d, f.r, rand.next() < 0.5 ? "update010/Deco/13.png" : "update010/Deco/12.png", 1, rnd() * 16, 8))
                fieldNodes.append(put(f.c + d, f.r, "update010/Deco/12.png", 0.8, rnd() * 30, -18))
            }
            for d in [-1, 0, 1] { used.insert(idx(f.c + d, f.r)) }
            let fieldSites = [Pt(Double(f.c) - 0.5, Double(f.r) + 1.2), Pt(Double(f.c) + 1.5, Double(f.r) + 1.2)]
            sim.sites[.farm, default: []].append(contentsOf: fieldSites)
            registerWork(fieldSites.map { siteKey(.farm, $0) }, nodes: fieldNodes, cells: [-1, 0, 1].map { idx(f.c + $0, f.r) })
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
        for h in herds { sim.addHerd(h.c, h.r, count: 3 + rand.int(3)) }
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

    /// Chỗ làm của dân: rừng gần thành (đốn củi); mỏ vàng, mỏ đá, ruộng do `drawResources` ghi.
    private func addWorkers(_ rand: Mulberry32) {
        let m = map, cap = m.capital
        var forests: [(c: Int, r: Int, d: Double)] = []
        for r in 0..<m.rows {
            for c in 0..<m.cols where m.treesAt(c, r) >= 4 && m.ownerAt(c, r) == .own && m.walkable(c, r) {
                forests.append((c, r, hypot(Double(c - cap.col), Double(r - cap.row))))
            }
        }
        forests.sort { $0.d < $1.d }
        sim.sites[.wood] = forests.prefix(40).map { Pt(Double($0.c) + 0.5, Double($0.r) + 0.5) }
        if sim.sites[.farm]?.isEmpty ?? true { sim.sites[.farm] = [Pt(Double(cap.col) + 3.5, Double(cap.row) + 4.5)] }
        if sim.sites[.hunt]?.isEmpty ?? true { sim.sites[.hunt] = sim.sites[.farm] }
        for j in [Job.gold, .stone] where sim.sites[j]?.isEmpty ?? true { sim.sites[j] = sim.sites[.wood] }
    }

    /// Đồng bộ dân làng với kinh tế: số người từng việc.
    func setVillagers(_ jobs: [Job: Int]) {
        sim.setVillagers(eliminated ? [:] : jobs)
        for f in sim.takeFelled() { fell(f.c, f.r) }
        for e in sim.takeExhausted() { exhaust(e.job, Pt(e.x, e.y)) }
    }

    /// Một chỗ làm có hình (mỏ, đống đá, ruộng bù nhìn). Khi mọi chỗ làm của nó cạn thì hình mờ đi và ô trả về đất trống.
    private final class Workplace {
        var keys: Set<String>
        let nodes: [SKNode]
        let cells: [Int]
        init(keys: [String], nodes: [SKNode], cells: [Int]) {
            self.keys = Set(keys)
            self.nodes = nodes
            self.cells = cells
        }
    }
    private var workplaces: [String: Workplace] = [:]

    private func siteKey(_ job: Job, _ p: Pt) -> String { "\(job.rawValue),\(p.x),\(p.y)" }

    private func registerWork(_ keys: [String], nodes: [SKNode], cells: [Int]) {
        let w = Workplace(keys: keys, nodes: nodes, cells: cells)
        for k in keys { workplaces[k] = w }
    }

    /// Chỗ làm `p` cạn: bỏ khỏi bản đồ; hết mọi chỗ của hình đó thì dọn hình, ô thành đất trống.
    private func exhaust(_ job: Job, _ p: Pt) {
        let key = siteKey(job, p)
        guard let w = workplaces.removeValue(forKey: key) else { return }
        w.keys.remove(key)
        if w.keys.isEmpty {
            for n in w.nodes {
                n.run(.sequence([.fadeOut(withDuration: 0.8), .removeFromParent()]))
            }
            for i in w.cells { used.remove(i) }
        }
    }

    /// Cây đổ: hình cây nghiêng rồi mờ đi, ô đó thành đất trống.
    private func fell(_ c: Int, _ r: Int) {
        let i = idx(c, r)
        for n in treeNodes.removeValue(forKey: i) ?? [] {
            n.run(.sequence([.group([.rotate(byAngle: .pi / 2, duration: 0.6), .fadeOut(withDuration: 0.6)]), .removeFromParent()]))
        }
        used.remove(i)
    }

    /// Người chơi chỉ chỗ cho dân làng tới làm (toạ độ cảnh của bản đồ này).
    func sendVillagers(at p: CGPoint) -> Bool {
        let c = Int(floor(p.x / 64)), r = Int(floor(-p.y / 64))
        guard c >= 0, r >= 0, c < map.cols, r < map.rows, map.walkable(c, r), map.ownerAt(c, r) == .own, !sim.villagers.isEmpty else { return false }
        sim.villagerSite = Pt(Double(c) + 0.5, Double(r) + 0.5)
        for v in sim.villagers {
            v.goal = nil
            v.working = 0
        }
        showMarker(CGPoint(x: CGFloat(c) * 64 + 32, y: CGFloat(r) * 64 + 40))
        return true
    }

    /// Dân làng về làm việc của mình như cũ.
    func freeVillagers() { sim.villagerSite = nil }

    /// Người chơi ra lệnh cho Vua đi tới chỗ chạm.
    func commandKing(at p: CGPoint) -> Bool {
        let c = Int(floor(p.x / 64)), r = Int(floor(-p.y / 64))
        guard c >= 0, r >= 0, c < map.cols, r < map.rows, sim.commandKing(to: (c, r)) else { return false }
        showMarker(CGPoint(x: CGFloat(c) * 64 + 32, y: CGFloat(r) * 64 + 40))
        return true
    }

    // MARK: - Lính, Vua (vẽ theo mô phỏng)

    /// Đồng bộ số lính với kinh tế. Lính mới bước ra từ cửa nhà luyện loại đó; sao theo cấp loại lính (`town`).
    func setSoldiers(_ e: Economy, town: Town? = nil) {
        for t in SoldierType.allCases {
            let level = town?.unitLevel(t) ?? 1
            if let was = unitLevelsDrawn[t], level > was { celebrateUnits(t, level) }
            unitLevelsDrawn[t] = level
            sim.setStars(t, level)
            let want = eliminated ? 0 : e.count(t)
            // Lính đang rời nước đi đánh không tính là lính ở nhà.
            var have = sim.soldiers.filter { $0.type == t && $0.leaving == nil }.count
            while have < want {
                if pendingCharm > 0 {
                    // Lính vừa bị Tiên Tri nước này thôi miên: hiện ngay ở chỗ quân địch, dáng tím.
                    pendingCharm -= 1
                    let u = sim.addSoldier(t, stars: level, at: charmSpot())
                    u.charmed = Self.charmSeconds
                } else {
                    sim.addSoldier(t, stars: level, at: town.flatMap { doorFor(t, $0) })
                }
                have += 1
            }
            while have > want { sim.removeSoldier(t); have -= 1 }
        }
    }

    /// Lính đi đánh rời nước: đi bộ ra mép bản đồ phía nước địch rồi biến mất (không hiện tức thì ở chỗ khác).
    /// `dir`: hướng từ thủ đô nước này tới thủ đô nước địch.
    /// `dir` nil (hai nước không sát nhau trên bản đồ): lính đi bộ về thành mình rồi biến, không đi qua mép.
    func dispatch(force: [SoldierType: Int], toward dir: (Double, Double)?) {
        let p = exitPoint(dir)
        if dir != nil, force.values.contains(where: { $0 > 0 }) { drawRoad(to: p) }
        // Đội hình: lính phòng thủ cao đi trước (hàng gần mép), cung và tu sĩ đi sau.
        var slot = 0
        for t in SoldierType.allCases.sorted(by: { $0.armor < $1.armor }) {
            slot += sim.dispatch(t, count: force[t] ?? 0, to: p, slot: slot)
        }
    }

    /// Lính đóng ở thuộc địa về thủ đô: đi bộ ra mép bản đồ phía thủ đô (đường nét đứt mờ dần sau vài giây).
    func sendHome(_ force: [SoldierType: Int], toward dir: (Double, Double)?) {
        dispatch(force: force, toward: dir)
        let roads = roadNodes
        roadNodes = []
        for r in roads { r.run(.sequence([.wait(forDuration: 6), .fadeOut(withDuration: 1.5), .removeFromParent()])) }
    }

    /// Lính từ thuộc địa về tới thủ đô: vào từ mép bản đồ phía thuộc địa rồi đi bộ về thành.
    func arrive(_ force: [SoldierType: Int], from dir: (Double, Double)?) {
        let p = exitPoint(dir)
        for t in SoldierType.allCases where (force[t] ?? 0) > 0 {
            sim.recall(t, count: force[t] ?? 0, from: p, stars: unitLevelsDrawn[t] ?? 1)
        }
    }

    /// Đường hành quân trên bản đồ nước: nét đứt từ thủ đô tới mép bản đồ phía địch, lính đi theo đường đó.
    private var roadNodes: [SKNode] = []

    /// Lính vừa bị Tiên Tri nước này thôi miên, chờ `setSoldiers` thêm vào (vẽ tím ở chỗ quân địch).
    private var pendingCharm = 0
    static let charmSeconds = 20.0

    /// Chỗ lính bị thôi miên hiện ra: giữa đoàn quân địch đang đánh; không có trận thì trước cổng thành.
    private func charmSpot() -> Pt? {
        guard let b = fight, !b.pos.isEmpty else { return nil }
        let p = b.pos[Int.random(in: 0..<b.pos.count)]
        let c = Int(p.x / 64), r = Int(p.y / 64)
        guard c >= 0, r >= 0, c < map.cols, r < map.rows, map.walkable(c, r) else { return nil }
        return Pt(Double(p.x) / 64, Double(p.y) / 64)
    }

    /// Tiên Tri bên đánh thôi miên lính nước này: vài lính tím bước ra từ cổng, đi sang đoàn quân địch rồi nhập vào.
    private func charmedLeave(count: Int) {
        guard let b = fight else { return }
        let goal = b.pos.first ?? b.entry
        let gate = CGPoint(x: castlePos.x, y: castlePos.y + 90)
        for i in 0..<min(count, 6) {
            let t = LocalView.armyTypes[i % LocalView.armyTypes.count]
            let s = soldierSprite(b.attackerColor, t, "run", at: CGPoint(x: gate.x + CGFloat(i * 18 - 45), y: gate.y))
            s.isHidden = false
            s.color = SKColor(rgb: 0xB66DFF)
            s.colorBlendFactor = 0.5
            s.zPosition = 800
            let mark = SKLabelNode(text: "🌀")
            mark.fontSize = 20
            mark.verticalAlignmentMode = .center
            mark.position = CGPoint(x: 0, y: 70)
            mark.run(.repeatForever(.rotate(byAngle: -.pi * 2, duration: 1.4)))
            s.addChild(mark)
            if goal.x < gate.x { s.xScale = -abs(s.xScale) }
            s.run(.sequence([.wait(forDuration: Double(i) * 0.15),
                             .move(to: pt(goal.x + CGFloat.random(in: -30...30), goal.y + CGFloat.random(in: -20...20)), duration: 2.2),
                             .fadeOut(withDuration: 0.6), .removeFromParent()]))
        }
    }

    /// Tiên Tri thôi miên: vòng sáng tím toả ra ở thủ đô, số lính bị thôi miên hiện trên đầu.
    /// `ours`: Tiên Tri của nước này kéo lính địch sang (lính mới vẽ tím); false: Tiên Tri địch kéo lính nước này đi.
    func mindWave(count: Int, ours: Bool = true) {
        if ours { pendingCharm += count } else { charmedLeave(count: count) }
        let ring = SKShapeNode(circleOfRadius: 40)
        ring.strokeColor = SKColor(rgb: 0xB66DFF)
        ring.lineWidth = 8
        ring.glowWidth = 8
        ring.yScale = 0.45
        ring.position = pt(castlePos.x, castlePos.y)
        ring.zPosition = 900
        root.addChild(ring)
        ring.run(.sequence([.group([.scale(to: 6, duration: 1.2), .fadeOut(withDuration: 1.2)]), .removeFromParent()]))
        let label = SKLabelNode(text: "🔮 -\(count)")
        label.fontName = "AvenirNext-Heavy"
        label.fontSize = 22
        label.fontColor = SKColor(rgb: 0xE0C2FF)
        label.position = CGPoint(x: ring.position.x, y: ring.position.y + 70)
        label.zPosition = 901
        root.addChild(label)
        label.run(.sequence([.group([.moveBy(x: 0, y: 40, duration: 1.6), .fadeOut(withDuration: 1.6)]), .removeFromParent()]))
    }

    private func drawRoad(to p: Pt) {
        let path = CGMutablePath()
        path.move(to: pt(castlePos.x, castlePos.y))
        path.addLine(to: pt(CGFloat(p.x) * 64, CGFloat(p.y) * 64))
        let dashed = path.copy(dashingWithPhase: 0, lengths: [14, 10])
        let road = SKShapeNode(path: dashed)
        road.strokeColor = SKColor(white: 1, alpha: 0.55)
        road.lineWidth = 6
        road.lineCap = .round
        road.zPosition = -600
        root.addChild(road)
        roadNodes.append(road)
    }

    private func exitPoint(_ dir: (Double, Double)?) -> Pt {
        guard let dir = dir else { return Pt(Double(castlePos.x) / 64, Double(castlePos.y) / 64) }
        let e = entryPoint(dir.0, dir.1)
        return Pt(Double(e.x) / 64, Double(e.y) / 64)
    }

    /// Lính đi đánh về (sau trận): những con đang rời nước quay lại; thiếu so với số ở nhà thì vào từ mép bản đồ
    /// phía nước địch rồi đi bộ về nhà. `home`: số lính ở nhà sau trận (theo MatchFlow).
    func recallArmy(home: [SoldierType: Int], toward dir: (Double, Double)?) {
        for u in sim.soldiers where u.leaving != nil { u.leaving = nil }
        for r in roadNodes { r.run(.sequence([.fadeOut(withDuration: 1), .removeFromParent()])) }
        roadNodes = []
        let p = exitPoint(dir)
        for t in SoldierType.allCases {
            let have = sim.soldiers.filter { $0.type == t }.count
            sim.recall(t, count: (home[t] ?? 0) - have, from: p, stars: unitLevelsDrawn[t] ?? 1)
        }
    }

    private var allyNodes: [SKSpriteNode] = []
    private var alliesDrawn: [String] = []

    /// Quân nước khác sang bảo vệ: đứng canh thành hàng bên trái cổng thành, màu nước gửi quân.
    func setAllies(_ allies: [(TeamColor, Int)]) {
        let key = allies.map { "\($0.0.rawValue)\($0.1)" }
        if key == alliesDrawn { return }
        alliesDrawn = key
        for n in allyNodes { n.removeFromParent() }
        allyNodes = []
        let gate = CGPoint(x: castlePos.x, y: castlePos.y + 70)
        var i = 0
        for (team, count) in allies {
            for j in 0..<count {
                let type = LocalView.armyTypes[j % 3]
                let a = Art.unit(team, type, "idle")
                let s = SKSpriteNode(texture: a.frames[0])
                s.setScale(type == "Lancer" ? 0.55 : 0.9)
                let x = gate.x - 200 - CGFloat(i % 3) * 52, y = gate.y + CGFloat(i / 3) * 46
                s.position = pt(x, y)
                s.zPosition = y / 10
                Art.animate(s, a.frames, fps: a.fps, start: Int.random(in: 0..<a.frames.count))
                s.alpha = 0
                s.run(.fadeIn(withDuration: 0.5))
                root.addChild(s)
                allyNodes.append(s)
                i += 1
            }
        }
    }

    /// Cửa nhà luyện loại lính `t` (lần lượt từng nhà): mở cửa, trả về chỗ đứng (ô) trước cửa.
    private func doorFor(_ t: SoldierType, _ town: Town) -> Pt? {
        let homes = town.buildings.filter { $0.kind == t.trainedAt }.compactMap { spotOf[$0.id] }
        guard !homes.isEmpty else { return nil }
        doorTurn += 1
        let sp = homes[doorTurn % homes.count]
        let q = at(sp.col, sp.row)
        door(CGPoint(x: q.x, y: q.y - 6))
        return Pt(Double(q.x) / 64, Double(q.y) / 64 + 0.35)
    }

    /// Nâng cấp cả loại lính: lính loại đó loé sáng, chữ chúc mừng trên nhà luyện.
    private func celebrateUnits(_ t: SoldierType, _ level: Int) {
        if onScreen { Sound.shared.play("levelup", volume: 0.6) }
        for u in sim.soldiers where u.type == t && u.state != .dead {
            guard let n = unitNodes[u.id] else { continue }
            let glow = SKSpriteNode(texture: Art.glow)
            glow.color = SKColor(rgb: 0xFFE066)
            glow.colorBlendFactor = 1
            glow.blendMode = .add
            glow.setScale(0.5)
            glow.position = CGPoint(x: 0, y: 10)
            glow.zPosition = -0.5
            n.node.addChild(glow)
            glow.run(.sequence([.group([.scale(to: 0.9, duration: 0.5), .fadeOut(withDuration: 0.9)]), .removeFromParent()]))
            n.node.run(.sequence([.moveBy(x: 0, y: 18, duration: 0.15), .moveBy(x: 0, y: -18, duration: 0.15)]))
        }
        celebrate(at: CGPoint(x: castlePos.x, y: castlePos.y - 60), text: "\(t.title) lên \(level) sao!", big: false)
    }

    /// Lính của mình ở điểm chạm (toạ độ cảnh), nil nếu không trúng.
    func soldierType(at p: CGPoint) -> SoldierType? {
        var best: (SoldierType, CGFloat)?
        for u in sim.soldiers where u.state != .dead {
            let x = CGFloat(u.x) * 64, y = -CGFloat(u.y) * 64 + 10
            let d = hypot(p.x - x, p.y - y)
            if d < 46, best == nil || d < best!.1, let t = u.type { best = (t, d) }
        }
        return best?.0
    }

    /// Ra lệnh cho lính đi tới chỗ chạm (toạ độ cảnh SpriteKit của bản đồ này). `type` nil = tất cả.
    @discardableResult
    func command(_ type: SoldierType?, at p: CGPoint) -> Int {
        let c = Int(floor(p.x / 64)), r = Int(floor(-p.y / 64))
        guard c >= 0, r >= 0, c < map.cols, r < map.rows else { return 0 }
        var n = sim.command(type, to: (c, r))
        // Chọn tất cả: Vua cũng đi cùng quân.
        if type == nil && sim.commandKing(to: (c, r)) { n += 1 }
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
        onScreen = visible
        sim.step(dt, war: war)
        updateGuest()
        // Số máu bị trừ nổi lên trên đầu (chỉ vẽ khi đang xem bản đồ này).
        let pops = sim.takePops()
        if visible {
            for p in pops.prefix(14) { floatDamage(p) }
        }
        // Thám hiểm: quân và dân tới đâu thì ô đó sáng và giữ luôn; vùng quanh thành luôn sáng.
        if LocalView.exploring {
            for u in sim.units where !u.inside && u.state != .dead {
                fog.reveal(Int(u.x), Int(u.y), radius: u.kind == .king ? 4 : 3)
            }
            // Đang có trận trên bản đồ này: lính đánh (vẽ riêng, không phải lính sim) đánh quanh thành, nên sáng vùng thành.
            if fight != nil { fog.reveal(map.capital.col, map.capital.row, radius: 9) }
            fog.reveal(map.capital.col, map.capital.row, radius: 5)
        } else {
            fog.revealAll()
        }
        fog.update(dt)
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
                n.node.alpha = 0
                n.node.run(.fadeIn(withDuration: 0.6))
            }
            if visible {
                draw(n, u)
                let picked = u.kind == .king ? kingPicked : u.kind == .villager ? villagersPicked : (u.type.map { selected?($0) ?? false } ?? false)
                n.ring.isHidden = !((u.kind == .soldier || u.kind == .king || u.kind == .villager) && u.state != .dead && picked)
                n.ring.strokeColor = u.order != nil ? SKColor(rgb: 0xFFE066) : .white
                n.ring.setScale(u.kind == .king ? 0.8 * LocalView.kingScale : 1)
            }
        }
        for (id, n) in unitNodes where !alive.contains(id) {
            n.node.removeFromParent()
            unitNodes[id] = nil
        }
        let spells = sim.takeSpells()
        guard visible else { return }
        for d in sim.takeDoors() { door(CGPoint(x: CGFloat(d.x) * 64, y: CGFloat(d.y) * 64 - 30)) }
        for sp in spells {
            let p = CGPoint(x: CGFloat(sp.pos.x) * 64, y: CGFloat(sp.pos.y) * 64)
            if sp.heal { healGlow(at: p, radius: CGFloat(sp.radius) * 64, team: color) }
            else if sp.frost { frostFall(at: p, radius: CGFloat(sp.radius) * 64) }
            else { fireRain(at: p, radius: CGFloat(sp.radius) * 64) }
        }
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
        case .villager:
            // Dân cầm dụng cụ theo việc, mang đồ về thì vác gỗ / thịt / vàng (đá: vác tảng đá trên đầu).
            let tool: String
            switch u.job ?? .wood {
            case .wood: tool = "Axe"
            case .farm: tool = "Hammer"
            case .hunt: tool = "Knife"
            case .gold, .stone: tool = "Pickaxe"
            }
            let file: String
            if let c = u.carry {
                let item = c == .wood ? "Wood" : c == .gold ? "Gold" : c == .stone ? "" : "Meat"
                file = item.isEmpty ? (u.moving ? "Pawn_Run" : "Pawn_Idle") : (u.moving ? "Pawn_Run_\(item)" : "Pawn_Idle_\(item)")
            } else if u.working > 0 || u.swing > 0 {
                file = "Pawn_Interact_\(u.swing > 0 ? "Axe" : tool)"
            } else {
                file = u.moving ? "Pawn_Run_\(tool)" : "Pawn_Idle_\(tool)"
            }
            key = "pawn-\(file)"
            anim = Art.unit(color, "Pawn", file)
            scale = 0.8
        case .soldier, .king:
            let t = (u.type ?? .warrior).artName
            // Kiếm sĩ xen kẽ hai đòn chém.
            let a = u.swing > 0 ? (u.type == .warrior && u.hits % 2 == 0 ? "attack2" : "attack") : u.moving ? "run" : "idle"
            key = "\(t)-\(a)"
            anim = Art.unit(color, t, a)
            if u.type == .lancer && color != .goblin { scale = 0.55 }
            if u.kind == .king { scale *= LocalView.kingScale }
        }
        let dead = u.state == .dead || u.inside
        n.node.isHidden = dead || (u.kind == .king && kingAway)
        // Đá vác trên đầu (dân đục đá), thịt trên vai lính vừa hạ quái.
        let load: String? = u.carry == .stone ? "free/Terrain/Decorations/Rocks/Rock2.png" : (u.kind == .soldier && u.carry != nil ? "update010/Resources/Resources/M_Idle.png" : nil)
        if n.loadKey != load {
            n.loadKey = load
            n.load.texture = load.map { path($0) }
            n.load.setScale(1)
            n.load.size = n.load.texture?.size() ?? .zero
            n.load.setScale(u.kind == .soldier ? 0.35 : 0.8)
            n.load.isHidden = load == nil
        }
        n.load.position = CGPoint(x: 0, y: u.kind == .soldier ? 40 : 34)
        // Pháp sư: biểu tượng 🔥 trên đầu (để khác Tu sĩ), đặt cùng chỗ với ❄️ của Phù thuỷ. Quái đang bị băng: phủ màu xanh băng.
        if u.type == .mage, u.kind == .soldier, n.node.childNode(withName: "fx-fire") == nil {
            let flame = SKLabelNode(text: "🔥")
            flame.name = "fx-fire"
            flame.fontSize = 20
            flame.verticalAlignmentMode = .center
            flame.position = CGPoint(x: 0, y: 62)
            flame.zPosition = 5
            n.node.addChild(flame)
            flame.run(.repeatForever(.sequence([.scale(to: 1.15, duration: 0.4), .scale(to: 0.9, duration: 0.4)])))
        }
        if u.type == .witch, u.kind == .soldier, n.node.childNode(withName: "fx-snow") == nil {
            // Bông tuyết xoay nhẹ trên đầu Phù thuỷ.
            let flake = SKLabelNode(text: "❄️")
            flake.name = "fx-snow"
            flake.fontSize = 20
            flake.verticalAlignmentMode = .center
            flake.position = CGPoint(x: 0, y: 62)
            flake.zPosition = 5
            n.node.addChild(flake)
            flake.run(.repeatForever(.sequence([.rotate(byAngle: .pi / 6, duration: 0.6), .rotate(byAngle: -.pi / 6, duration: 0.6)])))
        }
        if u.frozen > 0 {
            n.sprite.color = SKColor(red: 0.55, green: 0.9, blue: 1, alpha: 1)
            n.sprite.colorBlendFactor = 0.55
        } else if u.charmed > 0 {
            // Bị thôi miên: tím nhấp nháy, nhạt dần trong 3 giây cuối.
            n.sprite.color = SKColor(rgb: 0xB66DFF)
            let pulse = 0.4 + 0.15 * sin(u.charmed * 5)
            n.sprite.colorBlendFactor = CGFloat(pulse * min(1, u.charmed / 3))
        } else {
            n.sprite.colorBlendFactor = 0
        }
        n.charmMark.isHidden = !(u.charmed > 0 && !dead)
        if dead { return }
        if n.animKey != key {
            n.animKey = key
            // Đặt cỡ khi tỉ lệ = 1: SpriteKit tính `size` theo tỉ lệ đang có, nếu không Vua (x2) lúc to lúc nhỏ.
            n.sprite.setScale(1)
            n.sprite.size = anim.frames[0].size()
            Art.animate(n.sprite, anim.frames, fps: anim.fps)
        }
        n.node.position = pt(x, y)
        // Hiệu ứng đánh nhau: vừa ra đòn thì bắn tên / tia chém; vừa mất máu thì nháy đỏ, giật lùi.
        if u.swing > n.lastSwing + 0.05 { onStrike(u) }
        n.lastSwing = u.swing
        if n.lastHp >= 0 && u.hp < n.lastHp - 0.01 && u.kind != .sheep { flashHit(n, u) }
        n.lastHp = u.hp
        // Hạ được quái thì nhảy lên mừng.
        if u.cheer > 0 { n.node.position.y += CGFloat(sin((0.8 - u.cheer) / 0.8 * .pi)) * 22 }
        // Vua trên tường thành vẽ đè lên thành.
        n.node.zPosition = (u.onWall ? castlePos.y + 3 : y) / 10
        n.sprite.xScale = scale * (u.faceLeft ? -1 : 1)
        n.sprite.yScale = scale
        let hurt = u.kind != .sheep && u.kind != .king && u.hp < u.maxHp - 0.5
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
        n.prophetMark.isHidden = !(u.kind == .soldier && u.type == .prophet)
        n.prophetMark.position = CGPoint(x: 0, y: n.stars.isHidden ? 48 : 64)
        n.charmMark.position = CGPoint(x: n.prophetMark.isHidden ? 0 : 18, y: n.stars.isHidden ? 52 : 68)
    }

    // MARK: - Hiệu ứng đánh nhau

    /// Một đòn vừa ra: Cung thủ bắn tên bay tới mục tiêu (khi buông dây), cận chiến có tia chém ở chỗ trúng.
    private func onStrike(_ u: SimUnit) {
        // Pháp sư, Tu sĩ: hiệu ứng phép vẽ theo `takeSpells` (lửa trời, vòng hồi máu).
        if u.type == .mage || u.type == .monk || u.type == .witch { return }
        guard let tid = u.target, let t = sim.units.first(where: { $0.id == tid }) else { return }
        let from = CGPoint(x: CGFloat(u.x) * 64, y: CGFloat(u.y) * 64 - 30)
        let to = CGPoint(x: CGFloat(t.x) * 64, y: CGFloat(t.y) * 64 - 28)
        if u.type == .archer {
            shootArrow(from: from, to: to, color: u.kind == .goblin ? .red : color, delay: 0.42)
        } else {
            let mid = CGPoint(x: from.x + (to.x - from.x) * 0.6, y: from.y + (to.y - from.y) * 0.6)
            slash(at: mid, delay: u.type == .lancer ? 0.12 : 0.18, big: u.type == .lancer || u.kind == .king)
        }
    }

    /// Pháp sư: mấy quả cầu lửa từ trời rơi xuống quanh `to` (toạ độ kiểu web, chân mục tiêu), chạm đất thì nổ và cháy một lúc.
    func fireRain(at to: CGPoint, radius: CGFloat, delay: Double = 0) {
        if onScreen { run(after: delay) { Sound.shared.play("fireball", volume: 0.5, gap: 0.2) } }
        let fire = Art.strip("update010/Effects/Fire/Fire.png", size: 128)
        let boom = Art.strip("update010/Effects/Explosion/Explosions.png", size: 192)
        // Vòng đỏ dưới đất báo vùng trúng lửa.
        let mark = SKShapeNode(ellipseOf: CGSize(width: radius * 2, height: radius * 1.1))
        mark.fillColor = SKColor(red: 1, green: 0.35, blue: 0.1, alpha: 0.22)
        mark.strokeColor = SKColor(red: 1, green: 0.5, blue: 0.15, alpha: 0.7)
        mark.lineWidth = 3
        mark.position = pt(to.x, to.y)
        mark.zPosition = (to.y - 30) / 10
        mark.alpha = 0
        root.addChild(mark)
        mark.run(.sequence([.wait(forDuration: delay), .fadeIn(withDuration: 0.15), .wait(forDuration: 0.5), .fadeOut(withDuration: 0.5), .removeFromParent()]))
        for k in 0..<3 {
            let p = CGPoint(x: to.x + CGFloat.random(in: -0.6...0.6) * radius, y: to.y + CGFloat.random(in: -0.3...0.3) * radius)
            let ball = SKSpriteNode(texture: fire[0])
            ball.setScale(0.75)
            // Lửa chúc đầu xuống (đuôi lửa hướng lên trời).
            ball.zRotation = .pi
            ball.position = pt(p.x + 60, p.y - 460)
            ball.zPosition = 1950
            ball.isHidden = true
            root.addChild(ball)
            Art.animate(ball, fire, fps: 14)
            ball.run(.sequence([
                .wait(forDuration: delay + Double(k) * 0.14), .unhide(),
                .move(to: pt(p.x, p.y - 20), duration: 0.32),
                .run { [weak self] in self?.blast(at: p, frames: boom) },
                .removeFromParent(),
            ]))
        }
    }

    /// Nổ và cháy ở chỗ lửa rơi trúng.
    private func blast(at p: CGPoint, frames: [SKTexture]) {
        if onScreen { Sound.shared.play("explosion", volume: 0.6, gap: 0.15) }
        let puff = SKSpriteNode(texture: frames[0])
        puff.position = pt(p.x, p.y - 30)
        puff.zPosition = (p.y + 40) / 10
        puff.setScale(0.8)
        root.addChild(puff)
        puff.run(.sequence([.animate(with: frames, timePerFrame: 0.06), .removeFromParent()]))
        let fire = Art.strip("free/Particle_FX/Fire_01.png", size: 64)
        let flame = SKSpriteNode(texture: fire[0])
        flame.position = pt(p.x, p.y - 10)
        flame.zPosition = (p.y + 20) / 10
        flame.setScale(1.1)
        root.addChild(flame)
        flame.run(.sequence([.repeat(.animate(with: fire, timePerFrame: 0.08), count: 4), .fadeOut(withDuration: 0.4), .removeFromParent()]))
    }

    /// Phù thuỷ: tuyết rơi xuống chỗ `to`; vùng băng hiện lên một lúc rồi tan (lúc đó quái trong vùng đứng yên).
    func frostFall(at to: CGPoint, radius: CGFloat, delay: Double = 0) {
        if onScreen { run(after: delay) { Sound.shared.play("heal", volume: 0.4, gap: 0.4) } }
        let frost = SKShapeNode(ellipseOf: CGSize(width: radius * 2, height: radius * 1.1))
        frost.fillColor = SKColor(red: 0.6, green: 0.92, blue: 1, alpha: 0.25)
        frost.strokeColor = SKColor(red: 0.8, green: 0.97, blue: 1, alpha: 0.9)
        frost.lineWidth = 3
        frost.position = pt(to.x, to.y)
        frost.zPosition = (to.y - 30) / 10
        frost.alpha = 0
        root.addChild(frost)
        frost.run(.sequence([.wait(forDuration: delay), .fadeIn(withDuration: 0.15), .wait(forDuration: 3.2), .fadeOut(withDuration: 0.6), .removeFromParent()]))
        for k in 0..<8 {
            let p = CGPoint(x: to.x + CGFloat.random(in: -0.9...0.9) * radius, y: to.y + CGFloat.random(in: -0.4...0.4) * radius)
            let flake = SKLabelNode(text: "❄️")
            flake.fontSize = 26
            flake.verticalAlignmentMode = .center
            flake.position = pt(p.x, p.y - 420)
            flake.zPosition = 1950
            flake.isHidden = true
            root.addChild(flake)
            flake.run(.sequence([
                .wait(forDuration: delay + Double(k) * 0.1), .unhide(),
                .move(to: pt(p.x, p.y - 10), duration: 0.5),
                .fadeOut(withDuration: 0.3),
                .removeFromParent(),
            ]))
        }
    }

    /// Tu sĩ hồi máu: vòng sáng xanh lá trên đất và hiệu ứng hồi máu của gói hình ở chỗ Tu sĩ.
    func healGlow(at p: CGPoint, radius: CGFloat, team: TeamColor) {
        if onScreen { Sound.shared.play("heal", volume: 0.5, gap: 0.4) }
        let ring = SKShapeNode(ellipseOf: CGSize(width: radius * 2, height: radius * 1.1))
        ring.fillColor = SKColor(red: 0.45, green: 1, blue: 0.4, alpha: 0.16)
        ring.strokeColor = SKColor(red: 0.6, green: 1, blue: 0.5, alpha: 0.8)
        ring.lineWidth = 3
        ring.position = pt(p.x, p.y)
        ring.zPosition = (p.y - 30) / 10
        ring.setScale(0.3)
        root.addChild(ring)
        ring.run(.sequence([.group([.scale(to: 1, duration: 0.35), .sequence([.wait(forDuration: 0.5), .fadeOut(withDuration: 0.5)])]), .removeFromParent()]))
        let fx = Art.strip("free/Units/\(team == .goblin ? TeamColor.red.rawValue : team.rawValue)_Units/Monk/Heal_Effect.png", size: 192)
        let e = SKSpriteNode(texture: fx[0])
        e.position = pt(p.x, p.y - 30)
        e.zPosition = (p.y + 30) / 10
        e.setScale(0.9)
        root.addChild(e)
        e.run(.sequence([.animate(with: fx, timePerFrame: 0.07), .removeFromParent()]))
    }

    /// Mũi tên bay theo đường cong từ `from` tới `to` (toạ độ kiểu web), xoay theo hướng bay, trúng thì loé sáng.
    func shootArrow(from: CGPoint, to: CGPoint, color team: TeamColor, delay: Double = 0) {
        if onScreen { run(after: delay) { Sound.shared.play("arrow", volume: 0.35, gap: 0.08) } }
        // Quái ném thuốc nổ thay vì bắn tên.
        let arrow = SKSpriteNode(texture: team == .goblin ? Art.frame("update010/Factions/Goblins/Troops/TNT/Dynamite/Dynamite.png", cols: 6, rows: 1, index: 0)
                                                          : path("free/Units/\(team.asset)_Units/Archer/Arrow.png"))
        arrow.setScale(0.55)
        arrow.position = pt(from.x, from.y)
        arrow.zPosition = 1900
        arrow.isHidden = true
        root.addChild(arrow)
        let d = hypot(to.x - from.x, to.y - from.y)
        let dur = max(0.15, Double(d) / 700)
        let lift = min(60, d * 0.25)
        let p0 = pt(from.x, from.y), p1 = pt(to.x, to.y)
        let fly = SKAction.customAction(withDuration: dur) { node, e in
            let f = CGFloat(e) / CGFloat(dur)
            let x = p0.x + (p1.x - p0.x) * f
            let y = p0.y + (p1.y - p0.y) * f + sin(f * .pi) * lift
            let dx = p1.x - p0.x, dy = (p1.y - p0.y) + cos(f * .pi) * lift * .pi
            node.position = CGPoint(x: x, y: y)
            node.zRotation = atan2(dy, dx)
        }
        arrow.run(.sequence([
            .wait(forDuration: delay), .unhide(), fly,
            .run { [weak self] in self?.slash(at: to, delay: 0, big: false) },
            .removeFromParent(),
        ]))
    }

    /// Tia chém loé sáng (vệt trắng chéo + hạt vàng) ở chỗ trúng đòn.
    func slash(at p: CGPoint, delay: Double, big: Bool) {
        if onScreen {
            swordFlip.toggle()
            let name = swordFlip ? "sword1" : "sword2"
            if delay > 0 { run(after: delay) { Sound.shared.play(name, volume: big ? 0.55 : 0.4, gap: 0.09) } }
            else { Sound.shared.play(name, volume: big ? 0.55 : 0.4, gap: 0.09) }
        }
        let n = SKNode()
        n.position = pt(p.x, p.y)
        n.zPosition = 1920
        n.alpha = 0
        root.addChild(n)
        let streak = SKSpriteNode(color: SKColor(rgb: 0xFFFBE8), size: CGSize(width: big ? 54 : 40, height: 5))
        streak.zRotation = CGFloat.random(in: -0.9 ... -0.4)
        streak.blendMode = .add
        n.addChild(streak)
        let glow = SKSpriteNode(texture: Art.spark)
        glow.color = SKColor(rgb: 0xFFD23F)
        glow.colorBlendFactor = 1
        glow.blendMode = .add
        glow.setScale(big ? 2.4 : 1.7)
        n.addChild(glow)
        for i in 0..<5 {
            let bit = SKSpriteNode(texture: Art.spark)
            bit.color = SKColor(rgb: 0xFFE066)
            bit.colorBlendFactor = 1
            bit.blendMode = .add
            bit.setScale(0.7)
            n.addChild(bit)
            let a = Double(i) / 5 * .pi * 2 + Double.random(in: 0...0.6)
            bit.run(.group([.moveBy(x: CGFloat(cos(a)) * 26, y: CGFloat(sin(a)) * 26 + 8, duration: 0.3), .fadeOut(withDuration: 0.3)]))
        }
        n.run(.sequence([
            .wait(forDuration: delay), .fadeIn(withDuration: 0.03),
            .group([.scale(to: 1.25, duration: 0.22), .fadeOut(withDuration: 0.22)]),
            .removeFromParent(),
        ]))
    }

    /// Trúng đòn: nháy đỏ và giật lùi nhẹ.
    private func flashHit(_ n: UnitNode, _ u: SimUnit) {
        if onScreen { Sound.shared.play("hit", volume: 0.3, gap: 0.12) }
        // Số máu vừa bị trừ bay lên trên đầu.
        let lost = max(1, Int((n.lastHp - u.hp).rounded()))
        let tag = SKLabelNode(text: "-\(lost)")
        tag.fontName = "AvenirNext-Heavy"
        tag.fontSize = 13
        tag.fontColor = SKColor(rgb: 0xFF5A4E)
        tag.verticalAlignmentMode = .bottom
        tag.position = CGPoint(x: 0, y: 40)
        tag.zPosition = 30
        n.node.addChild(tag)
        tag.run(.sequence([.group([.moveBy(x: 0, y: 26, duration: 0.8), .fadeOut(withDuration: 0.8)]), .removeFromParent()]))
        n.sprite.removeAction(forKey: "hit")
        n.sprite.color = SKColor(rgb: 0xFF3B30)
        n.sprite.run(.sequence([
            .colorize(withColorBlendFactor: 0.75, duration: 0.02),
            .colorize(withColorBlendFactor: 0, duration: 0.2),
        ]), withKey: "hit")
        let k: CGFloat = u.faceLeft ? 6 : -6
        n.sprite.run(.sequence([.moveBy(x: k, y: 0, duration: 0.05), .moveTo(x: 0, duration: 0.12)]), withKey: "knock")
    }

    /// Vòng hào quang dưới chân Vua: Kiếm sĩ đỏ (tăng sát thương), Cung thủ xanh lá (hồi máu),
    /// Kỵ thương vàng (tăng tốc). Sao càng nhiều vòng càng rộng; lính bước vào vòng thành cận vệ.
    private func drawAura(_ k: SimUnit) {
        let r = sim.auraRadius
        let type = k.type ?? .warrior
        aura.isHidden = false
        if auraDrawn.r != r || auraDrawn.type != type {
            auraDrawn = (r, type)
            aura.removeAllChildren()
            let rgb: UInt32 = type == .archer ? 0x6AD35A : type == .lancer ? 0xFFD23F : 0xE2504C
            let w = CGFloat(r) * 64 * 2, h = w * 0.6
            let fill = SKShapeNode(ellipseOf: CGSize(width: w, height: h))
            fill.fillColor = SKColor(rgb: rgb, alpha: 0.16)
            fill.strokeColor = SKColor(rgb: rgb, alpha: 0.9)
            fill.lineWidth = 4
            fill.glowWidth = 2
            aura.addChild(fill)
            // Sóng lan từ chân Vua ra mép vòng.
            let wave = SKShapeNode(ellipseOf: CGSize(width: w, height: h))
            wave.fillColor = .clear
            wave.strokeColor = SKColor(rgb: rgb, alpha: 0.8)
            wave.lineWidth = 3
            aura.addChild(wave)
            wave.run(.repeatForever(.sequence([
                .group([.scale(to: 0.15, duration: 0), .fadeAlpha(to: 0.9, duration: 0)]),
                .group([.scale(to: 1, duration: 1.4), .fadeAlpha(to: 0, duration: 1.4)]),
            ])))
            // Biểu tượng loại vòng: dấu cộng (hồi máu), kiếm (sát thương), tia (tốc độ) bay lên quanh vòng.
            let icon = type == .archer ? "✚" : type == .lancer ? "➤" : "⚔"
            for i in 0..<4 {
                let l = SKLabelNode(text: icon)
                l.fontSize = 22
                l.fontColor = SKColor(rgb: rgb)
                let a = Double(i) / 4 * .pi * 2 + 0.4
                l.position = CGPoint(x: CGFloat(cos(a)) * w * 0.36, y: CGFloat(sin(a)) * h * 0.36)
                l.alpha = 0
                aura.addChild(l)
                l.run(.sequence([.wait(forDuration: Double(i) * 0.5), .repeatForever(.sequence([
                    .group([.fadeAlpha(to: 0.9, duration: 0.3), .moveBy(x: 0, y: 14, duration: 0.3)]),
                    .group([.fadeOut(withDuration: 0.9), .moveBy(x: 0, y: 30, duration: 0.9)]),
                    .moveBy(x: 0, y: -44, duration: 0),
                    .wait(forDuration: 0.8),
                ]))]))
            }
        }
        let c = sim.auraCenter ?? k.pos
        aura.position = pt(CGFloat(c.x) * 64, CGFloat(c.y) * 64 + 8)
        aura.alpha = 0.75 + 0.25 * CGFloat(sin(clock * 2.5))
    }

    /// Vòng vũ khí quanh Vua (chế độ Chiến đấu).
    private func drawOwnRing(_ k: SimUnit) {
        let c = sim.auraCenter ?? k.pos
        let on = sim.ringOn
        ownRing.update(on: on, parent: root, center: pt(CGFloat(c.x) * 64, CGFloat(c.y) * 64 + 8), z: CGFloat(c.y) * 6.4 + 1,
                       radius: sim.ringRadius, type: k.type ?? .warrior, stars: k.stars, angle: sim.ringAngle)
        if on, ownRing.strikes != sim.ringStrikes {
            ownRing.strikes = sim.ringStrikes
            ownRing.burst(at: sim.ringHitSpots.map { pt(CGFloat($0.x) * 64, CGFloat($0.y) * 64) }, in: root)
        }
    }

    /// Vua người chơi ghé thăm: hình Vua đứng dưới thành, vòng vũ khí quay khi đang ở chế độ Chiến đấu.
    private func updateGuest() {
        guard let g = guest else {
            guestNode?.removeFromParent()
            guestNode = nil
            guestKey = ""
            guestRing.hide()
            return
        }
        let key = "\(g.color)-\(g.type.rawValue)"
        if guestNode == nil || guestKey != key {
            guestNode?.removeFromParent()
            let a = Art.unit(g.color, g.type.rawValue, "idle")
            let n = SKSpriteNode(texture: a.frames[0])
            n.setScale((g.type == .lancer ? 0.55 : 0.9) * LocalView.kingScale)
            Art.animate(n, a.frames, fps: a.fps, start: 0)
            root.addChild(n)
            guestNode = n
            guestKey = key
        }
        let cx = Double(map.capital.col) + 0.5, cy = Double(map.capital.row) + 2.4
        guestNode?.position = pt(CGFloat(cx) * 64, CGFloat(cy) * 64)
        guestNode?.zPosition = CGFloat(cy) * 6.4
        guestRing.update(on: g.ring, parent: root, center: pt(CGFloat(cx) * 64, CGFloat(cy) * 64 + 8), z: CGFloat(cy) * 6.4 + 1,
                         radius: Config.ringRadius(stars: g.stars), type: g.type, stars: g.stars, angle: clock * 3.4)
    }

    private func headOffset(_ u: SimUnit, _ scale: CGFloat) -> CGFloat { u.type == .lancer ? 112 * scale : 48 * scale }

    /// Vương miện xoay tròn và thanh máu vàng trên đầu Vua.
    private func drawKingExtras() {
        guard let k = sim.king, k.state != .dead else {
            kingStars.isHidden = true
            crown.isHidden = true
            kingBar.isHidden = true
            aura.isHidden = true
            ownRing.hide()
            return
        }
        drawAura(k)
        drawOwnRing(k)
        crown.isHidden = false
        kingBar.isHidden = false
        let t = clock
        let s: CGFloat = (k.type == .lancer ? 0.55 : 0.9) * LocalView.kingScale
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

    /// Loại đứng hàng sau trong trận (bắn tên, phép).
    private static func ranged(_ type: String) -> Bool { type == "Archer" || type == "Mage" || type == "Monk" || type == "Witch" }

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

    /// Quân địch (màu bên tấn công) vào từ mép bản đồ, Vua bên đánh dẫn đầu; quân thủ ra trước cổng thành dàn trận.
    /// `force`: số lính bên đánh theo loại; `defense`: số lính thủ đang ở nhà.
    func beginBattle(attacker: TeamColor, from dir: (Double, Double), force: [SoldierType: Int], kingType: SoldierType?, defense: Int) {
        clearBattle()
        let entry = entryPoint(dir.0, dir.1)
        let home = castlePos
        let aTypes = LocalView.spriteTypes(force, max: 14)
        // Lính thủ là lính thật của nước này (kéo tới chỗ bị đánh), không vẽ thêm hình giả.
        let nd = 0
        let dTypes = (0..<nd).map { LocalView.armyTypes[$0 % 3] }
        let attackers = aTypes.map { soldierSprite(attacker, $0, "run", at: entry) }
        let defenders = dTypes.enumerated().map { i, t -> SKSpriteNode in
            let a = Double(i) / Double(max(1, nd)) * .pi * 2
            return soldierSprite(color, t, "run", at: CGPoint(x: home.x + CGFloat(cos(a)) * 150, y: home.y + 110 + CGFloat(sin(a)) * 70))
        }
        let clash = SKLabelNode(text: "⚔")
        clash.isHidden = true
        root.addChild(clash)
        let b = LocalBattle(attackers: attackers, defenders: defenders, entry: entry, clash: clash)
        b.attackerTypes = aTypes
        b.defenderTypes = dTypes
        b.attackerColor = attacker
        b.defenderStart = defenders.map { CGPoint(x: $0.position.x, y: -$0.position.y) }
        b.pos = attackers.map { _ in entry }
        // Đường đi trên bản đồ từ mép tới trước cổng thành (vòng qua rừng, núi, nước; không đi xuyên).
        let g = sim.gate
        let goalCell = (c: max(0, min(map.cols - 1, Int(g.x))), r: max(0, min(map.rows - 1, Int(g.y) + 2)))
        b.route = sim.findPath(from: Pt(Double(entry.x) / 64, Double(entry.y) / 64), to: goalCell)
            .map { CGPoint(x: CGFloat($0.x) * 64, y: CGFloat($0.y) * 64) }
        b.leg = attackers.map { _ in 0 }
        if let kt = kingType {
            // Vua bên đánh: to gấp 3 lần lính thường, đi đầu đoàn quân.
            let k = soldierSprite(attacker, kt.rawValue, "run", at: entry)
            k.setScale((kt == .lancer ? 0.55 : 0.9) * LocalView.kingScale)
            b.king = k
            b.kingType = kt.rawValue
            b.kingPos = entry
        }
        let bar = HPBar(width: 150, height: 12, color: SKColor(rgb: 0xE0463A))
        bar.isHidden = true
        bar.zPosition = 1950
        root.addChild(bar)
        b.bar = bar
        // Bên đánh tới từ phía nào thì đứng phía đó của trận.
        b.side = entry.x < home.x ? -1 : 1
        fight = b
    }

    /// Chia lính bên đánh thành tối đa `max` hình, theo tỉ lệ từng loại.
    private static func spriteTypes(_ force: [SoldierType: Int], max cap: Int) -> [String] {
        let total = force.values.reduce(0, +)
        guard total > 0 else { return [] }
        let n = min(cap, total)
        var out: [String] = []
        for t in [SoldierType.warrior, .lancer, .archer, .mage, .monk, .witch, .prophet] {
            let k = Int((Double(force[t] ?? 0) / Double(total) * Double(n)).rounded())
            out += Array(repeating: t.artName, count: k)
        }
        while out.count > n { out.removeLast() }
        if out.isEmpty { out = [SoldierType.warrior.rawValue] }
        return out
    }

    /// Chỗ đứng khi giáp trận với lính thủ: cận chiến đứng thành cặp trước cổng, cung thủ đứng sau bắn tên.
    private func battleSlot(_ b: LocalBattle, attacker: Bool, _ i: Int) -> CGPoint {
        let home = castlePos
        let c = CGPoint(x: home.x, y: home.y + 190)
        let types = attacker ? b.attackerTypes : b.defenderTypes
        let s: CGFloat = attacker ? b.side : -b.side
        if LocalView.ranged(types[i]) {
            let k = types[..<i].filter { LocalView.ranged($0) }.count
            return CGPoint(x: c.x + s * (250 + CGFloat(k % 2) * 40), y: c.y + CGFloat(k) * 55 - 70)
        }
        let k = types[..<i].filter { !LocalView.ranged($0) }.count
        let pair = k % 7
        let col = pair % 4, row = pair / 4
        let base = CGPoint(x: c.x + (CGFloat(col) - 1.5) * 105 * 0.9, y: c.y + CGFloat(row) * 80 - 30 + CGFloat(col % 2) * 20)
        let extra: CGFloat = k >= 7 ? 46 : 0
        return CGPoint(x: base.x + s * (34 + extra), y: base.y + (k >= 7 ? 14 : 0))
    }

    /// Vây quanh một mục tiêu (Vua, nhà chính, nhà kho): cận chiến sát chân, cung thủ đứng xa hơn.
    private func siegeSlot(_ b: LocalBattle, _ i: Int, around c: CGPoint, radius r: CGFloat) -> CGPoint {
        let archer = LocalView.ranged(b.attackerTypes[i])
        let n = max(1, b.attackers.count)
        // Vây nửa vòng phía trước nhà (phía cổng), không đứng sau lưng nhà.
        let a = CGFloat.pi * (0.1 + 0.8 * CGFloat(i) / CGFloat(max(1, n - 1)))
        let rr = archer ? r + 90 : r
        return CGPoint(x: c.x + cos(a) * rr, y: c.y + sin(a) * rr * 0.55 + 20)
    }

    /// Khoảng cách (ô) từ một nhà tới nhà chính: đánh sập từ ngoài vào trong.
    func distanceFromCastle(_ id: Int) -> Double {
        guard let sp = spotOf[id] else { return 0 }
        return hypot(Double(sp.col - castleSpot.col), Double(sp.row - castleSpot.row))
    }

    /// Chỗ đang bị đánh (ô, toạ độ thực) để lính và Vua nước này kéo tới: trước cổng khi giáp trận, quanh nhà đang bị đánh.
    func battleFocus(_ battle: Battle) -> Pt {
        let home = castlePos
        var p = CGPoint(x: home.x, y: home.y + 190)
        // Đánh một nhà: cả quân bên đánh lẫn lính thủ đều tập trung quanh nhà được nhắm.
        if battle.kind == .strike, let id = battle.targetId, let q = buildingPoint(id) {
            return Pt(Double(q.x) / 64, Double(q.y + 60) / 64)
        }
        switch battle.stage {
        case .king: p = CGPoint(x: home.x, y: home.y + 110)
        case .castle: p = CGPoint(x: home.x, y: home.y + 120)
        case let .storage(id), let .building(id):
            if let q = buildingPoint(id) { p = CGPoint(x: q.x, y: q.y + 60) }
        default:
            // Đánh một nhà: ra chặn ở nhà bị nhắm.
            if battle.kind == .strike, let id = battle.targetId, let q = buildingPoint(id) { p = CGPoint(x: q.x, y: q.y + 60) }
        }
        return Pt(Double(p.x) / 64, Double(p.y) / 64)
    }

    /// Nhà đang bị đánh: tối đi, có khói và lửa, vết nứt lan dần theo mức máu đã mất (trước khi sập hẳn).
    func showDamage(_ id: Int, hp: Double) {
        guard let n = buildingNodes[id]?.node else { return }
        let d = CGFloat(1 - max(0, min(1, hp)))
        damagedIds.insert(id)
        for c in n.children where c.name == nil {
            if let sp = c as? SKSpriteNode {
                sp.color = SKColor(red: 0.12, green: 0.05, blue: 0.02, alpha: 1)
                sp.colorBlendFactor = 0.5 * d
            }
        }
        if n.childNode(withName: "dmg") == nil {
            let fx = SKNode()
            fx.name = "dmg"
            fx.zPosition = 6
            let fire = Art.strip("free/Particle_FX/Fire_01.png", size: 64)
            let flame = SKSpriteNode(texture: fire[0])
            flame.name = "dmg-fire"
            flame.position = CGPoint(x: -14, y: 40)
            flame.setScale(0.7)
            flame.run(.repeatForever(.animate(with: fire, timePerFrame: 0.08)))
            fx.addChild(flame)
            let smoke = SKShapeNode(circleOfRadius: 14)
            smoke.name = "dmg-smoke"
            smoke.fillColor = SKColor(white: 0.25, alpha: 0.6)
            smoke.strokeColor = .clear
            smoke.position = CGPoint(x: 10, y: 60)
            smoke.run(.repeatForever(.sequence([.group([.moveBy(x: 4, y: 40, duration: 1.6), .fadeOut(withDuration: 1.6), .scale(to: 2.2, duration: 1.6)]), .run { [weak smoke] in smoke?.position = CGPoint(x: 10, y: 60); smoke?.alpha = 1; smoke?.setScale(1) }])))
            fx.addChild(smoke)
            let crack = SKShapeNode()
            let path = CGMutablePath()
            path.move(to: CGPoint(x: -18, y: 6))
            path.addLine(to: CGPoint(x: -4, y: 18))
            path.addLine(to: CGPoint(x: -10, y: 30))
            path.addLine(to: CGPoint(x: 6, y: 44))
            crack.path = path
            crack.strokeColor = SKColor(red: 0.08, green: 0.04, blue: 0.02, alpha: 0.9)
            crack.lineWidth = 2.5
            crack.name = "dmg-crack"
            fx.addChild(crack)
            n.addChild(fx)
        }
        if let fx = n.childNode(withName: "dmg") {
            fx.alpha = min(1, 0.25 + d)
            fx.childNode(withName: "dmg-crack")?.alpha = d
            fx.childNode(withName: "dmg-fire")?.alpha = min(1, 0.2 + d)
        }
    }

    /// Hết trận: nhà còn lại trở về nguyên trạng.
    func clearDamage() {
        for id in damagedIds {
            guard let n = buildingNodes[id]?.node else { continue }
            n.childNode(withName: "dmg")?.removeFromParent()
            for c in n.children { (c as? SKSpriteNode)?.colorBlendFactor = 0 }
        }
        damagedIds.removeAll()
    }

    /// Vị trí (toạ độ kiểu web) của một công trình theo id.
    private func buildingPoint(_ id: Int) -> CGPoint? {
        guard let sp = spotOf[id] else { return nil }
        return at(sp.col, sp.row)
    }

    /// Vẽ trận theo đúng diễn biến trong MatchFlow: tiến vào (Vua dẫn đầu), đánh lính thủ, rồi vây đánh Vua,
    /// đánh sập nhà chính (hoặc phá nhà kho khi đi cướp). Lính chết ngã xuống theo số lính thật còn lại.
    func updateBattle(_ battle: Battle, defenseLeft: Int, now t: Double) {
        guard let b = fight else { return }
        let dt = CGFloat(min(0.1, max(0, t - b.lastT)))
        b.lastT = t
        // Quân chỉ hiện ra khi đã tới biên giới; Flow chỉ cho đánh sau khi quân đi bộ tới thành.
        let marching = battle.elapsed < battle.landing
        let home = castlePos
        // Số hình còn sống theo tỉ lệ lính thật.
        let aliveA = Int((Double(b.attackers.count) * battle.forceLeft / battle.forceStart).rounded(.up))
        let aliveD = battle.defendStart > 0 ? Int((Double(b.defenders.count) * Double(defenseLeft) / battle.defendStart).rounded(.up)) : 0
        fell(b.attackers, keep: aliveA, &b.fallenA)
        fell(b.defenders, keep: aliveD, &b.fallenD)
        // Mục tiêu theo giai đoạn.
        var target: CGPoint?
        var radius: CGFloat = 110
        var hp: Double?
        switch battle.stage {
        case .king:
            target = CGPoint(x: home.x, y: home.y + 60)
            radius = 70
            hp = battle.kingHP / max(1, battle.kingMax)
        case .castle:
            target = CGPoint(x: home.x, y: home.y + 20)
            radius = 150
            hp = battle.castleHP / max(1, battle.castleMax)
        case let .storage(id), let .building(id):
            // Nhà kho (đi cướp) hoặc nhà đang bị đánh sập (thắng 1 nước): quân vây quanh nhà đó.
            if let p = buildingPoint(id) {
                target = CGPoint(x: p.x, y: p.y + 10)
                radius = 90
                let frac = battle.storeHP / max(1, battle.storeMax)
                hp = frac
                showDamage(id, hp: frac)
            }
        default: break
        }
        // Thành chính sập (máu về 0): đổ bẹp, mốc đèn sao và quầng ẩn đi, chỉ làm một lần.
        if battle.castleHP <= 0, !b.castleDown {
            b.castleDown = true
            castleStars.isHidden = true
            castleGlow.isHidden = true
            castleSparks?.isHidden = true
            if let c = castle { collapse(c, remove: false) }
        }
        let speed: CGFloat = 170
        let leave = battle.kind == .raid && battle.stage == .done
        // Đoàn quân vào nước địch lần lượt: Vua đi trước, lính xuất hiện ở mép bản đồ cách nhau vài phần giây, thành hai hàng.
        if !marching, b.t0 < 0 { b.t0 = t }
        let gap = min(0.45, 6.0 / Double(max(1, b.attackers.count)))
        for (i, s) in b.attackers.enumerated() where !b.fallenA.contains(i) {
            s.isHidden = marching
            if marching { continue }
            if !leave, b.leg[i] < b.route.count {
                // Chưa tới lượt xuất phát thì còn đứng ngoài mép bản đồ.
                if t - b.t0 < 0.8 + Double(i) * gap { s.isHidden = true; continue }
                // Đi theo đường trên bản đồ tới gần thành (hai hàng dọc), rồi mới tách ra vây mục tiêu.
                let w = b.route[b.leg[i]]
                let off = CGPoint(x: i % 2 == 0 ? -18 : 18, y: 0)
                if step(s, &b.pos[i], to: CGPoint(x: w.x + off.x, y: w.y + off.y), speed * 1.45 * dt) { b.leg[i] += 1 }
                setFighting(b, s, i, false, attacker: true)
                continue
            }
            let goal: CGPoint
            if leave { goal = b.entry }
            else if let target { goal = siegeSlot(b, i, around: target, radius: radius) }
            else { goal = battleSlot(b, attacker: true, i) }
            let arrived = step(s, &b.pos[i], to: goal, speed * dt)
            setFighting(b, s, i, arrived && !leave, attacker: true)
        }
        if let k = b.king {
            k.isHidden = marching
            if !marching {
                // Vua đi đầu: luôn đứng trước đoàn quân, sát mục tiêu nhất.
                let c = target ?? CGPoint(x: home.x, y: home.y + 190)
                var goal = leave ? b.entry : CGPoint(x: c.x - b.side * (target == nil ? 60 : radius * 0.6), y: c.y + (target == nil ? 0 : 40))
                var onRoute = false
                if !leave, b.kingLeg < b.route.count {
                    goal = b.route[b.kingLeg]
                    onRoute = true
                }
                var arrived = step(k, &b.kingPos, to: goal, speed * (onRoute ? 1.7 : 1.05) * dt)
                if onRoute {
                    if arrived { b.kingLeg += 1 }
                    arrived = false
                }
                let key = arrived && !leave ? "attack" : "run"
                if b.kingAnim != key {
                    b.kingAnim = key
                    let a = Art.unit(b.attackerColor, b.kingType, key)
                    k.removeAction(forKey: "anim")
                    k.run(.repeatForever(.animate(with: a.frames, timePerFrame: 1 / a.fps)), withKey: "anim")
                }
            }
        }
        for (i, s) in b.defenders.enumerated() where !b.fallenD.contains(i) {
            s.isHidden = marching
            if marching { continue }
            let goal = battleSlot(b, attacker: false, i)
            var p = CGPoint(x: s.position.x, y: -s.position.y)
            let arrived = step(s, &p, to: goal, speed * 1.2 * dt)
            setFighting(b, s, i, arrived, attacker: false)
        }
        // Thanh máu mục tiêu (Vua, nhà chính, nhà kho).
        if let bar = b.bar {
            bar.isHidden = hp == nil || marching
            if let hp, let target {
                bar.set(hp)
                bar.position = pt(target.x - 75, target.y - (battle.stage == .castle ? 300 : 190))
                bar.fg.color = battle.stage == .king ? SKColor(rgb: 0xFFD23F) : SKColor(rgb: 0xE0463A)
            }
        }
        b.clash.isHidden = true
        guard !marching else { return }
        // Cung thủ bắn tên: vào lính thủ, hoặc vào mục tiêu đang vây.
        for (side, archers, types, team) in [(0, b.attackers, b.attackerTypes, b.attackerColor), (1, b.defenders, b.defenderTypes, color)] {
            for (i, s) in archers.enumerated() where LocalView.ranged(types[i]) && !s.isHidden && s.alpha > 0.9 {
                // Pháp sư gọi lửa, Tu sĩ hồi máu chậm hơn cung thủ bắn tên.
                let every = types[i] == "Archer" ? 1.1 : 2.4
                let tick = Int((t + Double(i) * 0.37 + Double(side) * 0.5) / every)
                let key = side * 100 + i
                if b.shots[key] == tick { continue }
                b.shots[key] = tick
                let from = CGPoint(x: s.position.x, y: -s.position.y - 30)
                var to: CGPoint?
                if side == 0, let target { to = CGPoint(x: target.x + CGFloat.random(in: -40...40), y: target.y - 60) }
                else {
                    let foes = (side == 0 ? b.defenders : b.attackers).filter { !$0.isHidden && $0.alpha > 0.9 }
                    if let tgt = foes.randomElement() { to = CGPoint(x: tgt.position.x + CGFloat.random(in: -10...10), y: -tgt.position.y - 28) }
                }
                if types[i] == "Monk" {
                    healGlow(at: CGPoint(x: s.position.x, y: -s.position.y), radius: 110, team: team)
                    continue
                }
                guard let to else { continue }
                if types[i] == "Witch" { frostFall(at: CGPoint(x: to.x, y: to.y + 28), radius: 80, delay: 0.3) }
                else if types[i] == "Mage" { fireRain(at: CGPoint(x: to.x, y: to.y + 28), radius: 80, delay: 0.3) }
                else { shootArrow(from: from, to: to, color: team, delay: 0.42) }
            }
        }
        // Tia chém ở chỗ đang giáp lá cà, hoặc trên mục tiêu đang bị vây.
        let beat = Int(t / 0.28)
        if b.lastSpark != beat {
            b.lastSpark = beat
            if let target, !leave {
                slash(at: CGPoint(x: target.x + CGFloat.random(in: -60...60), y: target.y - CGFloat.random(in: 20...90)), delay: 0, big: Bool.random())
            } else if let s = b.attackers.enumerated().filter({ !LocalView.ranged(b.attackerTypes[$0.offset]) && !b.fallenA.contains($0.offset) }).map(\.element).randomElement() {
                slash(at: CGPoint(x: s.position.x - b.side * 34, y: -s.position.y - 30), delay: 0, big: Bool.random())
            }
        }
    }

    /// Đi về `goal` với tốc độ cho trước. Trả về true khi đã tới.
    private func step(_ s: SKSpriteNode, _ p: inout CGPoint, to goal: CGPoint, _ d: CGFloat) -> Bool {
        let dx = goal.x - p.x, dy = goal.y - p.y
        let len = hypot(dx, dy)
        if len <= max(d, 2) {
            p = goal
        } else {
            p = CGPoint(x: p.x + dx / len * d, y: p.y + dy / len * d)
        }
        place(s, p.x, p.y)
        return len <= 6
    }

    /// Đổi động tác: tới chỗ thì đánh, đang đi thì chạy (chỉ đổi khi khác trước).
    private func setFighting(_ b: LocalBattle, _ s: SKSpriteNode, _ i: Int, _ on: Bool, attacker: Bool) {
        let key = (attacker ? 0 : 1000) + i
        if b.engagedSet.contains(key) == on { return }
        if on {
            b.engagedSet.insert(key)
            let types = attacker ? b.attackerTypes : b.defenderTypes
            engage(s, types[i], attacker ? b.attackerColor : color, faceRight: attacker ? b.side < 0 : b.side > 0, i)
        } else {
            b.engagedSet.remove(key)
            let types = attacker ? b.attackerTypes : b.defenderTypes
            let a = Art.unit(attacker ? b.attackerColor : color, types[i], "run")
            s.removeAction(forKey: "anim")
            s.run(.repeatForever(.animate(with: a.frames, timePerFrame: 1 / a.fps)), withKey: "anim")
        }
    }

    /// Lính chết: ngã rồi mờ dần (giữ đúng số hình theo số lính thật còn lại).
    private func fell(_ list: [SKSpriteNode], keep: Int, _ fallen: inout Set<Int>) {
        let want = max(0, list.count - max(0, keep))
        var i = list.count - 1
        while fallen.count < want && i >= 0 {
            if !fallen.contains(i) {
                fallen.insert(i)
                let s = list[i]
                s.removeAction(forKey: "anim")
                s.run(.sequence([.group([.fadeOut(withDuration: 0.9), .rotate(byAngle: -.pi / 2, duration: 0.9)]), .hide()]))
            }
            i -= 1
        }
    }

    /// Một lính vào trận: lặp động tác đánh (Kiếm sĩ xen kẽ hai đòn), quay mặt về địch.
    private func engage(_ s: SKSpriteNode, _ type: String, _ team: TeamColor, faceRight: Bool, _ i: Int) {
        let a = Art.unit(team, type, type == "Warrior" && i % 2 == 1 ? "attack2" : "attack")
        let swing = SKAction.animate(with: a.frames, timePerFrame: 1 / a.fps)
        let idle = Art.unit(team, type, "idle")
        let rest = SKAction.animate(with: Array(idle.frames.prefix(3)), timePerFrame: 0.12)
        s.removeAction(forKey: "anim")
        s.run(.sequence([.wait(forDuration: Double(i % 5) * 0.13), .repeatForever(.sequence([swing, rest]))]), withKey: "anim")
        s.xScale = abs(s.xScale) * (faceRight ? 1 : -1)
    }

    private func place(_ s: SKSpriteNode, _ x: CGFloat, _ y: CGFloat) {
        let p = pt(x, y)
        if abs(p.x - s.position.x) > 0.5 { s.xScale = abs(s.xScale) * (p.x < s.position.x ? -1 : 1) }
        s.position = p
        s.zPosition = y / 10
    }

    /// Hết trận: chiếm được thì bên thủ ngã; bị đánh lui thì bên đánh ngã; cướp xong thì bên đánh chạy về.
    func endBattle(_ result: BattleResult) {
        guard let b = fight else { return }
        fight = nil
        b.clash.removeFromParent()
        b.bar?.removeFromParent()
        let attackers = b.attackers + [b.king].compactMap { $0 }
        switch result {
        case .conquered:
            for s in b.defenders { s.run(.sequence([.group([.fadeOut(withDuration: 0.9), .rotate(byAngle: -.pi / 2, duration: 0.9)]), .removeFromParent()])) }
            for s in attackers { s.run(.sequence([.wait(forDuration: 2.5), .fadeOut(withDuration: 0.7), .removeFromParent()])) }
        case .repelled:
            for s in attackers { s.run(.sequence([.group([.fadeOut(withDuration: 0.9), .rotate(byAngle: -.pi / 2, duration: 0.9)]), .removeFromParent()])) }
            for s in b.defenders { s.run(.sequence([.wait(forDuration: 1.8), .fadeOut(withDuration: 0.7), .removeFromParent()])) }
            celebrate(at: CGPoint(x: castlePos.x, y: castlePos.y - 80), text: "Đánh lui quân địch!", big: false)
        case let .struck(kind):
            let e = b.entry
            for s in attackers {
                s.run(.sequence([.wait(forDuration: 0.8), .move(to: pt(e.x, e.y), duration: 2.4), .fadeOut(withDuration: 0.5), .removeFromParent()]))
            }
            celebrate(at: CGPoint(x: castlePos.x, y: castlePos.y - 80), text: "Mất \(kind.title)", big: false)
        case let .raided(loot):
            let e = b.entry
            for s in attackers {
                s.run(.sequence([.move(to: pt(e.x, e.y), duration: 2.2), .fadeOut(withDuration: 0.5), .removeFromParent()]))
            }
            for s in b.defenders { s.run(.sequence([.wait(forDuration: 1.8), .fadeOut(withDuration: 0.7), .removeFromParent()])) }
            celebrate(at: CGPoint(x: castlePos.x, y: castlePos.y - 80), text: "Bị cướp \(Int(loot.total)) tài nguyên", big: false)
        }
    }

    func clearBattle() {
        guard let b = fight else { return }
        fight = nil
        for s in b.attackers + b.defenders { s.removeFromParent() }
        b.king?.removeFromParent()
        b.bar?.removeFromParent()
        b.clash.removeFromParent()
    }

    /// Nước Goblin bị đánh bại: dỡ hết nhà, xây lại từ đầu (thành chính giữ chỗ cũ).
    func resetTown() {
        for r in ruins {
            r.node.removeFromParent()
            unclaim(r.col, r.row, r.w, r.h, pad: 0)
        }
        ruins = []
        ruinedIds = []
        for m in ruinMarks.values { m.removeFromParent() }
        ruinMarks = [:]
        for (id, have) in buildingNodes {
            have.node.removeFromParent()
            if let sp = spotOf.removeValue(forKey: id), let b = built.removeValue(forKey: id) {
                let fp = LocalView.footprint[LocalView.footKey(b.kind)]!
                unclaim(sp.col, sp.row, fp.0, fp.1, pad: 0)
            }
        }
        buildingNodes = [:]
        lifted = nil
        // Thành chính cũ có thể đã đổ bẹp: dựng lại hình thành của cấp 1.
        castle?.removeAllActions()
        castle?.alpha = 1
        castle?.zRotation = 0
        castle?.setScale(LocalView.castleScaleAt(1) * goblinCastleK)
        castleStars.isHidden = false
        castleGlow.isHidden = false
        castleSparks?.isHidden = false
        celebrate(at: CGPoint(x: castlePos.x, y: castlePos.y - 90), text: "Goblin xây lại từ đầu", big: true)
    }

    /// Quái Goblin kéo sang cướp phá nước này.
    func goblinRaid(_ n: Int) {
        for _ in 0..<max(0, n) { sim.addRaider() }
    }

    /// Nước bị thắng thành thuộc địa của nước thắng: đổi màu sang nước thắng, nhà cũ đổ thành phế tích,
    /// thành chính dựng lại màu mới. Nhà dân mới do dữ liệu MatchFlow (thành chính + 2 nhà dân) vẽ ở lần đồng bộ sau.
    func becomeColony(_ team: TeamColor, owner: String) {
        eliminated = false
        colonyOwner = owner
        color = team
        // Nhà đã sập giữ nguyên tại chỗ (thuộc địa mang theo, chủ mới sửa dần); chỉ làm lại thành chính.
        lifted = nil
        castle?.removeFromParent()
        castle = still(path(LocalView.buildingImage(.castle, 1, team)), castlePos.x, castlePos.y, origin: CGPoint(x: 0.5, y: 0.9),
                       scale: LocalView.castleScaleAt(1) * goblinCastleK, in: castleNode)
        if let flag = castleNode.childNode(withName: "castle-flag") as? SKSpriteNode {
            let frames = Art.flag(team)
            flag.removeAllActions()
            flag.texture = frames.first
            flag.run(.repeatForever(.animate(with: frames, timePerFrame: 0.3)))
        }
        updateLabel()
        celebrate(at: CGPoint(x: castlePos.x, y: castlePos.y - 90), text: "Thành thuộc địa mới", big: true)
    }

    func eliminate() {
        eliminated = true
        setSoldiers(Economy())
        sim.setVillagers([:])
        sim.removeKing()
        castle?.color = .gray
        castle?.colorBlendFactor = 0.7
        updateLabel()
    }
}

private final class LocalBattle {
    let attackers: [SKSpriteNode]
    let defenders: [SKSpriteNode]
    let entry: CGPoint
    let clash: SKLabelNode
    var attackerTypes: [String] = []
    var defenderTypes: [String] = []
    /// Thành chính bên bị đánh đã đổ (chỉ làm hiệu ứng đổ một lần).
    var castleDown = false
    var attackerColor = TeamColor.red
    var defenderStart: [CGPoint] = []
    /// Vị trí hiện tại (toạ độ kiểu web) của từng lính bên đánh.
    var pos: [CGPoint] = []
    /// Đường đi trên bản đồ từ mép tới trước cổng thành; chặng đang đi của từng lính và của Vua.
    var route: [CGPoint] = []
    var leg: [Int] = []
    var kingLeg = 0
    /// Giờ quân bắt đầu vào bản đồ (âm: chưa vào).
    var t0 = -1.0
    var king: SKSpriteNode?
    var kingType = "Warrior"
    var kingPos = CGPoint.zero
    var kingAnim = ""
    var bar: HPBar?
    var lastT = 0.0
    var fallenA = Set<Int>()
    var fallenD = Set<Int>()
    var engagedSet = Set<Int>()
    /// -1: bên đánh ở bên trái trận, 1: bên phải.
    var side: CGFloat = 1
    var shots: [Int: Int] = [:]
    var lastSpark = -1

    init(attackers: [SKSpriteNode], defenders: [SKSpriteNode], entry: CGPoint, clash: SKLabelNode) {
        self.attackers = attackers
        self.defenders = defenders
        self.entry = entry
        self.clash = clash
    }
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
    /// Dấu ⭐️ trên đầu Tiên Tri (hình Tu sĩ, để nhận ra).
    let prophetMark = SKLabelNode(text: "⭐️")
    /// Dấu 🌀 trên đầu lính vừa bị Tiên Tri thôi miên sang phe này.
    let charmMark = SKLabelNode(text: "🌀")
    var starCount = 0
    /// Đồ đang vác (đá, thịt).
    let load = SKSpriteNode()
    var loadKey: String?
    var animKey = ""
    /// Theo dõi đòn đánh và máu để vẽ hiệu ứng (mũi tên, tia chém, nháy đỏ khi trúng đòn).
    var lastSwing = 0.0
    var lastHp = -1.0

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
        prophetMark.fontSize = 16
        prophetMark.verticalAlignmentMode = .bottom
        prophetMark.zPosition = 50
        prophetMark.isHidden = true
        node.addChild(prophetMark)
        charmMark.fontSize = 18
        charmMark.verticalAlignmentMode = .center
        charmMark.zPosition = 51
        charmMark.isHidden = true
        charmMark.run(.repeatForever(.rotate(byAngle: -.pi * 2, duration: 1.4)))
        node.addChild(charmMark)
        load.zPosition = 48
        load.isHidden = true
        node.addChild(load)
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
