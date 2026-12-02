import SpriteKit
import UIKit
import GameCore

/// Nạp ảnh Tiny Swords từ thư mục Assets trong app (giải nén từ Resources/*.zip lúc build) và cắt khung.
/// Mọi texture dùng lọc `.nearest` để pixel art luôn sắc cạnh trên màn hình Retina.
enum Art {
    private static var cache: [String: SKTexture] = [:]
    private static var strips: [String: [SKTexture]] = [:]

    /// `path` tính từ thư mục Assets, ví dụ "free/Terrain/Tileset/Tilemap_color1.png".
    /// "file.png#4#0" = khung 0 của dải ảnh 4 khung hàng ngang.
    static func texture(_ path: String) -> SKTexture {
        if let t = cache[path] { return t }
        let parts = path.split(separator: "#")
        if parts.count == 3, let cols = Int(parts[1]), let i = Int(parts[2]) {
            let t = frame(String(parts[0]), cols: cols, rows: 1, index: i)
            cache[path] = t
            return t
        }
        let t = SKTexture(image: image(path))
        t.filteringMode = .nearest
        cache[path] = t
        return t
    }

    private static var images: [String: UIImage] = [:]

    static func image(_ path: String) -> UIImage {
        if let i = images[path] { return i }
        // "...png@mage": ảnh Tu sĩ nhuộm tím sẫm thành Pháp sư (gói hình không có Pháp sư riêng).
        if path.hasSuffix("@mage") {
            let base = image(String(path.dropLast(5)))
            let out = tinted(base, UIColor(red: 0.28, green: 0.06, blue: 0.42, alpha: 0.55))
            images[path] = out
            return out
        }
        let url = Bundle.main.resourceURL!.appendingPathComponent("Assets").appendingPathComponent(path)
        let i = UIImage(contentsOfFile: url.path) ?? UIImage()
        images[path] = i
        return i
    }

    /// Phủ một lớp màu lên phần có hình (giữ nguyên chỗ trong suốt và nét pixel).
    static func tinted(_ base: UIImage, _ color: UIColor) -> UIImage {
        guard base.size.width > 0 else { return base }
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = base.scale
        fmt.opaque = false
        return UIGraphicsImageRenderer(size: base.size, format: fmt).image { ctx in
            let rect = CGRect(origin: .zero, size: base.size)
            ctx.cgContext.interpolationQuality = .none
            base.draw(in: rect)
            ctx.cgContext.setBlendMode(.sourceAtop)
            color.setFill()
            ctx.cgContext.fill(rect)
        }
    }

    /// Thư mục và tên file hình Tu sĩ / Pháp sư (Pháp sư = Tu sĩ nhuộm tím, đuôi "@mage").
    static func monkFile(_ color: TeamColor, _ unit: String, _ anim: String) -> String {
        let file = anim.hasPrefix("attack") ? "Heal" : anim == "run" ? "Run" : "Idle"
        return "free/Units/\(color.rawValue)_Units/Monk/\(file).png" + (unit == "Mage" ? "@mage" : "")
    }

    /// Chân dung lính cho nút chọn lính: khung đầu của ảnh đứng yên, cắt phần giữa.
    static func portrait(_ color: TeamColor, _ unit: String) -> UIImage {
        let key = "portrait-\(color.rawValue)-\(unit)"
        if let i = images[key] { return i }
        if color == .goblin {
            // Quái: khung đầu của tấm ảnh lưới, cắt phần giữa.
            let g = goblinSheet(unit)
            let full = image(g.path)
            let s = full.scale
            let box = CGFloat(g.cell) * (unit == "Lancer" ? 0.62 : 0.5)
            let rect = CGRect(x: (CGFloat(g.cell) - box) / 2 * s, y: (CGFloat(g.cell) - box) / 2 * s + CGFloat(g.first / g.cols * g.cell) * s,
                              width: box * s, height: box * s)
            let out = full.cgImage?.cropping(to: rect).map { UIImage(cgImage: $0, scale: s, orientation: .up) } ?? full
            images[key] = out
            return out
        }
        let size: CGFloat = unit == "Lancer" ? 320 : 192
        let isMonk = unit == "Monk" || unit == "Mage"
        let full = image(isMonk ? monkFile(color, unit, "idle") : "free/Units/\(color.rawValue)_Units/\(unit)/\(unit)_Idle.png")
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
        if color == .goblin {
            let a = goblinUnit(unit, anim)
            anims[key] = a
            return a
        }
        if unit == "Monk" || unit == "Mage" {
            let a = Anim(frames: strip(monkFile(color, unit, anim), size: 192), fps: anim == "run" ? 10 : anim.hasPrefix("attack") ? 12 : 8)
            anims[key] = a
            return a
        }
        let size = unit == "Lancer" ? 320 : 192
        let dir = "free/Units/\(color.rawValue)_Units/\(unit)"
        let file: String
        switch (unit, anim) {
        case ("Warrior", "attack"): file = "Warrior_Attack1"
        case ("Warrior", "attack2"): file = "Warrior_Attack2"
        case ("Archer", "attack"): file = "Archer_Shoot"
        case ("Lancer", "attack"): file = "Lancer_Right_Attack"
        case ("Pawn", let a) where a.hasPrefix("Pawn_"): file = a
        case (_, "run"): file = "\(unit)_Run"
        default: file = "\(unit)_Idle"
        }
        let fast = anim == "run" || anim.hasPrefix("Pawn_Run")
        let a = Anim(frames: strip("\(dir)/\(file).png", size: size), fps: fast ? 12 : anim.hasPrefix("attack") || anim.hasPrefix("Pawn_Interact") ? 10 : 8)
        anims[key] = a
        return a
    }

    /// Bộ hình quái của nước Goblin: Kiếm sĩ = quái đuốc, Cung thủ = quái ném thuốc nổ, Kỵ thương = quái thùng thuốc nổ,
    /// dân làng = quái đuốc.
    static func goblinSheet(_ unit: String) -> (path: String, cols: Int, rows: Int, cell: Int, first: Int) {
        let g = "update010/Factions/Goblins/Troops"
        switch unit {
        case "Archer", "Mage": return ("\(g)/TNT/Red/TNT_Red.png", 7, 3, 192, 0)
        case "Lancer": return ("\(g)/Barrel/Red/Barrel_Red.png", 6, 6, 128, 12)
        default: return ("\(g)/Torch/Red/Torch_Red.png", 7, 5, 192, 0)
        }
    }

    private static func goblinUnit(_ unit: String, _ anim: String) -> Anim {
        let g = goblinSheet(unit)
        let run = anim == "run" || anim.hasPrefix("Pawn_Run")
        let hit = anim.hasPrefix("attack") || anim.hasPrefix("Pawn_Interact")
        let r: ClosedRange<Int>
        switch unit {
        case "Archer", "Mage": r = run ? 7...12 : hit ? 14...20 : 0...5
        case "Lancer": r = run ? 24...26 : hit ? 30...32 : 18...23
        default: r = run ? 7...12 : hit ? 14...19 : 0...6
        }
        return Anim(frames: grid(g.path, cols: g.cols, rows: g.rows, r), fps: run ? 10 : hit ? 12 : 8)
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

    // MARK: - Ảnh pixel tự vẽ (vương miện, sao): bộ Tiny Swords không có hai hình này

    /// Vẽ ảnh pixel từ lưới chữ: mỗi ký tự một điểm ảnh, màu theo `palette` (ký tự khác = trong suốt).
    static func pixelArt(_ rows: [String], _ palette: [Character: UInt32]) -> UIImage {
        let w = rows.map(\.count).max() ?? 1, h = rows.count
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        fmt.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: fmt).image { ctx in
            for (y, row) in rows.enumerated() {
                for (x, ch) in row.enumerated() {
                    guard let rgb = palette[ch] else { continue }
                    ctx.cgContext.setFillColor(UIColor(rgb: rgb).cgColor)
                    ctx.cgContext.fill(CGRect(x: x, y: y, width: 1, height: 1))
                }
            }
        }
    }

    private static let gold: [Character: UInt32] = [
        "o": 0x3B2410, "y": 0xFFD23F, "h": 0xFFF09A, "d": 0xD6961E, "r": 0xE2504C, "b": 0x50A3FF,
        // Sao đỏ ruby cho cấp 6 đến 10.
        "Y": 0xFF5A7A, "H": 0xFFC2D0, "D": 0xB0204A,
    ]

    /// Vương miện pixel 17 x 11: ba mũi có ngọc, vành có ngọc đỏ, xanh.
    static let crownImage: UIImage = pixelArt([
        "..o.....o.....o..",
        ".oro...oyo...obo.",
        ".oyo...oyo...oyo.",
        ".oyyo.oyhyo.oyyo.",
        ".oyyyoyhyyyoyyyo.",
        ".oyhyyyhyyyyyhyo.",
        ".oyyyyyyyyyyyyyo.",
        ".odddddddddddddo.",
        ".odrddddbddddrdo.",
        ".odddddddddddddo.",
        ".ooooooooooooooo.",
    ], gold)

    static let crown: SKTexture = {
        let t = SKTexture(image: crownImage)
        t.filteringMode = .nearest
        return t
    }()

    /// Ngôi sao pixel 13 x 13 (viền nâu, sáng ở trên, sẫm ở dưới).
    static let starRows: [String] = {
        let n = 13
        var pts: [(Double, Double)] = []
        for i in 0..<10 {
            let a = -Double.pi / 2 + Double(i) * .pi / 5, rr = i % 2 == 0 ? 6.2 : 2.7
            pts.append((6.5 + rr * cos(a), 6.9 + rr * sin(a)))
        }
        func inside(_ x: Double, _ y: Double) -> Bool {
            var c = false
            var j = pts.count - 1
            for i in 0..<pts.count {
                let (xi, yi) = pts[i], (xj, yj) = pts[j]
                if (yi > y) != (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi { c.toggle() }
                j = i
            }
            return c
        }
        let fill = (0..<n).map { y in (0..<n).map { x in inside(Double(x) + 0.5, Double(y) + 0.5) } }
        func f(_ x: Int, _ y: Int) -> Bool { x >= 0 && y >= 0 && x < n && y < n && fill[y][x] }
        return (0..<n).map { y in
            String((0..<n).map { x -> Character in
                if fill[y][x] { return y < 5 ? "h" : y < 9 ? "y" : "d" }
                return f(x + 1, y) || f(x - 1, y) || f(x, y + 1) || f(x, y - 1) ? "o" : "."
            })
        }
    }()

    static let starImage: UIImage = pixelArt(starRows, gold)

    /// Cánh cửa gỗ pixel 7 x 14: ván gỗ dọc, hai đai sắt, núm đồng ở mép trong (cánh trái; cánh phải lật ngang).
    static let doorLeafRows: [String] = [
        "ooooooo",
        "owWwWwo",
        "owWwWwo",
        "oiiiiio",
        "owWwWwo",
        "owWwWwo",
        "owWwWko",
        "owWwWwo",
        "owWwWwo",
        "oiiiiio",
        "owWwWwo",
        "owWwWwo",
        "owWwWwo",
        "ooooooo",
    ]
    static let doorLeaf: SKTexture = {
        let t = SKTexture(image: pixelArt(doorLeafRows, [
            "o": 0x3B2410, "w": 0xB07434, "W": 0x8A5626, "i": 0x55565E, "k": 0xFFD23F,
        ]))
        t.filteringMode = .nearest
        return t
    }()
    static let rubyStarRows: [String] = starRows.map { String($0.map { "yhd".contains($0) ? Character($0.uppercased()) : $0 }) }
    static let rubyStarImage: UIImage = pixelArt(rubyStarRows, gold)

    /// Sao thứ `i` (từ 0) khi có `n` sao: hiện tối đa 5 sao, từ 6 sao trở lên `n - 5` sao đầu đổi màu đỏ ruby.
    static func isRuby(_ i: Int, of n: Int) -> Bool { i < n - 5 }

    private static var starRowCache: [Int: SKTexture] = [:]

    /// Hàng sao (mỗi sao 13 điểm ảnh, cách 1). Tối đa 5 sao; cấp 6 đến 10 đổi màu sao đầu. n = 0 trả về nil.
    static func stars(_ n: Int) -> SKTexture? {
        guard n > 0 else { return nil }
        if let t = starRowCache[n] { return t }
        let shown = min(n, 5)
        let rows = (0..<starRows.count).map { y in
            (0..<shown).map { i in isRuby(i, of: n) ? rubyStarRows[y] : starRows[y] }.joined(separator: ".")
        }
        let t = SKTexture(image: pixelArt(rows, gold))
        t.filteringMode = .nearest
        starRowCache[n] = t
        return t
    }
}

extension Art {
    private static var flagCache: [TeamColor: [SKTexture]] = [:]

    /// Lá cờ pixel màu đội (hai khung bay phấp phới): đánh dấu chỗ người chơi chạm để ra lệnh.
    static func flag(_ team: TeamColor) -> [SKTexture] {
        if let f = flagCache[team] { return f }
        let c = team.rgb
        func shade(_ k: Double) -> UInt32 {
            let r = Double((c >> 16) & 0xFF), g = Double((c >> 8) & 0xFF), b = Double(c & 0xFF)
            let f = { (v: Double) in UInt32(max(0, min(255, k >= 1 ? v + (255 - v) * (k - 1) : v * k))) }
            return (f(r) << 16) | (f(g) << 8) | f(b)
        }
        let pal: [Character: UInt32] = ["o": 0x2B1B10, "p": 0x9A6A35, "c": c, "h": shade(1.45), "d": shade(0.65), "y": 0xFFD23F]
        let pole = Array(repeating: "op..........", count: 7) + ["oo.........."]
        let a = ["oy..........", "opoooooooo..", "opocchccccoo", "opochhccccco",
                 "opocccccccdo", "opoccccccddo", "opooccccddo.", "op..oooooo.."] + pole
        let b = ["oy..........", "opooooooo...", "opochccccco.", "opohhccccco.", "opocccccccoo",
                 "opoccccccddo", "opocccccddo.", "opoooooooo.."] + pole
        let out = [a, b].map { rows -> SKTexture in
            let t = SKTexture(image: pixelArt(rows, pal))
            t.filteringMode = .nearest
            return t
        }
        flagCache[team] = out
        return out
    }
}
