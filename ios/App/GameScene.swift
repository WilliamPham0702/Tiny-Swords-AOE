import GameCore
import SpriteKit

/// Cảnh bản đồ riêng một nước, vẽ bằng ô Tiny Swords theo dữ liệu thật (port phần vẽ của src/scenes/terrain.ts
/// và LocalView.ts). Toạ độ cảnh = điểm ảnh gốc của tranh (ô 64), trục y hướng lên nên hàng r ở y = -r*64.
final class GameScene: SKScene {
    /// Số điểm ảnh màn hình thật cho mỗi điểm ảnh của tranh. Số nguyên để pixel art không méo, không nhòe.
    static let pixelScale: CGFloat = 2

    private(set) var code: String
    private let world = SKNode()
    private let cam = SKCameraNode()
    private var map: LocalMap?
    private var lastTouch: CGPoint?

    init(code: String) {
        self.code = code
        super.init(size: CGSize(width: 390, height: 844))
        scaleMode = .resizeFill
        backgroundColor = SKColor(red: 0.28, green: 0.67, blue: 0.66, alpha: 1)
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        addChild(world)
        addChild(cam)
        camera = cam
        load(code: code)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func didMove(to view: SKView) {
        view.ignoresSiblingOrder = true
        fitCamera()
    }

    override func didChangeSize(_ oldSize: CGSize) { fitCamera() }

    func load(code: String) {
        self.code = code
        world.removeAllChildren()
        guard let m = LocalMaps.all[code] else { return }
        map = m
        drawTerrain(m)
        drawNature(m)
        drawTown(m)
        let cap = center(m.capital.col, m.capital.row)
        cam.position = CGPoint(x: cap.x, y: cap.y - 64)
        fitCamera()
    }

    // MARK: - Camera

    /// 1 điểm ảnh tranh = pixelScale điểm ảnh màn hình (ví dụ iPhone @3x: camera scale 1.5).
    private func fitCamera() {
        let screen = view?.contentScaleFactor ?? UIScreen.main.scale
        cam.setScale(screen / GameScene.pixelScale)
        clampCamera()
    }

    private func clampCamera() {
        guard let m = map else { return }
        let w = size.width * cam.xScale / 2, h = size.height * cam.yScale / 2
        let maxX = CGFloat(m.cols * tileSize), minY = -CGFloat(m.rows * tileSize)
        var p = cam.position
        p.x = maxX > 2 * w ? min(max(p.x, w), maxX - w) : maxX / 2
        p.y = -minY > 2 * h ? min(max(p.y, minY + h), -h) : minY / 2
        // Làm tròn theo điểm ảnh màn hình để hình không rung khi kéo.
        let step = cam.xScale / (view?.contentScaleFactor ?? UIScreen.main.scale)
        cam.position = CGPoint(x: (p.x / step).rounded() * step, y: (p.y / step).rounded() * step)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        lastTouch = touches.first?.location(in: view)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first, let last = lastTouch else { return }
        let p = t.location(in: view)
        cam.position.x -= (p.x - last.x) * cam.xScale
        cam.position.y += (p.y - last.y) * cam.yScale
        lastTouch = p
        clampCamera()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { lastTouch = nil }

    // MARK: - Mặt đất

    private func center(_ c: Int, _ r: Int) -> CGPoint {
        CGPoint(x: CGFloat(c * tileSize + tileSize / 2), y: -CGFloat(r * tileSize + tileSize / 2))
    }

    private func tile(_ sheet: String, _ index: Int, _ c: Int, _ r: Int, z: CGFloat) -> SKSpriteNode {
        let path = "free/Terrain/Tileset/\(sheet).png"
        let n = SKSpriteNode(texture: Art.frame(path, cols: tilesetCols, rows: 6, index: index))
        n.size = CGSize(width: tileSize, height: tileSize)
        n.position = center(c, r)
        n.zPosition = z
        world.addChild(n)
        return n
    }

    private func drawTerrain(_ m: LocalMap) {
        func mask(_ f: (Int, Int) -> Bool, _ c: Int, _ r: Int, elevated: Bool = false) -> Int {
            landTileIndex(n: f(c, r - 1), e: f(c + 1, r), s: f(c, r + 1), w: f(c - 1, r), elevated: elevated)
        }
        let ground = { (c: Int, r: Int) in m.isGround(c, r) }
        let high = { (c: Int, r: Int) in m.heightAt(c, r) == .high }
        let mountain = { (c: Int, r: Int) in m.terrainAt(c, r) == .mountain }
        let dry = { (c: Int, r: Int) in m.terrainAt(c, r) == .dry }
        let lowTint = SKColor(red: 0.87, green: 0.90, blue: 0.84, alpha: 1)

        for r in 0..<m.rows {
            for c in 0..<m.cols where ground(c, r) {
                let t = m.terrainAt(c, r)
                let g = tile(t == .foreign ? "Tilemap_color5" : "Tilemap_color1", mask(ground, c, r), c, r, z: -100)
                if t == .foreign { g.alpha = 0.6 }
                if !high(c, r) { g.color = lowTint; g.colorBlendFactor = 1 }
                if t == .dry && !high(c, r) {
                    let d = tile("Tilemap_color4", mask(dry, c, r), c, r, z: -99)
                    d.color = SKColor(red: 0.96, green: 0.86, blue: 0.68, alpha: 1)
                    d.colorBlendFactor = 0.5
                }
                if t == .mountain {
                    tile("Tilemap_color2", mask(mountain, c, r, elevated: true), c, r, z: -96)
                    if !mountain(c, r + 1), r + 1 < m.rows {
                        tile("Tilemap_color2", cliffTileIndex(e: mountain(c + 1, r), w: mountain(c - 1, r)), c, r + 1, z: -97)
                    }
                }
                if high(c, r) {
                    tile("Tilemap_color1", mask(high, c, r, elevated: true), c, r, z: -98)
                    if r + 1 < m.rows, !high(c, r + 1) {
                        if m.heightAt(c, r + 1) == .stairs {
                            let s = SKSpriteNode(texture: Art.frame("update010/Terrain/Ground/Tilemap_Elevation.png", cols: 4, rows: 8, index: 31))
                            s.position = center(c, r + 1)
                            s.zPosition = -97.5
                            world.addChild(s)
                        } else {
                            tile("Tilemap_color1", cliffTileIndex(e: high(c + 1, r), w: high(c - 1, r)), c, r + 1, z: -97.5)
                        }
                    }
                }
                // Đất nước láng giềng phủ tối.
                if m.ownerAt(c, r) != .own {
                    let shade = SKSpriteNode(color: SKColor(red: 0.09, green: 0.13, blue: 0.17, alpha: 1), size: CGSize(width: tileSize, height: tileSize))
                    shade.alpha = 0.45
                    shade.position = center(c, r)
                    shade.zPosition = -90
                    world.addChild(shade)
                }
            }
        }
        // Cầu gỗ.
        for b in m.bridges {
            let n = SKSpriteNode(texture: Art.frame("update010/Terrain/Bridge/Bridge_All.png", cols: 3, rows: 4, index: b.vertical ? 6 : 1))
            n.position = center(b.col, b.row)
            n.zPosition = -95
            world.addChild(n)
        }
    }

    // MARK: - Cây, cừu

    /// Đặt vật thể đứng: zPosition theo chân (y càng thấp càng gần, vẽ sau).
    @discardableResult
    private func prop(_ tex: SKTexture, at p: CGPoint, anchorY: CGFloat = 0.1, scale: CGFloat = 1) -> SKSpriteNode {
        let n = SKSpriteNode(texture: tex)
        n.anchorPoint = CGPoint(x: 0.5, y: anchorY)
        n.position = p
        n.setScale(scale)
        n.zPosition = -p.y / 10
        world.addChild(n)
        return n
    }

    private func drawNature(_ m: LocalMap) {
        var rng = SplitMix(seed: m.code.unicodeScalars.reduce(UInt64(7)) { $0 &* 31 &+ UInt64($1.value) })
        for r in 0..<m.rows {
            for c in 0..<m.cols where m.terrainAt(c, r) == .forest && m.heightAt(c, r) != .cliff {
                let count = 1 + m.treesAt(c, r) / 3
                for _ in 0..<count {
                    let i = 1 + rng.int(4)
                    let path = "free/Terrain/Resources/Wood/Trees/Tree\(i).png"
                    let frames = Art.strip(path, size: 192)
                    let p = center(c, r)
                    let n = prop(frames[0], at: CGPoint(x: p.x + rng.jitter(22), y: p.y - 20 + rng.jitter(22)), scale: 0.5)
                    Art.animate(n, frames, fps: 7, start: rng.int(frames.count))
                }
            }
        }
    }

    // MARK: - Thành, nhà, Vua, lính

    private func drawTown(_ m: LocalMap) {
        let cap = center(m.capital.col, m.capital.row)
        let foot = CGPoint(x: cap.x, y: cap.y - 32)
        prop(Art.texture("free/Buildings/Blue_Buildings/Castle.png"), at: foot, anchorY: 0.1, scale: 0.5)

        // Nhà dân hai bên thành, chỉ đặt trên ô xây được.
        let spots = [(-3, -2), (3, -2), (-3, 3), (3, 3), (0, 5), (-5, 1), (5, 1)]
        for (k, (dc, dr)) in spots.enumerated() {
            let c = m.capital.col + dc, r = m.capital.row + dr
            guard m.buildable(c, r) else { continue }
            let p = center(c, r)
            prop(Art.texture("free/Buildings/Blue_Buildings/House\(k % 3 + 1).png"), at: CGPoint(x: p.x, y: p.y - 30), anchorY: 0.1, scale: 0.53)
        }

        // Hai đuốc lửa sát hai bên cổng.
        let fire = Art.strip("update010/Effects/Fire/Fire.png", size: 128)
        for side in [-1.0, 1.0] {
            let f = prop(fire[0], at: CGPoint(x: foot.x + side * 21, y: foot.y + 14), anchorY: 0.1, scale: 0.2)
            f.zPosition += 1
            Art.animate(f, fire, fps: 10, start: side < 0 ? 0 : 3)
        }

        // Vua (to gấp đôi lính thường) đứng trước cổng, vương miện xoay.
        let warrior = Art.strip("free/Units/Blue_Units/Warrior/Warrior_Idle.png", size: 192)
        let king = prop(warrior[0], at: CGPoint(x: foot.x, y: foot.y - 120), anchorY: 0.25, scale: 1.8)
        Art.animate(king, warrior)
        // Vương miện vàng (biểu tượng crown.fill của hệ thống, vẽ sắc nét theo màn hình).
        let crownImage = UIImage(systemName: "crown.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 40, weight: .bold))?
            .withTintColor(UIColor(red: 1, green: 0.82, blue: 0.25, alpha: 1), renderingMode: .alwaysOriginal) ?? UIImage()
        let crown = SKSpriteNode(texture: SKTexture(image: crownImage))
        crown.size = CGSize(width: 22, height: 18)
        crown.position = CGPoint(x: 0, y: 98)
        crown.zPosition = 1
        crown.setScale(1 / 1.8)
        king.addChild(crown)
        crown.run(.repeatForever(.sequence([.scaleX(to: -1 / 1.8, duration: 0.6), .scaleX(to: 1 / 1.8, duration: 0.6)])))

        // Lính gác quanh sân trước cổng.
        let types = [("Warrior", "Warrior_Idle", 192, 0.9), ("Archer", "Archer_Idle", 192, 0.9), ("Lancer", "Lancer_Idle", 320, 0.55)]
        for i in 0..<6 {
            let (dir, file, size, scale) = types[i % 3]
            let frames = Art.strip("free/Units/Blue_Units/\(dir)/\(file).png", size: size)
            let a = Double(i) / 6 * .pi * 2
            let p = CGPoint(x: foot.x + CGFloat(cos(a)) * 170, y: foot.y - 140 + CGFloat(sin(a)) * 70)
            let n = prop(frames[0], at: p, anchorY: size == 320 ? 0.3 : 0.25, scale: scale)
            n.xScale *= i % 2 == 0 ? 1 : -1
            Art.animate(n, frames, start: i)
        }

        // Cừu trên đồng cỏ gần thành.
        let sheep = Art.strip("free/Terrain/Resources/Meat/Sheep/Sheep_Idle.png", size: 128)
        for i in 0..<4 {
            let c = m.capital.col + [-4, -3, 4, 5][i], r = m.capital.row + [7, 8, 7, 8][i]
            guard m.buildable(c, r) else { continue }
            let n = prop(sheep[0], at: center(c, r), anchorY: 0.3, scale: 0.6)
            Art.animate(n, sheep, start: i * 2)
        }
    }
}

/// Bộ sinh số ngẫu nhiên có hạt giống (cùng nước thì cùng cách bày).
struct SplitMix {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func int(_ n: Int) -> Int { Int(next() % UInt64(max(1, n))) }
    mutating func jitter(_ r: Double) -> CGFloat { CGFloat(Double(next() % 10_000) / 10_000 * 2 - 1) * r }
}
