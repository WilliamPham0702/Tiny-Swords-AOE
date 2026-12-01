import GameCore
import SpriteKit
import UIKit

/// Bản đồ thế giới chi tiết khi zoom vào (từ mức Châu lục trở xuống): vẽ bằng tile Tiny Swords như bản đồ
/// châu Âu của bản web: biển xanh có bọt sóng ven bờ, đồng cỏ, rừng dày cây, thảo nguyên, sa mạc, núi đá có vách,
/// đá, quặng vàng, mỏ vàng, cầu gỗ. Biên giới chỉ là nét mờ, nước trong trận có viền màu đội.
///
/// Vẽ theo khối 512 x 512 điểm ảnh trên luồng nền. Độ nét (điểm ảnh mỗi ô) đổi theo mức zoom nên số khối
/// trên màn hình luôn ít, chỉ giữ các khối dùng gần đây.
final class WorldDetail {
    struct Key: Hashable { let p: Int; let cx: Int; let cy: Int }

    static let size = 512
    static let maxChunks = 64
    static let water: UInt32 = 0x47ABA9

    let map: EuropeMap
    let root = SKNode()
    /// Điểm cảnh mỗi ô (bằng OverviewView.px).
    let px: CGFloat
    private let atlas = WorldAtlas()
    private var nodes: [Key: SKSpriteNode] = [:]
    private var used: [Key: Int] = [:]
    private var tick = 0
    private var teams: [Int: UInt32] = [:]
    private var generation = 0

    // Dùng chung với luồng nền (giữ khoá `lock`).
    private let lock = NSLock()
    private var todo: [Key] = []
    private var inFlight: Set<Key> = []
    private var running = false
    private var jobTeams: [Int: UInt32] = [:]
    private var jobGeneration = 0
    private let queue = DispatchQueue(label: "tinyswords.world-detail", qos: .userInitiated)
    /// Ảnh đã thu nhỏ theo cỡ vẽ (chỉ luồng nền dùng).
    private var scaled: [Int: CGImage] = [:]

    var visible: Bool { !root.isHidden }

    init(map: EuropeMap, px: CGFloat) {
        self.map = map
        self.px = px
        root.isHidden = true
    }

    /// Màu đội (0xRRGGBB) theo chỉ số nước. Đổi thì vẽ lại.
    func setTeams(_ t: [Int: UInt32]) {
        guard t != teams else { return }
        teams = t
        generation += 1
        for n in nodes.values { n.removeFromParent() }
        nodes = [:]
        used = [:]
        lock.lock()
        todo = []
        jobTeams = t
        jobGeneration = generation
        lock.unlock()
    }

    /// `rect`: vùng màn hình trong toạ độ cảnh. `d`: điểm ảnh thật của một ô trên màn hình.
    func update(view rect: CGRect, devicePxPerTile d: CGFloat) {
        guard d >= 2.5 else {
            root.isHidden = true
            return
        }
        root.isHidden = false
        tick += 1
        let p = [8, 16, 32, 64].first { CGFloat($0) >= d * 0.9 } ?? 64
        let keys = chunks(p, rect)
        let want = Set(keys)
        let missing = keys.contains { nodes[$0] == nil }
        for (k, n) in nodes {
            // Khối độ nét khác vẫn hiện tạm khi khối mới chưa vẽ xong.
            let show = want.contains(k) || (missing && k.p != p && frame(k).intersects(rect))
            n.isHidden = !show
            if show { used[k] = tick }
        }
        if missing {
            let mid = CGPoint(x: rect.midX, y: rect.midY)
            let need = keys.filter { nodes[$0] == nil }.sorted {
                hypot(frame($0).midX - mid.x, frame($0).midY - mid.y) < hypot(frame($1).midX - mid.x, frame($1).midY - mid.y)
            }
            schedule(need)
        }
        evict()
    }

    private func tilesPerChunk(_ p: Int) -> Int { WorldDetail.size / p }

    private func frame(_ k: Key) -> CGRect {
        let s = CGFloat(tilesPerChunk(k.p)) * px
        return CGRect(x: CGFloat(k.cx) * s, y: -CGFloat(k.cy + 1) * s, width: s, height: s)
    }

    private func chunks(_ p: Int, _ rect: CGRect) -> [Key] {
        let n = tilesPerChunk(p)
        let s = CGFloat(n) * px
        let maxX = (map.cols - 1) / n, maxY = (map.rows - 1) / n
        let x0 = max(0, Int(floor(rect.minX / s))), x1 = min(maxX, Int(floor(rect.maxX / s)))
        let y0 = max(0, Int(floor(-rect.maxY / s))), y1 = min(maxY, Int(floor(-rect.minY / s)))
        guard x0 <= x1, y0 <= y1 else { return [] }
        var out: [Key] = []
        for cy in y0...y1 { for cx in x0...x1 { out.append(Key(p: p, cx: cx, cy: cy)) } }
        return out
    }

    private func evict() {
        guard nodes.count > WorldDetail.maxChunks else { return }
        let old = nodes.filter { $0.value.isHidden }.keys.sorted { (used[$0] ?? 0) < (used[$1] ?? 0) }
        for k in old.prefix(nodes.count - WorldDetail.maxChunks) {
            nodes[k]?.removeFromParent()
            nodes[k] = nil
            used[k] = nil
        }
    }

    // MARK: - Luồng nền

    private func schedule(_ need: [Key]) {
        lock.lock()
        todo = need.filter { !inFlight.contains($0) }
        let start = !running && !todo.isEmpty
        if start { running = true }
        lock.unlock()
        if start { queue.async { [weak self] in self?.work() } }
    }

    private func work() {
        while true {
            lock.lock()
            guard !todo.isEmpty else {
                running = false
                lock.unlock()
                return
            }
            let k = todo.removeFirst()
            inFlight.insert(k)
            let gen = jobGeneration, t = jobTeams
            lock.unlock()
            let img = autoreleasepool { render(k, t) }
            DispatchQueue.main.async { [weak self] in self?.finish(k, img, gen) }
        }
    }

    private func finish(_ k: Key, _ img: CGImage?, _ gen: Int) {
        lock.lock()
        inFlight.remove(k)
        lock.unlock()
        guard gen == generation, nodes[k] == nil, let img else { return }
        let tex = SKTexture(cgImage: img)
        tex.filteringMode = k.p >= 64 ? .nearest : .linear
        let n = SKSpriteNode(texture: tex)
        let f = frame(k)
        n.anchorPoint = CGPoint(x: 0, y: 1)
        n.position = CGPoint(x: f.minX, y: f.maxY)
        n.size = f.size
        n.zPosition = CGFloat(log2(Double(k.p))) * 0.01
        root.addChild(n)
        nodes[k] = n
        used[k] = tick
    }

    // MARK: - Vẽ một khối

    private static func context(_ w: Int, _ h: Int) -> CGContext? {
        CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    /// Ảnh `id` thu về cỡ `w` x `h` điểm ảnh (lưu lại để vẽ lần sau nhanh).
    private func sized(_ id: Int, _ img: CGImage, _ w: Int, _ h: Int) -> CGImage? {
        guard w > 0, h > 0, w < 1000, h < 1000 else { return nil }
        let key = id * 1_000_000 + w * 1000 + h
        if let s = scaled[key] { return s }
        guard let c = WorldDetail.context(w, h) else { return nil }
        c.interpolationQuality = .high
        c.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        let s = c.makeImage()
        scaled[key] = s
        return s
    }

    /// Hash ổn định theo ô (cùng ô luôn cùng cây, đá ở mọi độ nét).
    private static func hash(_ c: Int, _ r: Int, _ k: Int) -> Double {
        var x = UInt64(bitPattern: Int64(c &* 73_856_093 ^ r &* 19_349_663 ^ k &* 83_492_791))
        x ^= x >> 33
        x &*= 0xFF51_AFD7_ED55_8CCD
        x ^= x >> 33
        x &*= 0xC4CE_B9FE_1A85_EC53
        x ^= x >> 33
        return Double(x >> 11) / Double(UInt64(1) << 53)
    }

    private func render(_ k: Key, _ teams: [Int: UInt32]) -> CGImage? {
        let S = WorldDetail.size, p = k.p, n = S / p
        let c0 = k.cx * n, r0 = k.cy * n
        let m = map, a = atlas
        guard let out = WorldDetail.context(S, S), let land = WorldDetail.context(S, S) else { return nil }
        let fp = CGFloat(p), H = CGFloat(S)
        // Toạ độ điểm ảnh tính từ góc trên trái của khối.
        func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x, y: H - y - h, width: w, height: h) }
        func tileRect(_ c: Int, _ r: Int) -> CGRect { rect(CGFloat(c - c0) * fp, CGFloat(r - r0) * fp, fp, fp) }
        // Sông vẽ thành dòng nước hẹp trên mặt đất nên ô sông tính là đất.
        func ground(_ c: Int, _ r: Int) -> Bool { let t = m.terrainAt(c, r); return !t.isWater || t == .river }
        func isT(_ t: Terrain) -> (Int, Int) -> Bool { { c, r in m.terrainAt(c, r) == t } }
        func mask(_ f: (Int, Int) -> Bool, _ c: Int, _ r: Int, elevated: Bool = false) -> Int {
            landTileIndex(n: f(c, r - 1), e: f(c + 1, r), s: f(c, r + 1), w: f(c - 1, r), elevated: elevated)
        }
        func tile(_ ctx: CGContext, _ v: WorldAtlas.Variant, _ index: Int, _ c: Int, _ r: Int) {
            let set = a.tiles[v.rawValue]
            guard index < set.count, let img = sized(v.rawValue * 100 + index, set[index], p, p) else { return }
            ctx.draw(img, in: tileRect(c, r))
        }
        /// Ảnh trang trí, chân ảnh ở (x, y) tính theo ô; `scale` theo cỡ ảnh gốc trên ô 64 px.
        func sprite(_ ctx: CGContext, _ id: Int, _ x: Double, _ y: Double, _ scale: Double) {
            let img = a.sprites[id]
            let w = Int((Double(img.width) * scale * Double(p) / 64).rounded())
            let h = Int((Double(img.height) * scale * Double(p) / 64).rounded())
            guard w >= 2, h >= 2, let s = sized(1000 + id, img, w, h) else { return }
            ctx.draw(s, in: rect(CGFloat(x - Double(c0)) * fp - CGFloat(w) / 2, CGFloat(y - Double(r0)) * fp - CGFloat(h), CGFloat(w), CGFloat(h)))
        }
        let cs = (c0 - 2)...(c0 + n + 1), rs = (r0 - 2)...(r0 + n + 2)
        out.interpolationQuality = .none
        land.interpolationQuality = .none

        // Nước và bọt sóng ven biển, hồ (sông thì không có bọt).
        out.setFillColor(UIColor(rgb: WorldDetail.water).cgColor)
        out.fill(CGRect(x: 0, y: 0, width: S, height: S))
        let open = { (c: Int, r: Int) -> Bool in let t = m.terrainAt(c, r); return t == .sea || t == .lake }
        for r in rs {
            for c in cs where ground(c, r) && (open(c + 1, r) || open(c - 1, r) || open(c, r + 1) || open(c, r - 1)) {
                let f = a.foam[Int(WorldDetail.hash(c, r, 7) * Double(a.foam.count))]
                sprite(out, f, Double(c) + 0.5, Double(r) + 2, 1)
            }
        }
        for r in rs {
            for c in cs where m.terrainAt(c, r) == .sea && WorldDetail.hash(c, r, 3) < 0.05
                && (ground(c + 1, r) || ground(c - 1, r) || ground(c, r + 1) || ground(c, r - 1)) {
                sprite(out, a.waterRocks[Int(WorldDetail.hash(c, r, 4) * Double(a.waterRocks.count))], Double(c) + 0.5, Double(r) + 0.85, 0.8)
            }
        }

        // Mặt đất: cỏ (băng ở vùng cực), rồi rừng, thảo nguyên, sa mạc, rồi núi nâng cao có vách đá.
        let tr = (c0 - 1)...(c0 + n), rr = (r0 - 1)...(r0 + n)
        for r in rr {
            for c in tr where ground(c, r) {
                tile(land, m.terrainAt(c, r) == .ice ? .ice : .grass, mask(ground, c, r), c, r)
            }
        }
        let forest = isT(.forest), steppe = isT(.steppe), dry = isT(.dry), mountain = isT(.mountain)
        for r in rr {
            for c in tr {
                switch m.terrainAt(c, r) {
                case .forest: tile(land, .forest, mask(forest, c, r), c, r)
                case .steppe: tile(land, .steppe, mask(steppe, c, r), c, r)
                case .dry: tile(land, .dry, mask(dry, c, r), c, r)
                default: break
                }
            }
        }
        for r in (r0 - 2)...(r0 + n) {
            for c in tr where mountain(c, r) && !mountain(c, r + 1) {
                tile(land, .mountain, cliffTileIndex(e: mountain(c + 1, r), w: mountain(c - 1, r)), c, r + 1)
            }
        }
        for r in rr { for c in tr where mountain(c, r) { tile(land, .mountain, mask(mountain, c, r, elevated: true), c, r) } }

        // Sông: dòng nước nối tâm các ô sông với nhau và với biển, hồ (bờ sẫm, lòng sông xanh).
        let wet = { (c: Int, r: Int) -> Bool in let t = m.terrainAt(c, r); return t == .river || t == .sea || t == .lake }
        land.setLineCap(.round)
        land.setLineJoin(.round)
        for (color, width) in [(UIColor(rgb: 0x2E7F86), 0.5), (UIColor(rgb: WorldDetail.water), 0.34)] {
            land.setStrokeColor(color.cgColor)
            land.setLineWidth(max(1, fp * CGFloat(width)))
            for r in rr {
                for c in tr where m.terrainAt(c, r) == .river {
                    let a0 = tileRect(c, r)
                    let from = CGPoint(x: a0.midX, y: a0.midY)
                    var linked = false
                    for (dc, dr) in [(1, 0), (0, 1), (-1, 0), (0, -1)] where wet(c + dc, r + dr) {
                        let b = tileRect(c + dc, r + dr)
                        land.move(to: from)
                        land.addLine(to: CGPoint(x: b.midX, y: b.midY))
                        linked = true
                    }
                    if !linked {
                        land.move(to: from)
                        land.addLine(to: from)
                    }
                    land.strokePath()
                }
            }
        }

        // Nước trong trận: phủ nhẹ màu đội.
        land.setBlendMode(.sourceAtop)
        for r in rr {
            for c in tr where ground(c, r) {
                guard let rgb = teams[m.countryAt(c, r)] else { continue }
                land.setFillColor(UIColor(rgb: rgb, alpha: 0.2).cgColor)
                land.fill(tileRect(c, r))
            }
        }
        land.setBlendMode(.normal)

        // Biên giới: nét mờ mảnh giữa các nước, viền màu đội quanh nước trong trận.
        land.setLineCap(.square)
        for r in rr {
            for c in tr where ground(c, r) {
                let me = m.countryAt(c, r)
                guard me >= 0 else { continue }
                for (dc, dr) in [(1, 0), (0, 1)] {
                    let o = m.countryAt(c + dc, r + dr)
                    guard o >= 0, o != me, ground(c + dc, r + dr) else { continue }
                    let team = teams[me] ?? teams[o]
                    let t = tileRect(c, r)
                    if let team {
                        land.setStrokeColor(UIColor(rgb: team, alpha: 0.95).cgColor)
                        land.setLineWidth(max(1.5, fp / 8))
                    } else {
                        land.setStrokeColor(UIColor(white: 0.12, alpha: 0.3).cgColor)
                        land.setLineWidth(max(1, fp / 20))
                    }
                    if dc == 1 {
                        land.move(to: CGPoint(x: t.maxX, y: t.minY))
                        land.addLine(to: CGPoint(x: t.maxX, y: t.maxY))
                    } else {
                        land.move(to: CGPoint(x: t.minX, y: t.minY))
                        land.addLine(to: CGPoint(x: t.maxX, y: t.minY))
                    }
                    land.strokePath()
                }
            }
        }
        if let l = land.makeImage() { out.draw(l, in: CGRect(x: 0, y: 0, width: S, height: S)) }

        // Cầu gỗ qua sông, eo biển.
        for r in rr {
            for c in tr where m.bridges.contains(r * m.cols + c) && c >= 0 && c < m.cols {
                let h = ground(c - 1, r) && ground(c + 1, r)
                if let img = sized(900 + (h ? 0 : 1), a.sprites[h ? a.bridgeH : a.bridgeV], p, p) { out.draw(img, in: tileRect(c, r)) }
            }
        }

        // Cây, bụi, đá, quặng và mỏ vàng (vẽ từ trên xuống để cây dưới che cây trên).
        out.interpolationQuality = .none
        for r in rs {
            for c in cs {
                let t = m.terrainAt(c, r)
                let h = WorldDetail.hash(c, r, 1)
                let jx = { (k: Int) in (WorldDetail.hash(c, r, k) - 0.5) * 0.6 }
                let tree = { (x: Double, y: Double, s: Double, k: Int) in
                    // Chỉ cây xanh (Tree1, Tree2) để không lẫn với quặng vàng.
                    let kind = a.trees[Int(WorldDetail.hash(c, r, k) * Double(min(2, a.trees.count)))]
                    sprite(out, kind[Int(WorldDetail.hash(c, r, k + 1) * Double(kind.count))], x, y, s)
                }
                let x = Double(c) + 0.5, y = Double(r) + 0.8
                switch t {
                case .forest:
                    let a1 = (x + jx(10), y - 0.25 + jx(11) * 0.5), a2 = (x + jx(12), y + 0.15 + jx(13) * 0.5)
                    tree(a1.0, a1.1, 0.34 + 0.06 * h, 20)
                    tree(a2.0, a2.1, 0.36 + 0.06 * h, 22)
                case .plain:
                    if h < 0.05 { tree(x + jx(10), y, 0.32, 20) } else if h < 0.07 { sprite(out, a.bushes[Int(WorldDetail.hash(c, r, 5) * Double(a.bushes.count))], x + jx(10), y, 0.4) }
                case .steppe:
                    if h < 0.08 { sprite(out, a.bushes[Int(WorldDetail.hash(c, r, 5) * Double(a.bushes.count))], x + jx(10), y, 0.4) }
                case .mountain:
                    if h < 0.025 {
                        sprite(out, a.goldMine, x, y + 0.1, 0.5)
                    } else if h < 0.1 {
                        sprite(out, a.goldStones[Int(WorldDetail.hash(c, r, 6) * Double(a.goldStones.count))], x + jx(10), y, 0.42)
                    } else if h < 0.45 {
                        sprite(out, a.rocks[Int(WorldDetail.hash(c, r, 6) * Double(a.rocks.count))], x + jx(10), y, 0.75)
                    } else if h < 0.55 {
                        tree(x + jx(10), y, 0.28, 20)
                    }
                case .dry:
                    if h < 0.035 {
                        sprite(out, a.rocks[Int(WorldDetail.hash(c, r, 6) * Double(a.rocks.count))], x + jx(10), y, 0.6)
                    } else if h < 0.045 {
                        sprite(out, a.goldStones[Int(WorldDetail.hash(c, r, 6) * Double(a.goldStones.count))], x + jx(10), y, 0.38)
                    }
                default: break
                }
            }
        }
        return out.makeImage()
    }
}

/// Ảnh Tiny Swords cho bản đồ thế giới chi tiết: ô mặt đất (đã nhuộm theo loại địa hình) và ảnh trang trí.
/// Nạp một lần trên luồng chính, sau đó chỉ đọc.
final class WorldAtlas {
    enum Variant: Int, CaseIterable { case grass = 0, forest, steppe, dry, mountain, ice }

    /// `tiles[variant][index]`: 54 ô 64 px của tileset (9 cột x 6 hàng).
    private(set) var tiles: [[CGImage]] = []
    private(set) var sprites: [CGImage] = []
    private(set) var trees: [[Int]] = []
    private(set) var rocks: [Int] = []
    private(set) var goldStones: [Int] = []
    private(set) var bushes: [Int] = []
    private(set) var waterRocks: [Int] = []
    private(set) var foam: [Int] = []
    private(set) var goldMine = 0
    private(set) var bridgeH = 0
    private(set) var bridgeV = 0

    init() {
        func sheet(_ i: Int) -> [CGImage] {
            guard let cg = Art.image("free/Terrain/Tileset/Tilemap_color\(i).png").cgImage else { return [] }
            return (0..<(tilesetCols * 6)).compactMap { idx in
                cg.cropping(to: CGRect(x: (idx % tilesetCols) * 64, y: (idx / tilesetCols) * 64, width: 64, height: 64))
            }
        }
        let grass = sheet(1), stone = sheet(2), forest = sheet(3), sand = sheet(4)
        tiles = [
            grass,
            forest,
            sand,
            sand.map { WorldAtlas.tint(WorldAtlas.tint($0, 0xE6C48A, 1, .color), 0xF2DDB0, 0.35, .normal) },
            stone.map { WorldAtlas.tint($0, 0x9A8C7E, 0.7, .color) },
            grass.map { WorldAtlas.tint($0, 0xF1F6F8, 0.85, .normal) },
        ]
        func add(_ img: CGImage?) -> Int? {
            guard let img else { return nil }
            sprites.append(img)
            return sprites.count - 1
        }
        /// Khung `i` của dải ảnh ngang có khung rộng `w`.
        func frame(_ path: String, _ w: Int, _ i: Int) -> CGImage? {
            guard let cg = Art.image(path).cgImage, cg.width >= (i + 1) * w else { return nil }
            return cg.cropping(to: CGRect(x: i * w, y: 0, width: w, height: cg.height))
        }
        trees = (1...4).map { t in (0..<3).compactMap { add(frame("free/Terrain/Resources/Wood/Trees/Tree\(t).png", 192, $0)) } }.filter { !$0.isEmpty }
        rocks = (1...4).compactMap { add(Art.image("free/Terrain/Decorations/Rocks/Rock\($0).png").cgImage) }
        goldStones = (1...6).compactMap { add(Art.image("free/Terrain/Resources/Gold/Gold_Stones/Gold_Stone_\($0).png").cgImage) }
        bushes = (1...4).compactMap { add(frame("free/Terrain/Decorations/Bushes/Bushe\($0).png", 128, 0)) }
        waterRocks = (1...4).compactMap { add(frame(String(format: "free/Terrain/Decorations/Rocks_in_the_Water/Water_Rocks_%02d.png", $0), 64, 0)) }
        foam = [0, 4, 8, 12].compactMap { add(frame("free/Terrain/Tileset/Water_Foam.png", 192, $0)) }
        let empty = WorldAtlas.blank()
        goldMine = add(Art.image("update010/Resources/Gold_Mine/GoldMine_Active.png").cgImage) ?? add(empty)!
        let bridge = Art.image("update010/Terrain/Bridge/Bridge_All.png").cgImage
        bridgeH = add(bridge?.cropping(to: CGRect(x: 64, y: 0, width: 64, height: 64))) ?? add(empty)!
        bridgeV = add(bridge?.cropping(to: CGRect(x: 0, y: 128, width: 64, height: 64))) ?? add(empty)!
        // Thiếu ảnh thì dùng ảnh trống để không bao giờ chia cho 0 khi chọn ngẫu nhiên.
        let none = add(empty)!
        if trees.isEmpty { trees = [[none]] }
        if rocks.isEmpty { rocks = [none] }
        if goldStones.isEmpty { goldStones = [none] }
        if bushes.isEmpty { bushes = [none] }
        if waterRocks.isEmpty { waterRocks = [none] }
        if foam.isEmpty { foam = [none] }
    }

    private static func blank() -> CGImage {
        WorldDetail.contextForAtlas(1, 1)!.makeImage()!
    }

    /// Nhuộm ảnh: phủ màu với `mode`, giữ nguyên độ trong suốt của ảnh gốc.
    static func tint(_ img: CGImage, _ rgb: UInt32, _ alpha: CGFloat, _ mode: CGBlendMode) -> CGImage {
        guard let c = WorldDetail.contextForAtlas(img.width, img.height) else { return img }
        let r = CGRect(x: 0, y: 0, width: img.width, height: img.height)
        c.draw(img, in: r)
        c.setBlendMode(mode)
        c.setFillColor(UIColor(rgb: rgb, alpha: alpha).cgColor)
        c.fill(r)
        c.setBlendMode(.destinationIn)
        c.draw(img, in: r)
        return c.makeImage() ?? img
    }
}

extension WorldDetail {
    static func contextForAtlas(_ w: Int, _ h: Int) -> CGContext? { context(w, h) }
}
