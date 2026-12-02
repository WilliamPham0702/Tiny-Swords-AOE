// Tạo trận (port từ src/game/match.ts).

public struct MatchCountry: Sendable, Equatable, Codable {
    public let code: String
    public let color: TeamColor
    /// Tốc độ (%), chỉ số ẩn.
    public let speed: Int
    /// Nước Goblin (nước thứ 6): toàn quái, bị đánh bại thì cho nhiều tài nguyên rồi xây lại từ đầu,
    /// không tính vào thắng thua.
    public let goblin: Bool

    public init(code: String, color: TeamColor, speed: Int, goblin: Bool = false) {
        self.code = code
        self.color = color
        self.speed = speed
        self.goblin = goblin
    }
}

public struct MatchSetup: Sendable, Equatable, Codable {
    public let seed: UInt32
    public let countries: [MatchCountry]
    /// Nước của người chơi.
    public let viewer: String

    public func country(_ code: String) -> MatchCountry? { countries.first { $0.code == code } }
    /// Mã nước Goblin trong trận (nil nếu trận không có).
    public var goblin: String? { countries.first { $0.goblin }?.code }
}

/// Vị trí địa lý giữa các nước, để mỗi trận bốc các nước gần nhau.
public protocol MatchGeo {
    func adjacent(_ a: String, _ b: String) -> Bool
    func distance(_ a: String, _ b: String) -> Double
}

/// Bốc `n` nước gần nhau: bắt đầu từ một nước ngẫu nhiên, mỗi lần thêm một nước giáp biên giới với nhóm;
/// hết nước giáp thì thêm nước có thủ đô gần nhóm nhất.
public func pickNeighbors(_ pool: [String], _ n: Int, _ geo: MatchGeo, _ rand: Mulberry32) -> [String] {
    var picked = [pool[Int(rand.next() * Double(pool.count))]]
    while picked.count < n {
        let rest = pool.filter { !picked.contains($0) }
        if rest.isEmpty { break }
        let touching = rest.filter { c in picked.contains { geo.adjacent($0, c) } }
        if !touching.isEmpty {
            picked.append(touching[Int(rand.next() * Double(touching.count))])
            continue
        }
        func gap(_ c: String) -> Double { picked.map { geo.distance($0, c) }.min() ?? .infinity }
        var best = rest[0]
        for c in rest.dropFirst() where gap(c) < gap(best) { best = c }
        picked.append(best)
    }
    return picked
}

/// Tạo một trận: bốc 5 nước (gần nhau nếu có `geo`) và thêm 1 nước Goblin sát bên, gán màu, xáo các mức Tốc độ,
/// chọn nước cho người chơi (khác nước trận trước, không bao giờ là nước Goblin).
public func createMatch(seed: UInt32, playable: [String], previousViewer: String? = nil, geo: MatchGeo? = nil) -> MatchSetup {
    let rand = Mulberry32(seed: seed)
    let pool = shuffled(playable, rand)
    let n = Config.matchCountries + (pool.count > Config.matchCountries ? 1 : 0)
    let picked = geo.map { pickNeighbors(pool, n, $0, rand) } ?? Array(pool.prefix(n))
    let speeds = shuffled(Config.speedLevels, rand)
    let colors = TeamColor.allCases
    let countries = picked.enumerated().map { i, code in
        i >= Config.matchCountries
            ? MatchCountry(code: code, color: .goblin, speed: 100, goblin: true)
            : MatchCountry(code: code, color: colors[i], speed: speeds[i])
    }
    let normal = Array(picked.prefix(Config.matchCountries))
    let choices = normal.filter { $0 != previousViewer }
    let viewer = choices[Int(rand.next() * Double(choices.count))]
    return MatchSetup(seed: seed, countries: countries, viewer: viewer)
}
