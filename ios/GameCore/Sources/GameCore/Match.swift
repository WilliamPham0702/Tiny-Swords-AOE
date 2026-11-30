// Tạo trận (port từ src/game/match.ts).

public struct MatchCountry: Sendable, Equatable {
    public let code: String
    public let color: TeamColor
    /// Tốc độ (%), chỉ số ẩn.
    public let speed: Int
}

public struct MatchSetup: Sendable, Equatable {
    public let seed: UInt32
    public let countries: [MatchCountry]
    /// Nước của người chơi.
    public let viewer: String

    public func country(_ code: String) -> MatchCountry? { countries.first { $0.code == code } }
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

/// Tạo một trận: bốc 5 nước (gần nhau nếu có `geo`), gán màu, xáo các mức Tốc độ,
/// chọn nước cho người chơi (khác nước trận trước).
public func createMatch(seed: UInt32, playable: [String], previousViewer: String? = nil, geo: MatchGeo? = nil) -> MatchSetup {
    let rand = Mulberry32(seed: seed)
    let pool = shuffled(playable, rand)
    let picked = geo.map { pickNeighbors(pool, Config.matchCountries, $0, rand) } ?? Array(pool.prefix(Config.matchCountries))
    let speeds = shuffled(Config.speedLevels, rand)
    let colors = TeamColor.allCases
    let countries = picked.enumerated().map { MatchCountry(code: $1, color: colors[$0], speed: speeds[$0]) }
    let choices = picked.filter { $0 != previousViewer }
    let viewer = choices[Int(rand.next() * Double(choices.count))]
    return MatchSetup(seed: seed, countries: countries, viewer: viewer)
}
