// Bản đồ riêng của từng nước (24x32 ô quanh thủ đô thật), đọc từ local-maps.json
// do scripts/build_local_maps.py tạo (port từ src/map/local.ts).

import Foundation

public enum Owner: UInt8, Sendable { case none = 0, own, neighbor, outside }

/// Tầng 2,5D: đất thấp, cao nguyên, vách đá (ô dưới mép nam cao nguyên), bậc thang.
public enum Height: UInt8, Sendable { case low = 0, high, cliff, stairs }

public struct Bridge: Sendable, Equatable {
    public let col: Int
    public let row: Int
    public let vertical: Bool
}

public struct LocalMap: Sendable {
    public let code: String
    public let cols: Int
    public let rows: Int
    public let capital: (col: Int, row: Int)
    public let owner: [Owner]
    public let terrain: [Terrain]
    /// Mật độ cây thật 0-9.
    public let trees: [UInt8]
    public let height: [Height]
    public let bridges: [Bridge]

    func inside(_ c: Int, _ r: Int) -> Bool { c >= 0 && r >= 0 && c < cols && r < rows }

    public func terrainAt(_ c: Int, _ r: Int) -> Terrain { inside(c, r) ? terrain[r * cols + c] : .sea }
    public func ownerAt(_ c: Int, _ r: Int) -> Owner { inside(c, r) ? owner[r * cols + c] : .none }
    public func heightAt(_ c: Int, _ r: Int) -> Height { inside(c, r) ? height[r * cols + c] : .low }
    public func treesAt(_ c: Int, _ r: Int) -> Int { inside(c, r) ? Int(trees[r * cols + c]) : 0 }
    public func isGround(_ c: Int, _ r: Int) -> Bool { !terrainAt(c, r).isWater }
    public func bridgeAt(_ c: Int, _ r: Int) -> Bridge? { bridges.first { $0.col == c && $0.row == r } }

    /// Đất nước mình, không phải núi, nước, vách đá, bậc thang: đặt công trình được.
    public func buildable(_ c: Int, _ r: Int) -> Bool {
        let t = terrainAt(c, r)
        guard ownerAt(c, r) == .own, !t.isWater, t != .mountain else { return false }
        let h = heightAt(c, r)
        return h != .cliff && h != .stairs
    }

    /// Lính đi bộ được: đất (kể cả núi) của nước mình hoặc nước láng giềng, hoặc cầu.
    public func walkable(_ c: Int, _ r: Int) -> Bool {
        guard inside(c, r) else { return false }
        if bridgeAt(c, r) != nil { return true }
        if heightAt(c, r) == .cliff { return false }
        let t = terrainAt(c, r), o = ownerAt(c, r)
        return (o == .own || o == .neighbor) && !t.isWater && t != .foreign
    }

    /// Tầng để so khi đi: cao nguyên là 1, còn lại (kể cả bậc thang) là 0.
    public func level(_ c: Int, _ r: Int) -> Int { heightAt(c, r) == .high ? 1 : 0 }

    /// Đi được từ ô (c, r) sang ô kề (c2, r2): cùng tầng, hoặc leo bậc thang lên ô cao nguyên ngay phía trên.
    public func step(_ c: Int, _ r: Int, _ c2: Int, _ r2: Int) -> Bool {
        guard walkable(c, r), walkable(c2, r2) else { return false }
        if level(c, r) == level(c2, r2) { return true }
        if c != c2 { return false }
        let below = max(r, r2), above = min(r, r2)
        return heightAt(c, below) == .stairs && heightAt(c, above) == .high
    }
}

/// Kho bản đồ 15 nước.
public enum LocalMaps {
    private struct File: Decodable {
        let maps: [String: Entry]
    }

    private struct Entry: Decodable {
        let code: String
        let cols: Int
        let rows: Int
        let capital: [Int]
        let owner: [String]
        let terrain: [String]
        let trees: [String]
        let height: [String]
        let bridges: [BridgeRow]
    }

    /// Cầu lưu dạng [cột, hàng, "h"|"v"].
    private struct BridgeRow: Decodable {
        let bridge: Bridge
        init(from decoder: Decoder) throws {
            var c = try decoder.unkeyedContainer()
            let col = try c.decode(Int.self)
            let row = try c.decode(Int.self)
            let dir = try c.decode(String.self)
            bridge = Bridge(col: col, row: row, vertical: dir == "v")
        }
    }

    /// Tất cả bản đồ, đọc một lần từ tài nguyên của gói.
    public static let all: [String: LocalMap] = {
        guard let url = Bundle.module.url(forResource: "local-maps", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [:] }
        return (try? load(data)) ?? [:]
    }()

    public static func load(_ data: Data) throws -> [String: LocalMap] {
        let file = try JSONDecoder().decode(File.self, from: data)
        var out: [String: LocalMap] = [:]
        for (code, e) in file.maps {
            var owner: [Owner] = []
            var terrain: [Terrain] = []
            var trees: [UInt8] = []
            var height: [Height] = []
            owner.reserveCapacity(e.cols * e.rows)
            for r in 0..<e.rows {
                let o = Array(e.owner[r]), t = Array(e.terrain[r]), tr = Array(e.trees[r]), h = Array(e.height[r])
                for c in 0..<e.cols {
                    owner.append(["o": .own, "n": .neighbor, "x": .outside][o[c]] ?? Owner.none)
                    terrain.append(Terrain(char: t[c]))
                    trees.append(UInt8(String(tr[c])) ?? 0)
                    height.append(["1": .high, "c": .cliff, "s": .stairs][h[c]] ?? .low)
                }
            }
            out[code] = LocalMap(
                code: e.code, cols: e.cols, rows: e.rows,
                capital: (e.capital[0], e.capital[1]),
                owner: owner, terrain: terrain, trees: trees, height: height,
                bridges: e.bridges.map(\.bridge))
        }
        return out
    }
}

/// 15 nước chơi được (mã, tên tiếng Việt), cùng thứ tự với bản Live.
public let playableCountries: [(code: String, name: String)] = [
    ("FRA", "Pháp"), ("ESP", "Tây Ban Nha"), ("GBR", "Anh"), ("DEU", "Đức"), ("ITA", "Ý"),
    ("POL", "Ba Lan"), ("SWE", "Thụy Điển"), ("UKR", "Ukraina"), ("ROU", "Romania"), ("GRC", "Hy Lạp"),
    ("NOR", "Na Uy"), ("FIN", "Phần Lan"), ("BLR", "Belarus"), ("BGR", "Bulgaria"), ("HUN", "Hungary"),
]
