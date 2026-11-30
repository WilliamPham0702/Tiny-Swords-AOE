// Diễn biến một trận (port từ src/game/flow.ts).
//
// 1. Chuẩn bị (5 phút): 5 nước tự gom tài nguyên, xây dựng; sức mạnh tăng theo Tốc độ.
// 2. Chiến tranh: mỗi lượt bốc ngẫu nhiên 1 nước còn sống đánh 1 nước còn sống khác; bên thua bị loại.
// 3. Hết trận khi chỉ còn 1 nước. Nước người chơi bị loại thì tua nhanh x20 để kết thúc sớm.
// 4. Hết 10 phút mà còn nhiều nước: tua nhanh x20, đánh tiếp tới khi còn 1 nước.

public enum Phase: Sendable { case prep, war, over }

/// Tài nguyên và dân số của một nước (hiện trên HUD khi xem nước đó).
public struct Economy: Sendable, Equatable {
    public var wood = 0.0
    public var meat = 0.0
    public var gold = 0.0
    public var workers = Config.startWorkers
    public var houses = 1
    public var soldiers = Config.startSoldiers

    public init() {}
}

public struct Battle: Sendable, Equatable {
    public let attacker: String
    public let defender: String
    /// Số ô quân phải đi.
    public let tiles: Int
    public let marchSeconds: Double
    public let fightSeconds: Double
    /// Giây game đã trôi qua kể từ lúc xuất quân.
    public var elapsed: Double
}

public enum SpeedupReason: Sendable { case viewerLost, overtime }

public enum FlowEvent: Sendable {
    case war
    case battle(Battle)
    case battleEnd(Battle, winner: String, loser: String)
    case speedup(Double, SpeedupReason)
    case over(winner: String, viewerWon: Bool)
}

public final class MatchFlow {
    public let setup: MatchSetup
    public private(set) var phase: Phase = .prep
    /// Giây game đã trôi qua.
    public private(set) var time = 0.0
    /// Hệ số tốc độ game (1, hoặc 20 khi người chơi đã thua / hết giờ).
    public private(set) var timeScale = 1.0
    public private(set) var alive: [String]
    public private(set) var strength: [String: Double] = [:]
    public private(set) var economy: [String: Economy] = [:]
    public private(set) var battle: Battle?
    public private(set) var winner: String?
    public private(set) var eliminated: [String] = []
    private var gap = 0.0
    private var speeds: [String: Double] = [:]
    private let travelTiles: (String, String) -> Int
    private let rand: Mulberry32

    public init(setup: MatchSetup, travelTiles: @escaping (String, String) -> Int, rand: Mulberry32) {
        self.setup = setup
        self.travelTiles = travelTiles
        self.rand = rand
        alive = setup.countries.map(\.code)
        for c in setup.countries {
            strength[c.code] = Config.baseStrength
            speeds[c.code] = Double(c.speed)
            economy[c.code] = Economy()
        }
    }

    public var remaining: Double { max(0, Config.matchSeconds - time) }
    public var prepRemaining: Double { max(0, Config.prepSeconds - time) }
    public var viewerAlive: Bool { alive.contains(setup.viewer) }

    /// Chạy tiếp `realSeconds` giây thật (nhân với timeScale).
    @discardableResult
    public func advance(_ realSeconds: Double) -> [FlowEvent] {
        var events: [FlowEvent] = []
        var left = realSeconds * timeScale
        // Chia nhỏ bước để lúc tua nhanh vẫn không bỏ sót mốc.
        while left > 0 && phase != .over {
            let dt = min(left, 0.25)
            left -= dt
            step(dt, &events)
        }
        return events
    }

    private func step(_ dt: Double, _ events: inout [FlowEvent]) {
        time += dt
        for code in alive {
            let k = (speeds[code] ?? 100) / 100
            strength[code, default: Config.baseStrength] += Config.strengthPerSec * k * dt
            var e = economy[code] ?? Economy()
            let w = Double(e.workers)
            e.wood += w * Config.yieldWood * k * dt
            e.meat += w * Config.yieldMeat * k * dt
            e.gold += w * Config.yieldGold * k * dt
            e.workers = min(Config.maxWorkers, Config.startWorkers + Int((time * k / Config.workerEvery).rounded(.down)))
            e.houses = 1 + Int((e.wood / Config.woodPerHouse).rounded(.down))
            let extra = Int((((strength[code] ?? 0) - Config.baseStrength) / Config.strengthPerSoldier).rounded(.down))
            e.soldiers = min(Config.maxSoldiers, Config.startSoldiers + extra)
            economy[code] = e
        }

        if phase == .prep {
            if time >= Config.prepSeconds {
                phase = .war
                gap = Config.battleGap
                events.append(.war)
            }
            return
        }

        if time >= Config.matchSeconds && timeScale == 1 {
            timeScale = Config.loseSpeedup
            events.append(.speedup(Config.loseSpeedup, .overtime))
        }

        if var b = battle {
            b.elapsed += dt
            battle = b
            if b.elapsed >= b.marchSeconds + b.fightSeconds { resolveBattle(&events) }
            return
        }

        gap -= dt
        if gap <= 0 { startBattle(&events) }
    }

    private func pick(_ list: [String]) -> String { list[Int(rand.next() * Double(list.count))] }

    private func startBattle(_ events: inout [FlowEvent]) {
        let attacker = pick(alive)
        let defender = pick(alive.filter { $0 != attacker })
        let tiles = travelTiles(attacker, defender)
        let march = Double(tiles) / (Config.marchTilesPerSec * ((speeds[attacker] ?? 100) / 100))
        let b = Battle(attacker: attacker, defender: defender, tiles: tiles, marchSeconds: march, fightSeconds: Config.fightSeconds, elapsed: 0)
        battle = b
        events.append(.battle(b))
    }

    private func resolveBattle(_ events: inout [FlowEvent]) {
        guard let b = battle else { return }
        battle = nil
        let sa = strength[b.attacker] ?? 0
        let sd = strength[b.defender] ?? 0
        let attackerWins = rand.next() < sa / max(0.0001, sa + sd)
        let winner = attackerWins ? b.attacker : b.defender
        let loser = attackerWins ? b.defender : b.attacker
        strength[winner] = max(Config.baseStrength * 0.5, (strength[winner] ?? 0) - (strength[loser] ?? 0) * Config.battleAttrition)
        alive.removeAll { $0 == loser }
        economy[loser]?.soldiers = 0
        eliminated.append(loser)
        gap = Config.battleGap
        events.append(.battleEnd(b, winner: winner, loser: loser))

        if alive.count == 1 {
            finish(alive[0], &events)
            return
        }
        if loser == setup.viewer && timeScale == 1 {
            timeScale = Config.loseSpeedup
            events.append(.speedup(Config.loseSpeedup, .viewerLost))
        }
    }

    private func finish(_ winner: String, _ events: inout [FlowEvent]) {
        phase = .over
        self.winner = winner
        battle = nil
        events.append(.over(winner: winner, viewerWon: winner == setup.viewer))
    }
}
