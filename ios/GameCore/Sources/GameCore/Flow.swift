// Diễn biến một trận (port từ src/game/flow.ts).
//
// 1. Chuẩn bị (10 phút): 5 nước tự gom tài nguyên, xây dựng; sức mạnh tăng theo Tốc độ.
// 2. Chiến tranh: mỗi lượt bốc ngẫu nhiên 1 nước còn sống đánh 1 nước còn sống khác; bên thua bị loại.
// 3. Hết trận khi chỉ còn 1 nước. Nước người chơi bị loại thì tua nhanh x20 để kết thúc sớm.
// 4. Hết 30 phút mà còn nhiều nước: tua nhanh x20, đánh tiếp tới khi còn 1 nước.

public enum Phase: Sendable { case prep, war, over }

/// Tài nguyên và dân số của một nước (hiện trên HUD khi xem nước đó).
public struct Economy: Sendable, Equatable {
    /// Vốn đầu ván đủ xây ngay một doanh trại.
    public var wood = Config.startWood
    public var meat = Config.startMeat
    public var gold = 0.0
    public var stone = 0.0
    /// Người chơi chia việc cho dân (nil = tự chia). Dân dư ra ngoài kế hoạch được tự chia.
    public var jobPlan: [Job: Int]?
    /// Dân làng: mỗi cấp nhà dân có một dân (đầu ván 2 nhà cấp 1 = 2 dân).
    public var workers = Config.startWorkers
    public var houses = 2
    /// Đầu ván chưa có lính: phải xây doanh trại.
    public var warriors = 0
    public var archers = 0
    public var lancers = 0

    public init() {}

    public var soldiers: Int { warriors + archers + lancers }

    /// Số dân làm từng việc lúc này.
    public func jobs() -> [Job: Int] {
        var out: [Job: Int] = [:]
        var left = workers
        if let plan = jobPlan {
            for j in Job.allCases {
                let n = min(left, max(0, plan[j] ?? 0))
                out[j] = n
                left -= n
            }
        }
        // Tự động: mỗi dân còn lại làm loại tài nguyên đang thiếu nhất (tính cả phần dân đã được chia sẽ làm ra).
        while left > 0 {
            let j = scarcest(out)
            out[j, default: 0] += 1
            left -= 1
        }
        return out
    }

    /// Việc cho tài nguyên đang thiếu nhất. Vàng, đá cần ít hơn gỗ, thịt nên tính nhẹ hơn; thịt chia đều ruộng và săn.
    func scarcest(_ have: [Job: Int]) -> Job {
        func stock(_ v: Double) -> Double { (v / 25).rounded(.down) * 25 }
        func made(_ jobs: [Job]) -> Double { jobs.reduce(0) { $0 + Double(have[$1] ?? 0) * $1.yield } * 9 }
        let scores: [(Job, Double)] = [
            (.wood, (stock(wood) + made([.wood])) / 1.0),
            (.farm, (stock(meat) + made([.farm, .hunt])) / 0.8),
            (.gold, (stock(gold) + 600 + made([.gold])) / 0.5),
            (.stone, (stock(stone) + 600 + made([.stone])) / 0.5),
        ]
        let best = scores.min { $0.1 < $1.1 }!.0
        if best == .farm && (have[.farm] ?? 0) > (have[.hunt] ?? 0) { return .hunt }
        return best
    }

    public func count(_ t: SoldierType) -> Int {
        switch t {
        case .warrior: return warriors
        case .archer: return archers
        case .lancer: return lancers
        }
    }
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

/// Thế trận của một nước (nút ⚔️): Tấn công kéo 2/3 lính đi đánh, Tuần tra như thường, Phòng thủ giữ lính quanh thành.
public enum Stance: String, CaseIterable, Sendable {
    case attack, patrol, defend

    public var title: String {
        switch self {
        case .attack: return "Tấn công"
        case .patrol: return "Tuần tra"
        case .defend: return "Phòng thủ"
        }
    }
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
    public internal(set) var economy: [String: Economy] = [:]
    public private(set) var towns: [String: Town] = [:]
    public private(set) var battle: Battle?
    public private(set) var winner: String?
    public private(set) var eliminated: [String] = []
    private var gap = 0.0
    /// Sức mạnh tự tăng theo thời gian (chưa cộng lính và công trình).
    private var growth: [String: Double] = [:]
    private var workerTimer: [String: Double] = [:]
    private var aiTimer = 0.0
    /// Nước bật chế độ chiến tranh (thế Tấn công).
    public private(set) var warMode: Set<String> = []
    /// Thế trận từng nước (mặc định Tuần tra).
    public private(set) var stances: [String: Stance] = [:]
    /// Nước bị chọn để tấn công (chạm nhà chính nước đó, chọn Tấn công).
    public private(set) var attackTarget: [String: String] = [:]
    /// Nước này gửi 1/3 lính sang bảo vệ nước kia.
    public private(set) var guards: [String: String] = [:]
    private var warWait = 0.0
    private var speeds: [String: Double] = [:]
    private let travelTiles: (String, String) -> Int
    private let rand: Mulberry32

    public init(setup: MatchSetup, travelTiles: @escaping (String, String) -> Int, rand: Mulberry32) {
        self.setup = setup
        self.travelTiles = travelTiles
        self.rand = rand
        alive = setup.countries.map(\.code)
        for c in setup.countries {
            growth[c.code] = Config.baseStrength
            speeds[c.code] = Double(c.speed)
            economy[c.code] = Economy()
            towns[c.code] = Town()
            updateStrength(c.code)
        }
    }

    private func updateStrength(_ code: String) {
        let e = economy[code] ?? Economy()
        let t = towns[code] ?? Town()
        // Lính mạnh hơn theo cấp loại lính (cấp 1 là gốc).
        let star = { (n: Int, type: SoldierType) in Double(n) * (1 + Kingdom.starBonus * Double(t.unitLevel(type) - 1)) }
        let army = star(e.warriors, .warrior) + star(e.archers, .archer) + star(e.lancers, .lancer)
        strength[code] = (growth[code] ?? Config.baseStrength) + army * Kingdom.strengthPerSoldier + t.bonusStrength
    }

    /// Được xây / nâng cấp không (còn sống, chưa hết trận).
    public func canBuild(_ code: String) -> Bool { phase != .over && alive.contains(code) }

    /// Bảng xây dựng của một nước.
    public func offers(_ code: String) -> [BuildOffer] {
        guard let t = towns[code] else { return [] }
        return t.offers(economy[code] ?? Economy(), open: canBuild(code))
    }

    /// Xây / nâng cấp cho một nước (người chơi bấm, hoặc máy tự xây). Trả về công trình sau khi đổi.
    @discardableResult
    public func perform(_ code: String, _ action: BuildAction) -> Building? {
        guard canBuild(code), var t = towns[code], var e = economy[code] else { return nil }
        guard let b = t.perform(action, &e) else { return nil }
        e.houses = t.count(.house)
        towns[code] = t
        economy[code] = e
        updateStrength(code)
        return b
    }

    /// Phá dỡ một công trình (không phá được thành chính): hoàn lại toàn bộ gỗ, thịt đã bỏ ra cho mọi cấp.
    @discardableResult
    public func demolish(_ code: String, _ id: Int) -> Cost? {
        guard canBuild(code), var t = towns[code], var e = economy[code] else { return nil }
        guard let refund = t.demolish(id, &e) else { return nil }
        e.houses = t.count(.house)
        e.workers = min(e.workers, t.workerCap)
        towns[code] = t
        economy[code] = e
        updateStrength(code)
        return refund
    }

    /// Mua `count` lính loại `type` ở các nhà luyện. Trả về số lính đã mua.
    @discardableResult
    public func train(_ code: String, _ type: SoldierType, count: Int) -> Int {
        guard canBuild(code), var t = towns[code], var e = economy[code] else { return 0 }
        let n = t.train(type, count, &e)
        towns[code] = t
        economy[code] = e
        return n
    }

    /// Nâng cấp cả loại lính (mọi lính loại đó, cả lính luyện sau). Trả về cấp mới.
    @discardableResult
    public func research(_ code: String, _ type: SoldierType) -> Int? {
        guard canBuild(code), var t = towns[code], var e = economy[code] else { return nil }
        guard let l = t.research(type, &e) else { return nil }
        towns[code] = t
        economy[code] = e
        updateStrength(code)
        return l
    }

    /// Quà thử nghiệm, thịt lính mang về: cộng thêm tài nguyên cho một nước.
    public func grant(_ code: String, wood: Double = 0, meat: Double = 0, gold: Double = 0, stone: Double = 0) {
        guard var e = economy[code] else { return }
        e.wood += wood
        e.meat += meat
        e.gold += gold
        e.stone += stone
        economy[code] = e
    }

    /// Người chơi chia việc cho dân.
    /// Chia việc theo kế hoạch người chơi; nil = tự động (ưu tiên tài nguyên đang ít).
    public func setJobs(_ code: String, _ plan: [Job: Int]?) {
        economy[code]?.jobPlan = plan
    }

    /// Chế độ chiến tranh: nước này chủ động đánh nước gần nhất (đang chuẩn bị thì vào chiến tranh luôn).
    public func setWarMode(_ code: String, _ on: Bool) {
        setStance(code, on ? .attack : .patrol)
    }

    public func stance(_ code: String) -> Stance { stances[code] ?? .patrol }

    /// Đổi thế trận. Tấn công: kéo 2/3 lính đánh `target` (nil = nước gần nhất). Phòng thủ: thủ thành mạnh hơn 25%.
    public func setStance(_ code: String, _ s: Stance, target: String? = nil) {
        stances[code] = s
        if s == .attack {
            warMode.insert(code)
            warWait = 3
            if let target { attackTarget[code] = target } else { attackTarget[code] = nil }
        } else {
            warMode.remove(code)
            attackTarget[code] = nil
        }
    }

    /// Gửi 1/3 lính sang bảo vệ nước `target` (nil = gọi về).
    public func setGuard(_ code: String, _ target: String?) {
        guards[code] = target == code ? nil : target
    }

    /// Phần lính đang ở nhà (đi đánh thì còn 1/3, đi bảo vệ nước khác thì còn 2/3).
    public func homeShare(_ code: String) -> Double {
        var k = 1.0
        if let b = battle, b.attacker == code, stance(code) == .attack { k -= 2.0 / 3 }
        if let g = guards[code], alive.contains(g) { k -= 1.0 / 3 }
        return max(0, k)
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
            growth[code, default: Config.baseStrength] += Config.strengthPerSec * k * dt
            var e = economy[code] ?? Economy()
            var t = towns[code] ?? Town()
            // Mỗi dân làm một việc: đốn củi, trồng trọt, săn cừu, đào vàng, đục đá.
            for (job, n) in e.jobs() where n > 0 {
                let got = Double(n) * job.yield * k * dt
                switch job {
                case .wood: e.wood += got
                case .farm, .hunt: e.meat += got
                case .gold: e.gold += got
                case .stone: e.stone += got
                }
            }
            // Thêm thợ đều đặn, tới mức nhà dân chứa được.
            var wt = (workerTimer[code] ?? 0) + dt * k
            if wt >= Config.workerEvery {
                if e.workers < t.workerCap {
                    e.workers += 1
                    wt -= Config.workerEvery
                } else {
                    wt = Config.workerEvery
                }
            }
            workerTimer[code] = wt
            t.step(dt, k, &e)
            e.houses = t.count(.house)
            towns[code] = t
            economy[code] = e
            updateStrength(code)
        }

        // Các nước máy tự xây, nâng cấp mỗi 4 giây game.
        aiTimer += dt
        if aiTimer >= 4 {
            aiTimer = 0
            for code in alive where code != setup.viewer {
                if let t = towns[code], let a = t.aiChoice(economy[code] ?? Economy()) { perform(code, a) }
                if let t = towns[code] {
                    let plan = t.aiArmy(economy[code] ?? Economy()) { rand.next() }
                    if let r = plan.research { research(code, r) }
                    if let tr = plan.train { train(code, tr, count: 1 + Int(rand.next() * 3)) }
                }
            }
        }

        // Chế độ chiến tranh: nước bật sẽ đánh nước gần nhất, không chờ hết giờ chuẩn bị.
        if phase != .over, battle == nil, let w = warMode.first(where: { alive.contains($0) }) {
            if phase == .prep {
                phase = .war
                gap = Config.battleGap
                events.append(.war)
            }
            warWait -= dt
            if warWait <= 0 {
                warWait = Config.warModeGap
                startBattle(&events, attacker: w)
                return
            }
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

    private func startBattle(_ events: inout [FlowEvent], attacker forced: String? = nil) {
        let attacker = forced ?? pick(alive)
        let others = alive.filter { $0 != attacker }
        // Nước chủ động đánh thì đánh nước gần nhất.
        let chosen = attackTarget[attacker].flatMap { others.contains($0) ? $0 : nil }
        let defender = chosen ?? (forced != nil ? (others.min { travelTiles(attacker, $0) < travelTiles(attacker, $1) } ?? pick(others)) : pick(others))
        let tiles = travelTiles(attacker, defender)
        let march = Double(tiles) / (Config.marchTilesPerSec * ((speeds[attacker] ?? 100) / 100))
        let b = Battle(attacker: attacker, defender: defender, tiles: tiles, marchSeconds: march, fightSeconds: Config.fightSeconds, elapsed: 0)
        battle = b
        events.append(.battle(b))
    }

    /// Sức hai bên trong trận: bên Tấn công chỉ mang 2/3 lính; bên thủ Phòng thủ mạnh hơn 25%,
    /// cộng 1/3 sức của các nước đang gửi lính sang bảo vệ (không tính bên đánh).
    public func battleStrength(_ b: Battle) -> (attack: Double, defend: Double) {
        let base = { (c: String) in self.strength[c] ?? 0 }
        let growthA = growth[b.attacker] ?? 0
        var sa = base(b.attacker)
        if stance(b.attacker) == .attack { sa = growthA + (sa - growthA) * 2 / 3 }
        var sd = base(b.defender) * (stance(b.defender) == .defend ? 1.25 : 1)
        for (helper, target) in guards where target == b.defender && helper != b.attacker && alive.contains(helper) {
            sd += base(helper) / 3
        }
        return (sa, sd)
    }

    private func resolveBattle(_ events: inout [FlowEvent]) {
        guard let b = battle else { return }
        battle = nil
        let sa = battleStrength(b).attack
        let sd = battleStrength(b).defend
        let attackerWins = rand.next() < sa / max(0.0001, sa + sd)
        let winner = attackerWins ? b.attacker : b.defender
        let loser = attackerWins ? b.defender : b.attacker
        growth[winner] = max(Config.baseStrength * 0.5, (growth[winner] ?? 0) - (strength[loser] ?? 0) * Config.battleAttrition)
        if var e = economy[winner] {
            let keep = { (n: Int) in Int((Double(n) * Kingdom.survivors).rounded()) }
            e.warriors = keep(e.warriors)
            e.archers = keep(e.archers)
            e.lancers = keep(e.lancers)
            economy[winner] = e
        }
        updateStrength(winner)
        alive.removeAll { $0 == loser }
        economy[loser]?.warriors = 0
        economy[loser]?.archers = 0
        economy[loser]?.lancers = 0
        eliminated.append(loser)
        guards[loser] = nil
        for (k, v) in guards where v == loser { guards[k] = nil }
        attackTarget = attackTarget.filter { $0.value != loser }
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
