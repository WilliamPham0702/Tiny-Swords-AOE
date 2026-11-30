import SpriteKit
import UIKit

/// Nạp ảnh Tiny Swords từ thư mục Assets trong app (giải nén từ Resources/*.zip lúc build) và cắt khung.
/// Mọi texture dùng lọc `.nearest` để pixel art luôn sắc cạnh trên màn hình Retina.
enum Art {
    private static var cache: [String: SKTexture] = [:]

    /// `path` tính từ thư mục Assets, ví dụ "free/Terrain/Tileset/Tilemap_color1.png".
    static func texture(_ path: String) -> SKTexture {
        if let t = cache[path] { return t }
        let url = Bundle.main.resourceURL!.appendingPathComponent("Assets").appendingPathComponent(path)
        let image = UIImage(contentsOfFile: url.path) ?? UIImage()
        let t = SKTexture(image: image)
        t.filteringMode = .nearest
        cache[path] = t
        return t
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

    /// Các khung của một dải ảnh hàng ngang có khung vuông cạnh `size`.
    static func strip(_ path: String, size: Int) -> [SKTexture] {
        let base = texture(path)
        let n = max(1, Int(base.size().width) / size)
        let rows = max(1, Int(base.size().height) / size)
        return (0..<n).map { frame(path, cols: n, rows: rows, index: $0) }
    }

    static func animate(_ node: SKSpriteNode, _ frames: [SKTexture], fps: Double = 8, start: Int = 0) {
        guard !frames.isEmpty else { return }
        let rotated = Array(frames[(start % frames.count)...] + frames[..<(start % frames.count)])
        node.texture = rotated[0]
        node.run(.repeatForever(.animate(with: rotated, timePerFrame: 1 / fps)))
    }
}
