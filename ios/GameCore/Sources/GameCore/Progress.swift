import Foundation

/// Thống kê một nước trong ván.
public struct NationStats: Codable, Sendable, Equatable {
    public var kills = 0.0
    public var losses = 0.0
    public var wood = 0.0, meat = 0.0, gold = 0.0, stone = 0.0
    public var battlesWon = 0
    public var battlesLost = 0
    public var treaties = 0
    public init() {}
    public var gathered: Double { wood + meat + gold + stone }
}

/// Nhiệm vụ của người chơi: xong là tự nhận thưởng một lần.
public struct Mission: Sendable, Equatable {
    public let id: String
    public let title: String
    public let goal: Int
    public let reward: Stock
}

extension Config {
    public static let wonderSeconds = 300.0
    public static let wonderCastle = 8
    public static let wonderCost = Cost(6000, 4500, gold: 2500, stone: 2500)
    /// Nước thắng chỉ nhận phần này tài nguyên của nước thua (phần còn lại mất trong chiến tranh) để bớt lăn cầu tuyết.
    public static let conquestLootShare = 0.6
}

extension MatchFlow {
    // MARK: Thống kê

    public func nationStats(_ code: String) -> NationStats { stats[code] ?? NationStats() }

    func recordLoss(_ code: String, _ n: Double) {
        guard n > 0 else { return }
        stats[code, default: NationStats()].losses += n
        if let b = battle {
            let killer = code == b.attacker ? b.defender : b.attacker
            stats[killer, default: NationStats()].kills += n
        }
    }

    func recordGather(_ code: String, _ g: Stock) {
        var s = stats[code] ?? NationStats()
        s.wood += g.wood; s.meat += g.meat; s.gold += g.gold; s.stone += g.stone
        stats[code] = s
    }

    func recordBattle(_ b: Battle, _ r: BattleResult) {
        switch r {
        case .repelled:
            stats[b.defender, default: NationStats()].battlesWon += 1
            stats[b.attacker, default: NationStats()].battlesLost += 1
        default:
            stats[b.attacker, default: NationStats()].battlesWon += 1
            stats[b.defender, default: NationStats()].battlesLost += 1
        }
    }

    // MARK: Nhiệm vụ

    public static let missions: [Mission] = [
        Mission(id: "army20", title: "Có 20 lính", goal: 20, reward: Stock(wood: 300, meat: 300, gold: 0, stone: 0)),
        Mission(id: "castle5", title: "Thành chính cấp 5", goal: 5, reward: Stock(wood: 0, meat: 0, gold: 500, stone: 500)),
        Mission(id: "tech3", title: "Nghiên cứu 3 cấp công nghệ", goal: 3, reward: Stock(wood: 0, meat: 0, gold: 400, stone: 200)),
        Mission(id: "scout", title: "Do thám một nước", goal: 1, reward: Stock(wood: 0, meat: 0, gold: 200, stone: 0)),
        Mission(id: "treaty", title: "Ký một hiệp ước", goal: 1, reward: Stock(wood: 400, meat: 400, gold: 0, stone: 0)),
        Mission(id: "kills100", title: "Hạ 100 lính địch", goal: 100, reward: Stock(wood: 0, meat: 0, gold: 600, stone: 300)),
        Mission(id: "colony", title: "Chiếm một thuộc địa", goal: 1, reward: Stock(wood: 1500, meat: 1500, gold: 1000, stone: 1000)),
    ]

    /// Tiến độ một nhiệm vụ của `code` (chưa giới hạn ở mục tiêu).
    public func missionProgress(_ code: String, _ m: Mission) -> Int {
        switch m.id {
        case "army20": return SoldierType.allCases.reduce(0) { $0 + (economy[code]?.count($1) ?? 0) }
        case "castle5": return towns[code]?.castleLevel ?? 1
        case "tech3": return Tech.allCases.reduce(0) { $0 + techLevel(code, $1) }
        case "scout": return scouted.isEmpty ? 0 : 1
        case "treaty": return nationStats(code).treaties
        case "kills100": return Int(nationStats(code).kills)
        case "colony": return colonies.filter { colonyOf[$0] == code }.count
        default: return 0
        }
    }

    /// Kiểm tra nhiệm vụ của người chơi, xong thì nhận thưởng và báo tin.
    func missionStep(_ events: inout [FlowEvent]) {
        let me = setup.viewer
        guard alive.contains(me) else { return }
        for m in MatchFlow.missions where !missionsDone.contains(m.id) && missionProgress(me, m) >= m.goal {
            missionsDone.insert(m.id)
            grant(me, wood: m.reward.wood, meat: m.reward.meat, gold: m.reward.gold, stone: m.reward.stone)
            events.append(.diplomacy("🎯 Xong nhiệm vụ \"\(m.title)\" · thưởng \(Int(m.reward.wood)) gỗ, \(Int(m.reward.meat)) thịt, \(Int(m.reward.gold)) vàng, \(Int(m.reward.stone)) đá"))
        }
    }

    // MARK: Kỳ quan

    /// Nước đang xây Kỳ quan (nếu có): máy ưu tiên đánh nước này.
    public var wonderBuilder: String? { wonder.keys.first { alive.contains($0) } }

    /// Bắt đầu xây Kỳ quan ở thủ đô: tốn nhiều tài nguyên, sau `wonderSeconds` giây mà thủ đô còn đứng thì thắng ván.
    @discardableResult
    public func startWonder(_ code: String) -> Bool {
        guard phase != .over, alive.contains(code), code != setup.goblin, wonder[code] == nil,
              (towns[code]?.castleLevel ?? 1) >= Config.wonderCastle,
              var e = economy[code], e.afford(Config.wonderCost) else { return false }
        e.pay(Config.wonderCost)
        economy[code] = e
        wonder[code] = 0
        pendingNotices.append("🏛️ \(code) bắt đầu xây Kỳ quan! Hoàn thành sau \(Int(Config.wonderSeconds / 60)) phút là thắng ván — hãy đánh sập thủ đô của họ")
        return true
    }

    func wonderStep(_ dt: Double, _ events: inout [FlowEvent]) {
        for n in pendingNotices { events.append(.diplomacy(n)) }
        pendingNotices.removeAll()
        for c in Array(wonder.keys) where !alive.contains(c) { wonder[c] = nil }
        guard phase == .war else { return }
        for c in Array(wonder.keys).sorted() {
            wonder[c, default: 0] += dt
            if (wonder[c] ?? 0) >= Config.wonderSeconds {
                events.append(.diplomacy("🏛️ \(c) hoàn thành Kỳ quan!"))
                finish(c, &events)
                return
            }
        }
        // Nước máy đủ điều kiện thì xây Kỳ quan.
        if botDiplomacy {
            aiWonderTimer += dt
            if aiWonderTimer >= 30 {
                aiWonderTimer = 0
                for c in rivals where c != setup.viewer && wonder[c] == nil && wonder.isEmpty { if startWonder(c) { break } }
            }
        }
    }
}
