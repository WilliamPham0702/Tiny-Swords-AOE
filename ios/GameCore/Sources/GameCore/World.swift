// Bản đồ thế giới trên lưới ô (2 ô mỗi độ), dựng từ dữ liệu thật Natural Earth bằng
// scripts/build_world_grid.py. Dùng cho cấp zoom "Thế giới".

import Foundation

public enum WorldTerrain: Character, Sendable {
    case sea = ".", lake = "l", ice = "i", mountain = "m", desert = "d", tundra = "t", forest = "f", jungle = "j", steppe = "s", plain = "p"

    public var isWater: Bool { self == .sea || self == .lake }
}

public final class WorldMap {
    public let cols: Int
    public let rows: Int
    public let codes: [String]
    /// Tên tiếng Anh theo mã nước (Natural Earth).
    public let names: [String: String]
    /// Chỉ số nước trong `codes`, -1 = biển, hồ.
    public let country: [Int]
    public let terrain: [WorldTerrain]
    public let lonMin: Double
    public let latMax: Double
    public let tilesPerDeg: Double

    private struct File: Decodable {
        let lonMin: Double
        let latMax: Double
        let tilesPerDeg: Double
        let cols: Int
        let rows: Int
        let codes: [String]
        let names: [String: String]
        let country: [[Int]]
        let terrain: [String]
    }

    public static let shared: WorldMap? = {
        guard let url = Bundle.module.url(forResource: "world-grid", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? WorldMap(data: data)
    }()

    public init(data: Data) throws {
        let f = try JSONDecoder().decode(File.self, from: data)
        cols = f.cols
        rows = f.rows
        codes = f.codes
        names = f.names
        lonMin = f.lonMin
        latMax = f.latMax
        tilesPerDeg = f.tilesPerDeg
        var cs: [Int] = []
        cs.reserveCapacity(f.cols * f.rows)
        for row in f.country {
            var i = 0
            while i + 1 < row.count {
                cs += Array(repeating: row[i], count: row[i + 1])
                i += 2
            }
        }
        var ts: [WorldTerrain] = []
        ts.reserveCapacity(f.cols * f.rows)
        for row in f.terrain {
            var ch: Character = "."
            var num = ""
            func flush() {
                if let n = Int(num) { ts += Array(repeating: WorldTerrain(rawValue: ch) ?? .sea, count: n) }
                num = ""
            }
            for c in row {
                if c.isNumber {
                    num.append(c)
                } else {
                    flush()
                    ch = c
                }
            }
            flush()
        }
        guard cs.count == f.cols * f.rows, ts.count == f.cols * f.rows else {
            throw NSError(domain: "WorldMap", code: 1, userInfo: [NSLocalizedDescriptionKey: "lưới thế giới sai kích thước"])
        }
        country = cs
        terrain = ts
    }

    public func terrainAt(_ c: Int, _ r: Int) -> WorldTerrain {
        guard c >= 0, r >= 0, c < cols, r < rows else { return .sea }
        return terrain[r * cols + c]
    }

    public func countryAt(_ c: Int, _ r: Int) -> Int {
        guard c >= 0, r >= 0, c < cols, r < rows else { return -1 }
        return country[r * cols + c]
    }

    public func code(at c: Int, _ r: Int) -> String? {
        let i = countryAt(c, r)
        return i >= 0 ? codes[i] : nil
    }

    /// Ô (số thực) của một điểm kinh độ, vĩ độ.
    public func point(lon: Double, lat: Double) -> (x: Double, y: Double) {
        ((lon - lonMin) * tilesPerDeg, (latMax - lat) * tilesPerDeg)
    }

    /// Kinh độ, vĩ độ của một điểm (ô số thực).
    public func lonLat(x: Double, y: Double) -> (lon: Double, lat: Double) {
        (lonMin + x / tilesPerDeg, latMax - y / tilesPerDeg)
    }
}

extension EuropeMap {
    /// Kinh độ, vĩ độ của một điểm trên lưới châu Âu (ô số thực).
    public func lonLat(x: Double, y: Double) -> (lon: Double, lat: Double) {
        (lonMin + x / (tilesPerDeg * lonScale), latMax - y / tilesPerDeg)
    }

    /// Điểm (ô số thực) trên lưới châu Âu của một kinh độ, vĩ độ.
    public func point(lon: Double, lat: Double) -> (x: Double, y: Double) {
        ((lon - lonMin) * tilesPerDeg * lonScale, (latMax - lat) * tilesPerDeg)
    }
}
