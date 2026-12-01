import SpriteKit
import UIKit
import GameCore

/// Nạp ảnh Tiny Swords từ thư mục Assets trong app (giải nén từ Resources/*.zip lúc build) và cắt khung.
/// Mọi texture dùng lọc `.nearest` để pixel art luôn sắc cạnh trên màn hình Retina.
enum Art {
    private static var cache: [String: SKTexture] = [:]
    private static var strips: [String: [SKTexture]] = [:]

    /// `path` tính từ thư mục Assets, ví dụ "free/Terrain/Tileset/Tilemap_color1.png".
    static func texture(_ path: String) -> SKTexture {
        if let t = cache[path] { return t }
        let t = SKTexture(image: image(path))
        t.filteringMode = .nearest
        cache[path] = t
        return t
    }

    private static var images: [String: UIImage] = [:]

    static func image(_ path: String) -> UIImage {
        if let i = images[path] { return i }
        let url = Bundle.main.resourceURL!.appendingPathComponent("Assets").appendingPathComponent(path)
        let i = UIImage(contentsOfFile: url.path) ?? UIImage()
        images[path] = i
        return i
    }

    /// Chân dung lính cho nút chọn lính: khung đầu của ảnh đứng yên, cắt phần giữa.
    static func portrait(_ color: TeamColor, _ unit: String) -> UIImage {
        let key = "portrait-\(color.rawValue)-\(unit)"
        if let i = images[key] { return i }
        let size: CGFloat = unit == "Lancer" ? 320 : 192
        let full = image("free/Units/\(color.rawValue)_Units/\(unit)/\(unit)_Idle.png")
        let s = full.scale
        let box = size * (unit == "Lancer" ? 0.36 : 0.5)
        let rect = CGRect(x: (size - box) / 2 * s, y: (size - box) / 2 * s, width: box * s, height: box * s)
        let out = full.cgImage?.cropping(to: rect).map { UIImage(cgImage: $0, scale: s, orientation: .up) } ?? full
        images[key] = out
        return out
    }

    /// Khung thứ `index` trong lưới `cols` x `rows` của ảnh (đếm từ trái sang, trên xuống).
    static func frame(_ path: String, cols: Int, rows: Int, index: Int) -> SKTexture {
        let key = "\(path)#\(cols)x\(rows)#\(index)"
        if let t = cache[key] { return t }
        let base = texture(path)
        let c = index % cols, r = index / cols
        let w = 1.0 / Double(cols), h = 1.0 / Double(rows)
        // Tọa độ texture của SpriteKit tính từ góc dưới trái.
        let t = SKTexture(rect: CGRect(x: Double(c) * w, y: 1 - Double(r + 1) * h, width: w, height: h), in: base)
        t.filteringMode = .nearest
        cache[key] = t
        return t
    }

    /// Các khung của một dải ảnh hàng ngang có khung rộng `size`.
    static func strip(_ path: String, size: Int) -> [SKTexture] {
        let key = "\(path)#\(size)"
        if let s = strips[key] { return s }
        let base = texture(path)
        let n = max(1, Int(base.size().width) / size)
        let s = (0..<n).map { frame(path, cols: n, rows: 1, index: $0) }
        strips[key] = s
        return s
    }

    /// Khung `from...to` trong lưới ảnh.
    static func grid(_ path: String, cols: Int, rows: Int, _ range: ClosedRange<Int>) -> [SKTexture] {
        range.map { frame(path, cols: cols, rows: rows, index: $0) }
    }

    static func animate(_ node: SKSpriteNode, _ frames: [SKTexture], fps: Double = 8, start: Int = 0) {
        guard !frames.isEmpty else { return }
        let s = start % frames.count
        let rotated = Array(frames[s...] + frames[..<s])
        node.texture = rotated[0]
        node.removeAction(forKey: "anim")
        node.run(.repeatForever(.animate(with: rotated, timePerFrame: 1 / fps)), withKey: "anim")
    }

    // MARK: - Lính, quái, thú

    struct Anim {
        let frames: [SKTexture]
        let fps: Double
    }

    private static var anims: [String: Anim] = [:]

    /// Động tác của lính theo màu: "idle", "run", "attack". `unit`: Warrior, Archer, Lancer, Pawn.
    static func unit(_ color: TeamColor, _ unit: String, _ anim: String) -> Anim {
        let key = "\(color.rawValue)-\(unit)-\(anim)"
        if let a = anims[key] { return a }
        let size = unit == "Lancer" ? 320 : 192
        let dir = "free/Units/\(color.rawValue)_Units/\(unit)"
        let file: String
        switch (unit, anim) {
        case ("Warrior", "attack"): file = "Warrior_Attack1"
        case ("Archer", "attack"): file = "Archer_Shoot"
        case ("Lancer", "attack"): file = "Lancer_Right_Attack"
        case (_, "run"): file = "\(unit)_Run"
        default: file = "\(unit)_Idle"
        }
        let a = Anim(frames: strip("\(dir)/\(file).png", size: size), fps: anim == "run" ? 12 : anim == "attack" ? 10 : 8)
        anims[key] = a
        return a
    }

    /// Quái, cừu: "goblin-idle", "goblin-run", "goblin-attack", "sheep", "sheep-move", "sheep-graze",
    /// "hsheep-idle", "hsheep-bounce".
    static func creature(_ key: String) -> Anim {
        if let a = anims[key] { return a }
        let goblin = "update010/Factions/Goblins/Troops/Torch/Red/Torch_Red.png"
        let a: Anim
        switch key {
        case "goblin-idle": a = Anim(frames: grid(goblin, cols: 7, rows: 5, 0...6), fps: 8)
        case "goblin-run": a = Anim(frames: grid(goblin, cols: 7, rows: 5, 7...12), fps: 10)
        case "goblin-attack": a = Anim(frames: grid(goblin, cols: 7, rows: 5, 14...19), fps: 12)
        case "sheep-move": a = Anim(frames: strip("free/Terrain/Resources/Meat/Sheep/Sheep_Move.png", size: 128), fps: 8)
        case "sheep-graze": a = Anim(frames: strip("free/Terrain/Resources/Meat/Sheep/Sheep_Grass.png", size: 128), fps: 8)
        case "hsheep-idle": a = Anim(frames: strip("update010/Resources/Sheep/HappySheep_Idle.png", size: 128), fps: 8)
        case "hsheep-bounce": a = Anim(frames: strip("update010/Resources/Sheep/HappySheep_Bouncing.png", size: 128), fps: 10)
        default: a = Anim(frames: strip("free/Terrain/Resources/Meat/Sheep/Sheep_Idle.png", size: 128), fps: 8)
        }
        anims[key] = a
        return a
    }

    // MARK: - Ảnh tự vẽ (vẽ ở độ phân giải màn hình để sắc nét)

    private static func render(_ size: CGSize, scale: CGFloat = 3, _ draw: (CGContext) -> Void) -> SKTexture {
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = scale
        fmt.opaque = false
        let img = UIGraphicsImageRenderer(size: size, format: fmt).image { draw($0.cgContext) }
        return SKTexture(image: img)
    }

    /// Quầng sáng tròn (tô màu đội khi dùng).
    static let glow: SKTexture = render(CGSize(width: 256, height: 256), scale: 1) { ctx in
        let colors = [UIColor(white: 1, alpha: 0.9).cgColor, UIColor(white: 1, alpha: 0.35).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray
        let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.45, 1])!
        ctx.drawRadialGradient(g, startCenter: CGPoint(x: 128, y: 128), startRadius: 0, endCenter: CGPoint(x: 128, y: 128), endRadius: 128, options: [])
    }

    /// Hạt lấp lánh.
    static let spark: SKTexture = render(CGSize(width: 16, height: 16), scale: 2) { ctx in
        let colors = [UIColor(white: 1, alpha: 1).cgColor, UIColor(red: 1, green: 0.98, blue: 0.82, alpha: 0.8).cgColor, UIColor(red: 1, green: 0.94, blue: 0.7, alpha: 0).cgColor] as CFArray
        let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.4, 1])!
        ctx.drawRadialGradient(g, startCenter: CGPoint(x: 8, y: 8), startRadius: 0, endCenter: CGPoint(x: 8, y: 8), endRadius: 8, options: [])
    }

    /// Vương miện vàng 3 mũi có ngọc đỏ, xanh (giống bản web).
    static let crown: SKTexture = render(CGSize(width: 44, height: 34), scale: 4) { ctx in
        ctx.setLineJoin(.round)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 4, y: 30))
        path.addLine(to: CGPoint(x: 4, y: 10))
        path.addLine(to: CGPoint(x: 13, y: 18))
        path.addLine(to: CGPoint(x: 22, y: 4))
        path.addLine(to: CGPoint(x: 31, y: 18))
        path.addLine(to: CGPoint(x: 40, y: 10))
        path.addLine(to: CGPoint(x: 40, y: 30))
        path.closeSubpath()
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        let colors = [UIColor(red: 1, green: 0.95, blue: 0.63, alpha: 1).cgColor, UIColor(red: 1, green: 0.82, blue: 0.25, alpha: 1).cgColor, UIColor(red: 0.79, green: 0.54, blue: 0.07, alpha: 1).cgColor] as CFArray
        let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.5, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: 4), end: CGPoint(x: 0, y: 30), options: [])
        ctx.restoreGState()
        ctx.addPath(path)
        ctx.setLineWidth(3)
        ctx.setStrokeColor(UIColor(red: 0.29, green: 0.17, blue: 0.04, alpha: 1).cgColor)
        ctx.strokePath()
        ctx.setFillColor(UIColor(red: 0.79, green: 0.54, blue: 0.07, alpha: 1).cgColor)
        ctx.fill(CGRect(x: 5, y: 24, width: 34, height: 5))
        let gems: [(CGFloat, CGFloat, UIColor)] = [
            (4, 9, .white), (22, 4, .white), (40, 9, .white),
            (13, 25, UIColor(red: 0.89, green: 0.31, blue: 0.3, alpha: 1)),
            (22, 25, UIColor(red: 0.31, green: 0.64, blue: 1, alpha: 1)),
            (31, 25, UIColor(red: 0.89, green: 0.31, blue: 0.3, alpha: 1)),
        ]
        ctx.setLineWidth(1.5)
        for (x, y, c) in gems {
            let r = CGRect(x: x - 3, y: y - 3, width: 6, height: 6)
            ctx.setFillColor(c.cgColor)
            ctx.fillEllipse(in: r)
            ctx.strokeEllipse(in: r)
        }
    }
}
