// Bản đồ châu Âu trên lưới ô, dựng từ dữ liệu thật Natural Earth (port từ src/map/europe.ts).
// Dùng cho bản đồ nhỏ, toàn cảnh, đường hành quân giữa các nước và chọn các nước gần nhau.

import Foundation

public struct CountryInfo: Sendable {
    public let code: String
    public let name: String
    /// Chỉ số trong `EuropeMap.codes`.
    public let index: Int
    /// Ô thủ đô (đất đi được, gần thủ đô thật nhất).
    public let capital: (col: Int, row: Int)
    /// Khung bao các ô đất của nước.
    public let bounds: (col0: Int, row0: Int, col1: Int, row1: Int)
    public let tiles: Int
}

/// Tọa độ thủ đô thật (kinh độ, vĩ độ) của 15 nước chơi được.
public let playableCapitals: [String: (lon: Double, lat: Double)] = [
    "FRA": (2.35, 48.86), "ESP": (-3.7, 40.42), "GBR": (-0.13, 51.5), "DEU": (13.4, 52.52), "ITA": (12.5, 41.9),
    "POL": (21.01, 52.23), "SWE": (18.07, 59.33), "UKR": (30.52, 50.45), "ROU": (26.1, 44.43), "GRC": (23.73, 37.98),
    "NOR": (10.75, 59.91), "FIN": (24.94, 60.17), "BLR": (27.56, 53.9), "BGR": (23.32, 42.7), "HUN": (19.04, 47.5),
]

public final class EuropeMap {
    public let cols: Int
    public let rows: Int
    public let codes: [String]
    /// Chỉ số nước trong `codes`, -1 = không thuộc nước châu Âu nào.
    public let country: [Int]
    public let terrain: [Terrain]
    /// Ô có cầu (chỉ số r * cols + c).
    public let bridges: Set<Int>
    public private(set) var playable: [CountryInfo] = []
    /// Cả thế giới: 15 nước có dữ liệu thật + các nước dựng từ bản đồ thế giới (chỉ có ở bản đồ thế giới).
    public private(set) var pool: [CountryInfo] = []
    public let lonMin: Double
    public let latMax: Double
    public let tilesPerDeg: Double
    public let lonScale: Double
    /// Tên tiếng Anh theo mã nước (chỉ có ở bản đồ thế giới).
    public let names: [String: String]
    /// Ô (0, 0) của bản đồ châu Âu nằm ở ô này trên bản đồ thế giới.
    public let europeOffset: (col: Int, row: Int)

    private struct File: Decodable {
        let lonMin: Double
        let latMax: Double
        let tilesPerDeg: Double
        let lonScale: Double
        let cols: Int
        let rows: Int
        let alphabet: String
        let codes: [String]
        let country: [String]
        let terrain: [String]
        let bridges: [BridgeRow]
        let names: [String: String]?
        let europeOffset: [Int]?
    }

    private struct BridgeRow: Decodable {
        let col: Int
        let row: Int
        init(from decoder: Decoder) throws {
            var c = try decoder.unkeyedContainer()
            col = try c.decode(Int.self)
            row = try c.decode(Int.self)
        }
    }

    /// Bản đồ đọc từ tài nguyên của gói (một lần).
    public static let shared: EuropeMap? = load("europe-grid")

    /// Bản đồ thế giới: cùng cách dựng, cùng phép chiếu, cùng cỡ ô với bản đồ châu Âu
    /// (scripts/build-world-grid.mjs). Châu Âu trên đó trùng khít từng ô, lệch `europeOffset`.
    public static let world: EuropeMap? = load("world-grid")

    private static func load(_ name: String) -> EuropeMap? {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? EuropeMap(data: data)
    }

    public init(data: Data) throws {
        let f = try JSONDecoder().decode(File.self, from: data)
        cols = f.cols
        rows = f.rows
        codes = f.codes
        lonMin = f.lonMin
        latMax = f.latMax
        tilesPerDeg = f.tilesPerDeg
        lonScale = f.lonScale
        names = f.names ?? [:]
        europeOffset = f.europeOffset.map { ($0[0], $0[1]) } ?? (0, 0)
        var alphabet: [Character: Int] = [:]
        for (k, ch) in f.alphabet.enumerated() { alphabet[ch] = k }
        var country = [Int](repeating: -1, count: f.cols * f.rows)
        var terrain = [Terrain](repeating: .sea, count: f.cols * f.rows)
        for r in 0..<f.rows {
            let cl = Array(f.country[r]), tl = Array(f.terrain[r])
            for c in 0..<f.cols {
                let i = r * f.cols + c
                if c < cl.count, cl[c] != ".", let k = alphabet[cl[c]] { country[i] = k }
                if c < tl.count { terrain[i] = Terrain(char: tl[c]) }
            }
        }
        self.country = country
        self.terrain = terrain
        bridges = Set(f.bridges.map { $0.row * f.cols + $0.col })
        var buckets = [[Int]](repeating: [], count: f.codes.count)
        for (i, k) in country.enumerated() where k >= 0 { buckets[k].append(i) }
        byCountry = buckets
        playable = playableCountries.compactMap { describe(code: $0.code, name: $0.name) }
        pool = playable
        if !names.isEmpty {
            let have = Set(playable.map(\.code))
            for (code, name) in worldCountries where !have.contains(code) {
                if let info = describe(code: code, name: name) { pool.append(info) }
            }
        }
    }

    private var byCountry: [[Int]] = []

    func inside(_ c: Int, _ r: Int) -> Bool { c >= 0 && r >= 0 && c < cols && r < rows }

    public func terrainAt(_ c: Int, _ r: Int) -> Terrain { inside(c, r) ? terrain[r * cols + c] : .sea }
    public func countryAt(_ c: Int, _ r: Int) -> Int { inside(c, r) ? country[r * cols + c] : -1 }

    public func info(_ code: String) -> CountryInfo? { pool.first { $0.code == code } }

    /// Đất châu Âu không phải núi, sông, hồ.
    public func isBuildable(_ c: Int, _ r: Int) -> Bool {
        let t = terrainAt(c, r)
        return countryAt(c, r) >= 0 && t != .mountain && !t.isWater && t != .foreign
    }

    /// Lính đi bộ qua được: đất châu Âu không phải nước, hoặc cầu.
    public func isWalkable(_ c: Int, _ r: Int) -> Bool {
        guard inside(c, r) else { return false }
        let i = r * cols + c
        if bridges.contains(i) { return true }
        let t = terrain[i]
        return country[i] >= 0 && !t.isWater && t != .foreign
    }

    public func lonLatToTile(_ lon: Double, _ lat: Double) -> (col: Int, row: Int) {
        (Int(floor((lon - lonMin) * tilesPerDeg * lonScale)), Int(floor((latMax - lat) * tilesPerDeg)))
    }

    private func describe(code: String, name: String) -> CountryInfo? {
        guard let index = codes.firstIndex(of: code), !byCountry[index].isEmpty else { return nil }
        let own = byCountry[index]
        let curated = playableCapitals[code]
        let target: (col: Int, row: Int)
        if let cap = curated {
            target = lonLatToTile(cap.lon, cap.lat)
        } else {
            // Nước không có thủ đô nhập tay: lấy ô trung vị làm điểm ngắm.
            let cs = own.map { $0 % cols }.sorted(), rs = own.map { $0 / cols }.sorted()
            target = (cs[cs.count / 2], rs[rs.count / 2])
        }
        let radius = curated == nil ? 70 : 45
        var col0 = Int.max, row0 = Int.max, col1 = Int.min, row1 = Int.min
        var best = (col: -1, row: -1)
        var bestScore = Int.max
        for i in own {
            let c = i % cols, r = i / cols
            // Khung chỉ tính phần đất quanh thủ đô (bỏ lãnh thổ hải ngoại ở xa).
            let dc = c - target.col, dr = r - target.row
            if dc * dc + dr * dr <= radius * radius {
                col0 = min(col0, c); row0 = min(row0, r); col1 = max(col1, c); row1 = max(row1, r)
            }
            guard isBuildable(c, r) else { continue }
            var open = 0
            for dr in -2...2 { for dc in -2...2 where isBuildable(c + dc, r + dr) && countryAt(c + dc, r + dr) == index { open += 1 } }
            let score = (c - target.col) * (c - target.col) + (r - target.row) * (r - target.row) + (25 - open) * 4
            if score < bestScore {
                bestScore = score
                best = (c, r)
            }
        }
        guard best.col >= 0, col0 <= col1 else { return nil }
        return CountryInfo(code: code, name: name, index: index, capital: best, bounds: (col0, row0, col1, row1), tiles: own.count)
    }

    /// Đường đi ngắn nhất (BFS 4 hướng) qua các ô đi được, gồm cả hai đầu; nil nếu không tới được.
    public func findPath(from: (col: Int, row: Int), to: (col: Int, row: Int), within: ((Int, Int) -> Bool)? = nil) -> [(col: Int, row: Int)]? {
        let start = from.row * cols + from.col
        let goal = to.row * cols + to.col
        guard inside(from.col, from.row), inside(to.col, to.row) else { return nil }
        var prev = [Int](repeating: -2, count: cols * rows)
        prev[start] = -1
        var queue = [start]
        var head = 0
        while head < queue.count {
            let i = queue[head]
            head += 1
            if i == goal { break }
            let c = i % cols, r = i / cols
            for (dc, dr) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                let nc = c + dc, nr = r + dr
                guard isWalkable(nc, nr), within?(nc, nr) ?? true else { continue }
                let n = nr * cols + nc
                if prev[n] != -2 { continue }
                prev[n] = i
                queue.append(n)
            }
        }
        if prev[goal] == -2 { return nil }
        var path: [(col: Int, row: Int)] = []
        var i = goal
        while i != -1 {
            path.append((i % cols, i / cols))
            i = prev[i]
        }
        return path.reversed()
    }

    /// Láng giềng giữa các nước chơi được: chung biên giới, hoặc cách nhau một eo biển hẹp.
    public func playableNeighbors(gap: Int = 3) -> [String: Set<String>] {
        var out: [String: Set<String>] = [:]
        var codeOf: [Int: String] = [:]
        for p in pool {
            out[p.code] = []
            codeOf[p.index] = p.code
        }
        for r in 0..<rows {
            for c in 0..<cols {
                guard let a = codeOf[country[r * cols + c]] else { continue }
                for (dc, dr) in [(1, 0), (0, 1)] {
                    for k in 1...(gap + 1) {
                        let cc = c + dc * k, rr = r + dr * k
                        if cc >= cols || rr >= rows { break }
                        let idx = country[rr * cols + cc]
                        if idx < 0 {
                            if terrain[rr * cols + cc].isWater { continue }
                            break
                        }
                        if let b = codeOf[idx], b != a {
                            out[a, default: []].insert(b)
                            out[b, default: []].insert(a)
                        }
                        break
                    }
                }
            }
        }
        return out
    }
}

/// Vị trí địa lý thật để mỗi trận bốc các nước gần nhau.
public struct EuropeGeo: MatchGeo {
    let neighbors: [String: Set<String>]
    let capitals: [String: (col: Int, row: Int)]

    public init(_ map: EuropeMap) {
        neighbors = map.playableNeighbors()
        var caps: [String: (col: Int, row: Int)] = [:]
        for p in map.pool { caps[p.code] = p.capital }
        capitals = caps
    }

    public func adjacent(_ a: String, _ b: String) -> Bool { neighbors[a]?.contains(b) ?? false }

    public func distance(_ a: String, _ b: String) -> Double {
        guard let p = capitals[a], let q = capitals[b] else { return .infinity }
        return hypot(Double(p.col - q.col), Double(p.row - q.row))
    }
}

extension EuropeMap {
    /// Kinh độ, vĩ độ của một điểm trên lưới (ô số thực).
    public func lonLat(x: Double, y: Double) -> (lon: Double, lat: Double) {
        (lonMin + x / (tilesPerDeg * lonScale), latMax - y / tilesPerDeg)
    }

    /// Điểm (ô số thực) trên lưới của một kinh độ, vĩ độ.
    public func point(lon: Double, lat: Double) -> (x: Double, y: Double) {
        ((lon - lonMin) * tilesPerDeg * lonScale, (latMax - lat) * tilesPerDeg)
    }

    /// Mã nước tại ô.
    public func code(at c: Int, _ r: Int) -> String? {
        let i = countryAt(c, r)
        return i >= 0 ? codes[i] : nil
    }
}
