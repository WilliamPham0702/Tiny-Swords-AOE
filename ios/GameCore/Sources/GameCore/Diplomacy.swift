import Foundation

/// Loại hiệp ước giữa hai nước: hòa hoãn (có hạn) hoặc liên minh (đến khi hủy).
public enum TreatyKind: String, Codable, Sendable { case truce, alliance }

public struct Treaty: Codable, Sendable, Equatable {
    public var kind: TreatyKind
    /// Giây game hết hạn (liên minh: không hết).
    public var until: Double
}

/// Triều cống: nước `payer` nộp tài nguyên cho nước `receiver` đến hết `until`.
public struct Tribute: Codable, Sendable, Equatable {
    public var payer: String
    public var receiver: String
    public var until: Double
    public var accumulator: Double = 0
}

/// Tình báo về một nước, lấy được khi do thám.
public struct Intel: Codable, Sendable, Equatable {
    public var time: Double
    public var army: [SoldierType: Int]
    public var houses: Int
    public var ruined: Int
    public var kingStars: Int
    public var castleLevel: Int
    public var wood: Int, meat: Int, gold: Int, stone: Int
    public var colonies: Int
    public var total: Int { army.values.reduce(0, +) }
}

public enum ProposalResult: Equatable, Sendable {
    case accepted
    case refused(String)
}

extension Config {
    public static let truceSeconds = 300.0
    public static let tributeSeconds = 300.0
    public static let scoutGold = 100.0
}

extension MatchFlow {
    /// Bộ số ngẫu nhiên riêng của ngoại giao (không làm lệch dãy số ngẫu nhiên của trận).
    func dipRoll() -> Double {
        dipSeed = dipSeed &* 1664525 &+ 1013904223
        return Double(dipSeed >> 8) / Double(1 << 24)
    }

    static func pairKey(_ a: String, _ b: String) -> String { a < b ? "\(a)|\(b)" : "\(b)|\(a)" }

    /// Hiệp ước đang có giữa hai nước (chưa hết hạn).
    public func treaty(_ a: String, _ b: String) -> Treaty? {
        guard let t = treaties[MatchFlow.pairKey(a, b)] else { return nil }
        if t.kind == .truce && t.until <= time { return nil }
        return t
    }

    /// Hai nước không đánh nhau (hòa hoãn hoặc liên minh).
    public func isFriendly(_ a: String, _ b: String) -> Bool { treaty(a, b) != nil }

    /// Các nước đang liên minh với `code` (còn sống).
    public func allies(of code: String) -> [String] {
        alive.filter { $0 != code && treaty(code, $0)?.kind == .alliance }
    }

    /// Hủy hiệp ước (bên hủy bị mất lòng tin: lần sau không đề nghị lại được trong 60 giây).
    @discardableResult
    public func breakTreaty(_ a: String, _ b: String) -> Bool {
        guard treaties.removeValue(forKey: MatchFlow.pairKey(a, b)) != nil else { return false }
        cooldown[MatchFlow.pairKey(a, b)] = time + 60
        return true
    }

    /// Một nước đề nghị hòa hoãn / liên minh. Nước máy chấp nhận nếu không quá yếu so với bên đề nghị.
    @discardableResult
    public func propose(from: String, to: String, kind: TreatyKind) -> ProposalResult {
        guard from != to, alive.contains(from), alive.contains(to) else { return .refused("Nước này không còn trong ván") }
        if to == setup.goblin || from == setup.goblin { return .refused("Goblin không ký hiệp ước") }
        if let b = battle, (b.attacker == from && b.defender == to) || (b.attacker == to && b.defender == from) {
            return .refused("Đang có trận giữa hai nước")
        }
        if treaty(from, to)?.kind == .alliance { return .refused("Đã là đồng minh") }
        if kind == .truce, treaty(from, to) != nil { return .refused("Đang hòa hoãn") }
        if (cooldown[MatchFlow.pairKey(from, to)] ?? 0) > time { return .refused("Vừa hủy hiệp ước, chưa tin nhau") }
        let mine = strength[from] ?? 0, theirs = strength[to] ?? 0
        switch kind {
        case .truce:
            // Nước mạnh hơn nhiều thì không cần hòa.
            guard theirs <= mine * 1.3 else { return .refused("\(to) mạnh hơn nhiều, không muốn hòa") }
            treaties[MatchFlow.pairKey(from, to)] = Treaty(kind: .truce, until: time + Config.truceSeconds)
            stats[from, default: NationStats()].treaties += 1
        case .alliance:
            guard treaty(from, to)?.kind == .truce || theirs <= mine * 1.0 else { return .refused("\(to) chưa tin bạn: hãy hòa hoãn trước") }
            treaties[MatchFlow.pairKey(from, to)] = Treaty(kind: .alliance, until: 1e12)
            stats[from, default: NationStats()].treaties += 1
        }
        return .accepted
    }

    /// Đòi triều cống: nước yếu hơn rõ rệt chịu nộp một phần gỗ và thịt trong 5 phút để khỏi bị đánh.
    @discardableResult
    public func demandTribute(from: String, to: String) -> ProposalResult {
        guard from != to, alive.contains(from), alive.contains(to) else { return .refused("Nước này không còn trong ván") }
        if to == setup.goblin || from == setup.goblin { return .refused("Goblin không nộp cống") }
        if tributes.contains(where: { $0.payer == to && $0.until > time }) { return .refused("Đã đang nộp cống") }
        guard (strength[to] ?? 0) < (strength[from] ?? 0) * 0.7 else { return .refused("\(to) không yếu đến mức phải nộp cống") }
        tributes.append(Tribute(payer: to, receiver: from, until: time + Config.tributeSeconds))
        // Nộp cống thì được yên: hòa hoãn trong thời gian đó.
        treaties[MatchFlow.pairKey(from, to)] = Treaty(kind: .truce, until: time + Config.tributeSeconds)
        return .accepted
    }

    /// Do thám nước `target`: tốn vàng, trả về tình báo (và ghi lại để xem lại).
    @discardableResult
    public func scout(by: String, target: String) -> Intel? {
        guard by != target, alive.contains(target) || colonyOf[target] != nil, var e = economy[by], e.gold >= Config.scoutGold else { return nil }
        e.gold -= Config.scoutGold
        economy[by] = e
        let src = economy[target] ?? Economy()
        let t = towns[target] ?? Town()
        var army: [SoldierType: Int] = [:]
        for ty in SoldierType.allCases { army[ty] = src.count(ty) }
        let intel = Intel(time: time, army: army, houses: t.buildings.filter { $0.kind != .castle && !$0.ruined }.count,
                          ruined: t.ruinedCount, kingStars: t.kingStars, castleLevel: t.castleLevel,
                          wood: Int(src.wood), meat: Int(src.meat), gold: Int(src.gold), stone: Int(src.stone),
                          colonies: colonies.filter { colonyOf[$0] == target }.count)
        scouted[target] = intel
        return intel
    }

    /// Mỗi bước game: hết hạn hiệp ước, nộp cống, máy tự ký hòa hoãn với nhau.
    func diplomacyStep(_ dt: Double, _ events: inout [FlowEvent]) {
        for (k, t) in treaties where t.kind == .truce && t.until <= time {
            treaties[k] = nil
            events.append(.diplomacy("🕊️ Hòa hoãn \(k.replacingOccurrences(of: "|", with: " – ")) đã hết hạn"))
        }
        for i in tributes.indices where tributes[i].until > time {
            tributes[i].accumulator += dt
            guard tributes[i].accumulator >= 10 else { continue }
            tributes[i].accumulator -= 10
            let p = tributes[i].payer, r = tributes[i].receiver
            guard var pe = economy[p], economy[r] != nil else { continue }
            let w = min(pe.wood * 0.05, 400), m = min(pe.meat * 0.05, 400)
            pe.wood -= w; pe.meat -= m
            economy[p] = pe
            grant(r, wood: w, meat: m)
        }
        tributes.removeAll { $0.until <= time }
        // Chỉ còn hai nước thường thì liên minh tự tan để ván còn kết thúc được.
        if rivals.count <= 2 { for (k, t) in treaties where t.kind == .alliance { treaties[k] = nil } }
        // Nước máy tự ký hòa hoãn với nhau (nước yếu đề nghị nước mạnh).
        diplomacyTimer += dt
        if botDiplomacy && diplomacyTimer >= 90 {
            diplomacyTimer = 0
            let bots = rivals.filter { $0 != setup.viewer && $0 != setup.goblin }
            if bots.count >= 2 {
                let a = bots[Int(dipRoll() * Double(bots.count)) % bots.count]
                let others = bots.filter { $0 != a && treaty(a, $0) == nil }
                if !others.isEmpty {
                    let b = others[Int(dipRoll() * Double(others.count)) % others.count]
                    let (weak, strong) = (strength[a] ?? 0) <= (strength[b] ?? 0) ? (a, b) : (b, a)
                    if propose(from: weak, to: strong, kind: .truce) == .accepted {
                        events.append(.diplomacy("🕊️ \(weak) và \(strong) ký hòa hoãn"))
                    }
                }
            }
        }
    }
}

extension MatchFlow {
    /// Chỉ dùng trong test: tính lại sức mạnh sau khi sửa số lính.
    public func updateStrengthForTests(_ code: String) { refreshStrength(code) }
}
