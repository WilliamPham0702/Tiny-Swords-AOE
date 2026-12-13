// Diễn biến một trận (port từ src/game/flow.ts).
//
// 1. Chuẩn bị (10 phút): 5 nước tự gom tài nguyên, xây dựng; sức mạnh tăng theo Tốc độ.
// 2. Chiến tranh: mỗi lượt bốc ngẫu nhiên 1 nước còn sống đánh 1 nước còn sống khác; bên thua bị loại.
// 3. Hết trận khi chỉ còn 1 nước. Nước người chơi bị loại thì tua nhanh x20 để kết thúc sớm.
// 4. Hết 30 phút mà còn nhiều nước: tua nhanh x20, đánh tiếp tới khi còn 1 nước.

public enum Phase: Sendable, Codable { case prep, war, over }

/// Tài nguyên và dân số của một nước (hiện trên HUD khi xem nước đó).
public struct Economy: Sendable, Equatable, Codable {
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
    /// Tu sĩ, Pháp sư (luyện ở Tu viện).
    public var monks = 0
    public var mages = 0
    /// Phù thuỷ (luyện ở Tu viện cấp 2).
    public var witches = 0
    /// Tiên Tri (luyện ở Tu viện khi thành đạt 10 sao).
    public var prophets = 0

    public init() {}

    enum CodingKeys: String, CodingKey { case wood, meat, gold, stone, jobPlan, workers, houses, warriors, archers, lancers, monks, mages, witches, prophets }

    /// Đọc được cả file lưu cũ (chưa có Tu sĩ, Pháp sư).
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        wood = try c.decode(Double.self, forKey: .wood)
        meat = try c.decode(Double.self, forKey: .meat)
        gold = try c.decode(Double.self, forKey: .gold)
        stone = try c.decode(Double.self, forKey: .stone)
        jobPlan = try c.decodeIfPresent([Job: Int].self, forKey: .jobPlan)
        workers = try c.decode(Int.self, forKey: .workers)
        houses = try c.decode(Int.self, forKey: .houses)
        warriors = try c.decode(Int.self, forKey: .warriors)
        archers = try c.decode(Int.self, forKey: .archers)
        lancers = try c.decode(Int.self, forKey: .lancers)
        monks = try c.decodeIfPresent(Int.self, forKey: .monks) ?? 0
        mages = try c.decodeIfPresent(Int.self, forKey: .mages) ?? 0
        witches = try c.decodeIfPresent(Int.self, forKey: .witches) ?? 0
        prophets = try c.decodeIfPresent(Int.self, forKey: .prophets) ?? 0
    }

    public var soldiers: Int { warriors + archers + lancers + monks + mages + witches + prophets }

    /// Thêm (hoặc bớt, `n` âm) lính loại `t`, không xuống dưới 0.
    public mutating func add(_ t: SoldierType, _ n: Int) {
        switch t {
        case .warrior: warriors = max(0, warriors + n)
        case .archer: archers = max(0, archers + n)
        case .lancer: lancers = max(0, lancers + n)
        case .monk: monks = max(0, monks + n)
        case .mage: mages = max(0, mages + n)
        case .witch: witches = max(0, witches + n)
        case .prophet: prophets = max(0, prophets + n)
        }
    }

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
        case .monk: return monks
        case .mage: return mages
        case .witch: return witches
        case .prophet: return prophets
        }
    }
}

/// Kiểu đánh: Chiếm (giết Vua, đánh sập nhà chính) hay Cướp (phá nhà kho, mang tài nguyên về).
/// Đánh một nhà (strike): người chơi chọn lính rồi chạm một nhà (không phải nhà chính) nước khác: đánh sập đúng nhà đó rồi kéo quân về.
public enum BattleKind: Sendable, Equatable, Codable { case conquer, raid, strike }

/// Diễn biến trong trận: đánh lính thủ, rồi đánh Vua, rồi đánh sập từng nhà (trừ thành chính), cuối cùng là thành chính.
/// Cướp: đánh nhà kho.
public enum SiegeStage: Sendable, Equatable, Codable { case march, troops, king, building(Int), castle, storage(Int), done }

public struct Battle: Sendable, Equatable, Codable {
    public let attacker: String
    public let defender: String
    public let kind: BattleKind
    /// Số ô quân phải đi.
    public let tiles: Int
    public let marchSeconds: Double
    /// Giây giao chiến tối đa: quá thì bên đánh rút về.
    public let fightSeconds: Double
    /// Giây game đã trôi qua kể từ lúc xuất quân.
    public var elapsed: Double
    /// Lính bên đánh mang theo (số thực, giảm dần khi chết).
    public var force: [SoldierType: Double]
    /// Quân lúc xuất phát (để vẽ tỉ lệ còn sống).
    public let forceStart: Double
    /// Vua bên đánh dẫn đầu.
    public let kingLeads: Bool
    /// Lính thủ lúc vào trận.
    public var defendStart: Double = 0
    public var kingHP: Double
    public let kingMax: Double
    public var castleHP: Double
    public let castleMax: Double
    /// Máu nhà kho đang bị đánh (Cướp).
    public var storeHP: Double = 0
    public var storeMax: Double = 0
    public var stage: SiegeStage = .march
    /// Tài nguyên đã cướp được.
    public var loot = Stock()
    /// Đánh một nhà: id nhà bị nhắm; loại nhà đã đánh sập được (nil = chưa).
    public var targetId: Int? = nil
    public var struck: BuildingKind? = nil
    /// Tiến độ thôi miên của Tiên Tri bên thủ (nil = chưa có).
    public var mindTimer: Double? = nil
    /// Tiến độ thôi miên của Tiên Tri bên đánh (nil = chưa có).
    public var attackMindTimer: Double? = nil

    public var forceLeft: Double { force.values.reduce(0, +) }
    public var fighting: Bool { elapsed >= marchSeconds }
    /// Giây quân tới biên giới nước bị đánh (sau đó đi bộ vào thành, tới `marchSeconds` mới giao chiến).
    public var landing: Double { max(0, marchSeconds - Config.arrivalSeconds) }
}

/// Kết quả một trận.
public enum BattleResult: Sendable, Equatable {
    /// Bên đánh giết Vua, đánh sập nhà chính: bên thủ bị loại.
    case conquered
    /// Bên thủ đánh lui (hết quân đánh hoặc quá giờ).
    case repelled
    /// Cướp xong, mang tài nguyên về.
    case raided(Stock)
    /// Đánh sập được đúng nhà được nhắm, kéo quân về.
    case struck(BuildingKind)
}

/// Thế trận của một nước (nút ⚔️): Tấn công kéo 100% lính đi đánh, Tuần tra như thường, Phòng thủ giữ lính quanh thành.
public enum Stance: String, CaseIterable, Sendable, Codable {
    case attack, raid, patrol, defend
    /// Chiến tranh (trước là Tự động): khi công tắc Chiến tranh bật thì nước này đánh phá nước khác, từ ngoài vào trong. Mặc định của các nước máy.
    case auto

    public var title: String {
        switch self {
        case .auto: return "Chiến tranh"
        case .attack: return "Tấn công"
        case .raid: return "Cướp"
        case .patrol: return "Tuần tra"
        case .defend: return "Phòng thủ"
        }
    }
}

public enum SpeedupReason: Sendable { case viewerLost, overtime }

/// Một toán quái của nước Goblin đang cướp phá một nước.
public struct GoblinBand: Sendable, Equatable, Codable {
    public let id: Int
    public let target: String
    /// Quái còn lại (số thực, giảm dần khi chết).
    public var count: Double
    /// Số quái lúc xuất phát, theo loại (để trả quái còn sống về nước Goblin).
    public let taken: [SoldierType: Int]
    public var time = 0.0
    /// Số lính nước bị cướp đã bị quái giết (mỗi lính giết được thêm 1 quái cho nước Goblin).
    public var kills = 0

    public var start: Int { taken.values.reduce(0, +) }
}

/// Chế độ Ngẫu nhiên "Goblin cuồng nộ": quái mỗi nước nhân `mult` lần số lượng và sức mạnh, đánh lính cả nước.
public struct Frenzy: Sendable, Equatable, Codable {
    public let mult: Int
    public var time = 0.0
    /// Quái còn lại ở từng nước (số thực).
    public var left: [String: Double]
    /// Lính từng nước bị giết, số quái bị hạ, tài nguyên nhận được.
    public var lost: [String: Int] = [:]
    public var slain: [String: Int] = [:]
    public var loot: [String: Double] = [:]
}

public enum FlowEvent: Sendable {
    case frenzyStart(Frenzy)
    case frenzyEnd(Frenzy)
    case war
    case battle(Battle)
    case battleEnd(Battle, BattleResult)
    case speedup(Double, SpeedupReason)
    case over(winner: String, viewerWon: Bool)
    /// Nước Goblin bị đánh bại: bên thắng nhận tài nguyên, nước Goblin xây lại từ đầu.
    case goblinFell(by: String, reward: Stock)
    /// Một toán quái kéo tới cướp phá / rút về.
    case goblinBand(GoblinBand)
    case goblinBandEnd(GoblinBand)
    /// Tiên Tri của nước `by` thôi miên `count` lính đối phương; trận diễn ra ở nước `at` (bên thủ).
    case mindControl(by: String, at: String, count: Int)
    /// Tin ngoại giao (ký / hết hạn hiệp ước).
    case diplomacy(String)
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
    /// Thuộc địa: nước bị thắng (key) thuộc về nước thắng (value). Đất của thuộc địa đổi sang màu nước chủ.
    public private(set) var colonyOf: [String: String] = [:]
    /// Thuộc địa đang ở chế độ Bảo vệ: lính đóng ở đó đứng thủ nhiều vòng quanh thành (thủ mạnh hơn).
    public private(set) var colonyDefend: Set<String> = []
    /// Thuộc địa tự xây, luyện, nghiên cứu (bài thử tắt để tự điều khiển).
    public var colonyAuto = true
    public func setColonyDefend(_ code: String, _ on: Bool) {
        if on, colonyOf[code] != nil { colonyDefend.insert(code) } else { colonyDefend.remove(code) }
    }
    /// Số dân đang làm việc ở thuộc địa (theo số nhà dân của thuộc địa).
    public func colonyWorkers(_ code: String) -> Int { colonyOf[code] == nil ? 0 : (towns[code]?.workerCap ?? 0) }
    private var gap = 0.0
    /// Sức mạnh tự tăng theo thời gian (chưa cộng lính và công trình).
    private var growth: [String: Double] = [:]
    private var workerTimer: [String: Double] = [:]
    private var aiTimer = 0.0
    /// Nước bật chế độ chiến tranh (thế Tấn công).
    public private(set) var warMode: Set<String> = []
    /// Công tắc Chiến tranh (toàn ván): khi bật, các nước đang ở thế Chiến tranh đánh phá lẫn nhau, từ ngoài vào trong.
    public private(set) var warOn = false
    /// Thế trận từng nước (mặc định Tuần tra).
    public private(set) var stances: [String: Stance] = [:]
    /// Nước bị chọn để tấn công (chạm nhà chính nước đó, chọn Tấn công).
    public private(set) var attackTarget: [String: String] = [:]
    /// Nước này gửi 1/3 lính sang bảo vệ nước kia.
    public private(set) var guards: [String: String] = [:]
    /// Loại lính người chơi đã chọn để đi đánh (nil = kéo 100% mọi loại).
    public private(set) var attackTypes: [String: Set<SoldierType>] = [:]
    /// Nhà (không phải nhà chính) bị chọn để đánh: đánh sập đúng nhà đó rồi về.
    public private(set) var attackBuilding: [String: Int] = [:]
    /// Khoảng cách từ một nhà tới nhà chính của nước đó (app đưa vào theo bản đồ riêng): đánh sập nhà xa nhất trước,
    /// từ ngoài vào trong. nil (bài thử) thì sập nhà bắn ra trước.
    public var buildingDistance: ((String, Int) -> Double)?
    /// Phần lẻ lính chết chưa trừ (để trừ đúng số nguyên).
    private var lossAcc: [String: [SoldierType: Double]] = [:]
    private var warWait = 0.0
    /// Các toán quái Goblin đang cướp phá.
    public private(set) var bands: [GoblinBand] = []
    private var bandTimer = Config.goblinBandFirst
    private var bandId = 0
    /// Bật chế độ Ngẫu nhiên (ứng dụng bật; bài thử mặc định tắt để dãy ngẫu nhiên không đổi).
    public var randomEvents = false
    public private(set) var frenzy: Frenzy?
    public private(set) var frenzyCount = 0
    private var eventTimer = -1.0
    private lazy var eventRand = Mulberry32(seed: setup.seed &* 40503 &+ 11)
    private var lootAcc: [String: Double] = [:]
    /// Số lần nước Goblin bị đánh bại trong trận.
    public private(set) var goblinFalls = 0
    private var speeds: [String: Double] = [:]
    private let travelTiles: (String, String) -> Int
    let rand: Mulberry32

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
        computeTraits()
    }

    /// Mỗi ván các nước máy có sức mạnh và độ hung hăng khác nhau (chia theo hạt giống ván, không dùng dãy ngẫu nhiên của trận).
    private func computeTraits() {
        var state = setup.seed &* 2654435761 &+ 97
        func roll() -> Double {
            state = state &* 1664525 &+ 1013904223
            return Double(state >> 8) / Double(1 << 24)
        }
        func shuffled(_ a: [Double]) -> [Double] {
            var a = a
            for i in stride(from: a.count - 1, to: 0, by: -1) { a.swapAt(i, Int(roll() * Double(i + 1))) }
            return a
        }
        let bots = setup.countries.map(\.code).filter { $0 != setup.viewer && $0 != setup.goblin }.sorted()
        let powers = shuffled(Config.botPowerLevels), moods = shuffled(Config.botAggressionLevels)
        for (i, code) in bots.enumerated() {
            traits[code] = BotTrait(power: powers[i % powers.count], aggression: moods[i % moods.count])
        }
    }

    /// Mã nước Goblin (nil nếu trận không có).
    public var goblin: String? { setup.goblin }
    public func isGoblin(_ code: String) -> Bool { code == setup.goblin }
    /// Các nước tranh thắng thua (trừ nước Goblin).
    public var rivals: [String] { alive.filter { $0 != setup.goblin } }

    func refreshStrength(_ code: String) { updateStrength(code) }

    private func updateStrength(_ code: String) {
        let e = economy[code] ?? Economy()
        let t = towns[code] ?? Town()
        // Lính mạnh hơn theo cấp loại lính (cấp 1 là gốc).
        let star = { (n: Int, type: SoldierType) in Double(n) * (1 + Kingdom.starBonus * Double(t.unitLevel(type) - 1)) }
        let army = SoldierType.allCases.reduce(0.0) { $0 + star(e.count($1), $1) }
        strength[code] = (growth[code] ?? Config.baseStrength) + army * Kingdom.strengthPerSoldier + t.bonusStrength
    }

    /// Được xây / nâng cấp không (còn sống, chưa hết trận).
    public func canBuild(_ code: String) -> Bool { phase != .over && (alive.contains(code) || colonyOf[code] != nil) }

    /// Các nước thuộc địa (đã bị thắng, nay do nước khác quản): tự xây, luyện lính bằng bot.
    public var colonies: [String] { colonyOf.keys.sorted() }

    /// Bảng xây dựng của một nước.
    public func offers(_ code: String) -> [BuildOffer] {
        guard let t = towns[code] else { return [] }
        return t.offers(economy[realm(code)] ?? Economy(), open: canBuild(code))
    }

    /// Kho tài nguyên dùng cho một nước: thuộc địa dùng kho của nước thắng.
    private func realm(_ code: String) -> String { colonyOf[code] ?? code }

    /// Xây / nâng cấp cho một nước (người chơi bấm, hoặc máy tự xây). Trả về công trình sau khi đổi.
    @discardableResult
    public func perform(_ code: String, _ action: BuildAction) -> Building? {
        guard canBuild(code), var t = towns[code], var e = economy[realm(code)] else { return nil }
        guard let b = t.perform(action, &e) else { return nil }
        e.houses = t.activeCount(.house)
        towns[code] = t
        economy[realm(code)] = e
        updateStrength(code)
        return b
    }

    /// Phá dỡ một công trình (không phá được thành chính): hoàn lại toàn bộ gỗ, thịt đã bỏ ra cho mọi cấp.
    @discardableResult
    public func demolish(_ code: String, _ id: Int) -> Cost? {
        guard canBuild(code), var t = towns[code], var e = economy[realm(code)] else { return nil }
        guard let refund = t.demolish(id, &e) else { return nil }
        e.houses = t.activeCount(.house)
        e.workers = min(e.workers, t.workerCap)
        towns[code] = t
        economy[realm(code)] = e
        updateStrength(code)
        return refund
    }

    /// Mua `count` lính loại `type` ở các nhà luyện. Trả về số lính đã mua.
    @discardableResult
    public func train(_ code: String, _ type: SoldierType, count: Int) -> Int {
        guard canBuild(code), var t = towns[code], var e = economy[realm(code)] else { return 0 }
        let n = t.train(type, count, &e)
        towns[code] = t
        economy[realm(code)] = e
        return n
    }

    /// Nâng cấp cả loại lính (mọi lính loại đó, cả lính luyện sau). Trả về cấp mới.
    @discardableResult
    public func research(_ code: String, _ type: SoldierType) -> Int? {
        guard canBuild(code), var t = towns[code], var e = economy[realm(code)] else { return nil }
        guard let l = t.research(type, &e) else { return nil }
        towns[code] = t
        economy[realm(code)] = e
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

    /// Thêm lính ngay (quà thử nghiệm, ảnh kiểm tra trên CI).
    public func addSoldiers(_ code: String, _ t: SoldierType, _ n: Int) {
        guard var e = economy[code] else { return }
        e.add(t, n)
        economy[code] = e
        updateStrength(code)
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

    /// Bật/tắt Chiến tranh toàn ván. Bật: nước Chiến tranh (thế Tự động) bắt đầu đánh nhau; tắt: ngừng đánh mới.
    public func setWar(_ on: Bool) {
        warOn = on
        if !on { gap = max(gap, 30) } else { gap = min(gap, Config.warBattleGap) }
    }

    /// Khoảng nghỉ giữa hai trận: ngắn hơn khi Chiến tranh đang bật.
    private var nextGap: Double { warOn ? Config.warBattleGap : (botAggression ? Config.botBattleGap : Config.battleGap) }

    /// Tự động: nước bạn tự xây, luyện lính và đánh như nước máy; bạn vẫn can thiệp được bằng tay.
    public private(set) var viewerAuto = false

    public func setViewerAuto(_ on: Bool) {
        viewerAuto = on
        setStance(setup.viewer, on ? .auto : .patrol)
    }

    /// Thế trận đã chọn. Nước máy mặc định Tự động, người chơi mặc định Tuần tra.
    public func stance(_ code: String) -> Stance { stances[code] ?? (code == setup.viewer ? .patrol : .auto) }

    /// Nước mạnh (sức mạnh từ mức trung bình các nước thường còn sống trở lên).
    public func isStrong(_ code: String) -> Bool {
        let list = rivals
        guard !list.isEmpty else { return true }
        let avg = list.reduce(0.0) { $0 + (strength[$1] ?? 0) } / Double(list.count)
        return (strength[code] ?? 0) >= avg * 0.95
    }

    /// Thế trận thật đang dùng: Tự động thì nước yếu Phòng thủ, nước mạnh Tấn công.
    public func posture(_ code: String) -> Stance {
        let s = stance(code)
        guard s == .auto else { return s }
        return isStrong(code) ? .attack : .defend
    }

    /// Đổi thế trận. Tấn công: kéo 100% lính đánh `target` (nil = nước gần nhất). Phòng thủ: thủ thành mạnh hơn 25%.
    /// `types`: chỉ mang các loại lính này (mọi lính của loại đó); nil = kéo 100% lính mọi loại.
    public func setStance(_ code: String, _ s: Stance, target: String? = nil, types: Set<SoldierType>? = nil, building: Int? = nil) {
        stances[code] = s
        attackBuilding[code] = s == .attack && target != nil ? building : nil
        if s == .attack || s == .raid {
            warMode.insert(code)
            warWait = 3
            if let target { attackTarget[code] = target } else { attackTarget[code] = nil }
            attackTypes[code] = types.flatMap { $0.isEmpty ? nil : $0 }
        } else {
            warMode.remove(code)
            attackTarget[code] = nil
            attackTypes[code] = nil
        }
    }

    /// Gửi 1/3 lính sang bảo vệ nước `target` (nil = gọi về).
    public func setGuard(_ code: String, _ target: String?) {
        guards[code] = target == code ? nil : target
    }

    /// Phần lính đang ở nhà khi đi bảo vệ nước khác (gửi 1/3).
    public func homeShare(_ code: String) -> Double {
        var k = 1.0
        if let g = guards[code], alive.contains(g) { k -= 1.0 / 3 }
        return max(0, k)
    }

    /// Lính đang ở nhà theo loại: trừ quân đang đi đánh và 1/3 đi bảo vệ nước khác.
    public func homeArmy(_ code: String) -> [SoldierType: Int] {
        let e = economy[code] ?? Economy()
        let share = homeShare(code)
        var out: [SoldierType: Int] = [:]
        for t in SoldierType.allCases {
            var n = Double(e.count(t))
            if let b = battle, b.attacker == code { n -= (b.force[t] ?? 0).rounded(.up) }
            out[t] = max(0, Int((max(0, n) * share).rounded()))
        }
        return out
    }

    /// Lính đóng ở từng thuộc địa (theo mã thuộc địa). Vẫn nằm trong kho nước chính; chỉ là chỗ đứng.
    public private(set) var garrison: [String: [SoldierType: Int]] = [:]

    /// Hiệp ước giữa các nước (khóa = hai mã nước sắp xếp, ngăn bởi "|").
    public internal(set) var treaties: [String: Treaty] = [:]
    public internal(set) var tributes: [Tribute] = []
    /// Tình báo lần do thám gần nhất theo nước.
    public internal(set) var scouted: [String: Intel] = [:]
    var cooldown: [String: Double] = [:]
    /// Công nghệ đã nghiên cứu theo nước.
    public internal(set) var techs: [String: [Tech: Int]] = [:]
    /// Chuyến đi xa của Vua người chơi (nil = Vua ở nhà).
    public internal(set) var kingTrip: KingTrip?
    /// Giây còn lại Vua dưỡng thương sau khi bị đánh lui, chưa đi xa được.
    public internal(set) var kingRest = 0.0
    /// Vòng vũ khí quanh Vua của người chơi đang bật (chế độ Chiến đấu của loại Vua). App cập nhật mỗi khung hình.
    public var ringOn = false
    var diplomacyTimer = 0.0
    var aiWonderTimer = 0.0
    var missionTimer = 0.0
    var pendingNotices: [String] = []
    /// Thống kê, nhiệm vụ đã xong, Kỳ quan đang xây (giây đã xây).
    public internal(set) var stats: [String: NationStats] = [:]
    public internal(set) var missionsDone: Set<String> = []
    public internal(set) var wonder: [String: Double] = [:]
    var dipSeed: UInt32 = 12345
    /// Nước máy tự ký hòa hoãn với nhau (tắt trong vài bài thử cần dãy diễn biến cố định).
    public var botDiplomacy = true
    /// (App bật; mặc định tắt để bài thử có dãy diễn biến cố định.) Nước máy có sức mạnh/độ hung hăng riêng và liên tục đi đánh chiếm (kể cả nước bạn và thuộc địa), không chờ bật Chiến tranh.
    public var botAggression = false
    /// Tính cách các nước máy của ván này.
    public private(set) var traits: [String: BotTrait] = [:]
    func botPower(_ code: String) -> Double { botAggression && code != setup.viewer ? (traits[code]?.power ?? 1) : 1 }

    /// Lính đang đứng ở chỗ `code`: thủ đô = kho trừ lính đóng ở thuộc địa; thuộc địa = lính đóng ở đó.
    public func stationed(_ code: String) -> [SoldierType: Int] {
        if colonyOf[code] != nil { return garrison[code] ?? [:] }
        let e = economy[code] ?? Economy()
        let mine = colonies.filter { colonyOf[$0] == code }
        var out: [SoldierType: Int] = [:]
        for t in SoldierType.allCases {
            let away = mine.reduce(0) { $0 + (garrison[$1]?[t] ?? 0) }
            out[t] = max(0, e.count(t) - away)
        }
        return out
    }

    /// Lính đóng ở thuộc địa không được nhiều hơn kho của nước chính (sau trận, lính chết trừ vào kho).
    private func clampGarrisons() {
        for c in colonies {
            guard let o = colonyOf[c], var g = garrison[c] else { continue }
            let e = economy[o] ?? Economy()
            for t in SoldierType.allCases {
                let others = colonies.filter { colonyOf[$0] == o && $0 != c }.reduce(0) { $0 + (garrison[$1]?[t] ?? 0) }
                g[t] = min(g[t] ?? 0, max(0, e.count(t) - others))
            }
            garrison[c] = g
        }
    }

    /// Gọi toàn bộ lính đóng ở thuộc địa `colony` về thủ đô nước chính (lính vẫn trong kho chung, chỉ đổi chỗ đứng).
    /// Trả về số lính theo loại đã gọi về; rỗng nếu không phải thuộc địa hoặc không có lính.
    @discardableResult
    public func recallGarrison(_ colony: String) -> [SoldierType: Int] {
        guard colonyOf[colony] != nil, let g = garrison[colony] else { return [:] }
        let moved = g.filter { $0.value > 0 }
        garrison[colony] = [:]
        return moved
    }

    /// Gọi lính đóng ở mọi thuộc địa của `owner` về thủ đô (cứu viện). Trả về {thuộc địa: lính đã gọi về}.
    @discardableResult
    public func recallAllGarrisons(_ owner: String) -> [String: [SoldierType: Int]] {
        var out: [String: [SoldierType: Int]] = [:]
        for c in colonies where colonyOf[c] == owner {
            let m = recallGarrison(c)
            if !m.isEmpty { out[c] = m }
        }
        return out
    }

    /// Cắm cờ ở thuộc địa: đưa lính các loại `types` đang đứng ở thủ đô sang đóng ở thuộc địa `colony` để bảo vệ.
    /// Lính vẫn trong kho chung. Trả về số lính theo loại đã đưa đi; rỗng nếu không phải thuộc địa hoặc thủ đô hết lính.
    @discardableResult
    public func stationGarrison(_ colony: String, types: Set<SoldierType>, share: Double = 1) -> [SoldierType: Int] {
        guard let owner = colonyOf[colony] else { return [:] }
        let home = stationed(owner)
        var moved: [SoldierType: Int] = [:]
        for t in types {
            let n = share >= 1 ? (home[t] ?? 0) : Int((Double(home[t] ?? 0) * share).rounded(.up))
            if n > 0 {
                garrison[colony, default: [:]][t, default: 0] += n
                moved[t] = n
            }
        }
        return moved
    }

    /// Vua nước này đang dẫn quân đi đánh.
    public func kingAway(_ code: String) -> Bool { (battle.map { $0.attacker == code && $0.kingLeads } ?? false) || kingOnTrip(code) }

    public var remaining: Double { max(0, Config.matchSeconds - time) }
    public var prepRemaining: Double { max(0, Config.prepSeconds - time) }
    public var viewerAlive: Bool { alive.contains(setup.viewer) }

    /// Chạy tiếp `realSeconds` giây thật (nhân với timeScale).
    @discardableResult
    public func advance(_ realSeconds: Double, unscaled: Bool = false) -> [FlowEvent] {
        var events: [FlowEvent] = []
        // `unscaled`: chạy đúng tốc độ người chơi chọn, bỏ hệ số tua cuối ván (dùng khi đang có trận).
        var left = realSeconds * (unscaled ? 1 : timeScale)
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
        diplomacyStep(dt, &events)
        wonderStep(dt, &events)
        kingTripStep(dt, &events)
        randomEventStep(dt, &events)
        missionTimer += dt
        if missionTimer >= 2 { missionTimer = 0; missionStep(&events) }
        for code in alive {
            let k = (speeds[code] ?? 100) / 100 * botPower(code)
            growth[code, default: Config.baseStrength] += Config.strengthPerSec * k * dt
            var e = economy[code] ?? Economy()
            var t = towns[code] ?? Town()
            // Mỗi dân làm một việc: đốn củi, trồng trọt, săn cừu, đào vàng, đục đá.
            var gained = Stock()
            for (job, n) in e.jobs() where n > 0 {
                let got0 = Double(n) * job.yield * k * dt * (code == setup.viewer ? Config.viewerYield : 1)
                let tk: Tech
                switch job {
                case .wood: tk = .logging
                case .farm, .hunt: tk = .farming
                case .gold, .stone: tk = .mining
                }
                let got = got0 * (1 + Tech.yieldPerLevel * Double(techLevel(code, tk)))
                switch job {
                case .wood: e.wood += got; gained.wood += got
                case .farm, .hunt: e.meat += got; gained.meat += got
                case .gold: e.gold += got; gained.gold += got
                case .stone: e.stone += got; gained.stone += got
                }
            }
            recordGather(code, gained)
            // Tiền đã tiêu thì rút ở nhà chính trước, rồi mới tới kho; tài nguyên mới bỏ vào kho trước.
            // Thuộc địa đem tài nguyên về cho nước chủ.
            let owned = Double(colonyOf.values.filter { $0 == code }.count)
            if owned > 0 {
                let c = owned * Config.colonyYield * k * dt
                e.wood += c; gained.wood += c
                e.meat += c; gained.meat += c
            }
            t.reconcile(e)
            t.deposit(gained)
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
            e.houses = t.activeCount(.house)
            towns[code] = t
            economy[code] = e
            updateStrength(code)
        }

        // Các nước máy tự xây, nâng cấp mỗi nhịp (nước bạn cũng vậy khi bật Tự động).
        aiTimer += dt
        if aiTimer >= Config.aiPace {
            aiTimer = 0
            for code in alive where code != setup.viewer || viewerAuto {
                if let t = towns[code], let a = t.aiChoice(economy[code] ?? Economy()) { perform(code, a) }
                if code != setup.goblin, let tk = aiTech(code) { researchTech(code, tk) }
                if let t = towns[code] {
                    let plan = t.aiArmy(economy[code] ?? Economy()) { rand.next() }
                    if let r = plan.research { research(code, r) }
                    if let tr = plan.train { train(code, tr, count: isGoblin(code) || botPower(code) >= 1.3 ? 2 : 1) }
                }
            }
            // Thuộc địa tự chơi bằng kho của nước chính: xây, nghiên cứu, luyện lính như một phần của nước đó.
            for code in colonies {
                guard colonyAuto, let owner = colonyOf[code], let t = towns[code] else { continue }
                // Thuộc địa của bạn tự vận hành bằng kho của bạn, nhưng chỉ khi kho còn dư (không ăn hết tiền bạn định xài).
                if owner == setup.viewer, !viewerAuto {
                    let oe = economy[owner] ?? Economy()
                    guard oe.wood > 600, oe.meat > 600 else { continue }
                }
                if let a = t.aiChoice(economy[owner] ?? Economy()) { perform(code, a) }
                let plan = t.aiArmy(economy[owner] ?? Economy()) { rand.next() }
                if let r = plan.research { research(code, r) }
                if let tr = plan.train { train(code, tr, count: 1) }
            }
        }

        // Thuộc địa: nhà và hàng chờ luyện chạy bằng kho của nước thắng (nước thắng điều khiển).
        for code in colonies {
            guard let owner = colonyOf[code], var t = towns[code] else { continue }
            let k = (speeds[owner] ?? 100) / 100 * botPower(owner)
            var e = economy[owner] ?? Economy()
            let before = SoldierType.allCases.map { e.count($0) }
            t.step(dt, k, &e)
            // Lính luyện xong ở thuộc địa đứng lại ở đó.
            for (i, type) in SoldierType.allCases.enumerated() {
                let d = e.count(type) - before[i]
                if d > 0 { garrison[code, default: [:]][type, default: 0] += d }
            }
            towns[code] = t
            economy[owner] = e
            clampGarrisons()
            updateStrength(owner)
        }

        stepBands(dt, &events)

        // Chế độ chiến tranh: nước bật sẽ đánh nước gần nhất, không chờ hết giờ chuẩn bị.
        if phase != .over, battle == nil, let w = warMode.first(where: { alive.contains($0) }) {
            if phase == .prep {
                phase = .war
                gap = nextGap
                events.append(.war)
            }
            warWait -= dt
            if warWait <= 0 {
                warWait = Config.warModeGap
                startBattle(&events, attacker: w)
                return
            }
        }

        // Chiến tranh đã bật thì đánh ngay, không chờ hết giờ chuẩn bị.
        if phase == .prep, warOn {
            phase = .war
            gap = Config.warBattleGap
            events.append(.war)
        }

        if phase == .prep {
            if time >= Config.prepSeconds {
                phase = .war
                gap = nextGap
                events.append(.war)
            }
            return
        }

        if time >= Config.matchSeconds && timeScale == 1 {
            timeScale = Config.loseSpeedup
            events.append(.speedup(Config.loseSpeedup, .overtime))
        }

        if battle != nil {
            fightStep(dt, &events)
            return
        }

        gap -= dt
        if gap <= 0 { startBattle(&events) }
    }

    private func pick(_ list: [String]) -> String { list[Int(rand.next() * Double(list.count))] }

    private func startBattle(_ events: inout [FlowEvent], attacker forced: String? = nil) {
        // Máy tự chọn bên đánh trong các nước máy (người chơi tự quyết đi đánh bằng nút ⚔️).
        // Nước Goblin không đi chiếm nước khác (chỉ đi cướp phá bằng các toán quái).
        // Người chơi chọn Tự động thì cũng được máy cho đi đánh khi nước mạnh.
        // Chỉ đánh nhau khi công tắc Chiến tranh bật (hoặc người chơi chủ động đi đánh).
        guard warOn || botAggression || forced != nil else { gap = 30; return }
        let ais = rivals.filter { $0 != setup.viewer || stance($0) == .auto }
        guard !ais.isEmpty || forced != nil else { gap = 30; return }
        // Tự động: nước mạnh đi đánh chiếm, nước yếu ở nhà phòng thủ.
        let strong = ais.filter { posture($0) != .defend }
        let attackers = strong.isEmpty ? ais : strong
        var attacker = forced ?? pick(attackers)
        if forced == nil, botAggression, !attackers.isEmpty {
            // Nước hung hăng hơn thì hay ra quân hơn.
            let weights = attackers.map { max(0.05, traits[$0]?.aggression ?? 0.5) }
            var r = rand.next() * weights.reduce(0, +)
            for (c, w) in zip(attackers, weights) { r -= w; if r <= 0 { attacker = c; break } }
        }
        let others = alive.filter { $0 != attacker && !isFriendly(attacker, $0) }
        guard !others.isEmpty else { gap = 30; return }
        // Nước chủ động đánh thì đánh nước gần nhất.
        let chosen = attackTarget[attacker].flatMap { others.contains($0) || (colonyOf[$0].map { $0 != attacker && !isFriendly(attacker, $0) } ?? false) ? $0 : nil }
        // Máy tự đánh: nhắm nước yếu nhất (nhiều khi là nước đã bị đánh tơi tả).
        let weakest = others.min { (strength[$0] ?? 0) < (strength[$1] ?? 0) }
        var aiPick = rand.next() < 0.6 ? weakest : nil
        // Nước Goblin là kho báu: máy hay nhắm vào để lấy tài nguyên.
        if let g = setup.goblin, others.contains(g), rand.next() < 0.3 { aiPick = g }
        // Có nước đang xây Kỳ quan thì máy dồn đánh nước đó.
        if let w = wonderBuilder, w != attacker, others.contains(w) { aiPick = w }
        // Máy cũng nhắm thuộc địa của nước khác (nhất là thuộc địa của bạn, thường ít lính giữ) để chiếm qua chiếm lại.
        let wonderFocus = wonderBuilder.map { $0 != attacker && others.contains($0) } ?? false
        if forced == nil, chosen == nil, botAggression, !wonderFocus {
            let cands = colonies.filter { colonyOf[$0] != attacker && colonyOf[$0].map { !isFriendly(attacker, $0) } == true }
            let weights = (others + cands).map { c -> Double in
                let owner = colonyOf[c] ?? c
                var w = 1.0
                if owner == setup.viewer { w += 1.5 }
                if colonyOf[c] != nil { w += 0.8 + ((garrison[c]?.values.reduce(0, +) ?? 0) == 0 ? 1.0 : 0) }
                if c == weakest { w += 1 }
                if c == setup.goblin { w += 0.3 }
                return w
            }
            var r = rand.next() * weights.reduce(0, +)
            for (c, w) in zip(others + cands, weights) {
                r -= w
                if r <= 0 { aiPick = c; break }
            }
        }
        let defender = chosen ?? (forced != nil ? (others.min { travelTiles(attacker, $0) < travelTiles(attacker, $1) } ?? pick(others)) : (aiPick ?? pick(others)))
        // Nước máy bị đánh thì gọi lính đóng ở thuộc địa về giữ thủ đô.
        if defender != setup.viewer { for c in colonies where colonyOf[c] == defender { recallGarrison(c) } }
        let tiles = travelTiles(attacker, defender)
        let march = Double(tiles) / (Config.marchTilesPerSec * ((speeds[attacker] ?? 100) / 100)) + Config.arrivalSeconds
        // Cướp: người chơi chọn thế Cướp; máy đôi khi đi cướp nước có kho đầy.
        var kind = BattleKind.conquer
        if stance(attacker) == .raid { kind = .raid }
        // Nước mình đang bị đánh thì kéo quân về giữ nước, không đánh tiếp theo lệnh cũ.
        if defender == setup.viewer, stance(defender) == .attack || stance(defender) == .raid { setStance(defender, .patrol) }
        // Lệnh đánh một nhà mà nhà đó đã mất: bỏ lệnh, tránh đánh nhầm sang nhà khác.
        if let bid = attackBuilding[attacker], attackTarget[attacker] == defender,
           towns[defender]?.buildings.contains(where: { $0.id == bid && $0.kind != .castle && !$0.ruined }) != true {
            attackBuilding[attacker] = nil
        }
        // Chọn lính rồi chạm một nhà (không phải nhà chính) nước khác: chỉ đánh đúng nhà đó.
        var strikeId: Int?
        if kind == .conquer, let bid = attackBuilding[attacker], attackTarget[attacker] == defender,
           towns[defender]?.buildings.contains(where: { $0.id == bid && $0.kind != .castle && !$0.ruined }) == true {
            kind = .strike
            strikeId = bid
        }
        else if forced == nil, attacker != setup.viewer, (towns[defender]?.storedTotal.total ?? 0) > 500, rand.next() < 0.35 { kind = .raid }
        // Quân mang theo: các loại người chơi chọn (mọi lính loại đó), không chọn thì 100% lính mọi loại.
        let e = economy[attacker] ?? Economy()
        let share = (stance(attacker) == .attack || stance(attacker) == .raid) ? 1.0 : homeShare(attacker)
        var force: [SoldierType: Double] = [:]
        for t in SoldierType.allCases {
            let have = Double(e.count(t)) * share
            if let only = attackTypes[attacker] { force[t] = only.contains(t) ? have.rounded(.down) : 0 }
            // Tấn công/Cướp: kéo 100% lính (hoặc các loại đã chọn).
            else { force[t] = have.rounded(.down) }
        }
        let start = force.values.reduce(0, +)
        // Không có lính để đi đánh: thôi, đợi lượt sau.
        if start < 1 {
            gap = 30
            return
        }
        let dt = towns[defender] ?? Town()
        let isColony = colonyOf[defender] != nil
        let kMax = isColony ? 1 : Config.kingHP + Config.kingHPPerStar * Double(dt.kingStars)
        let cMax = Config.castleHP * Double(dt.castleLevel + 1) * (1 + Tech.wallHPPerLevel * Double(techLevel(defender, .walls)) + dt.wallHPFactor)
        var b = Battle(attacker: attacker, defender: defender, kind: kind, tiles: tiles, marchSeconds: march, fightSeconds: Config.fightSeconds,
                       elapsed: 0, force: force, forceStart: max(1, start), kingLeads: !kingOnTrip(attacker),
                       kingHP: isColony ? 0 : kMax, kingMax: kMax, castleHP: cMax, castleMax: cMax)
        b.defendStart = defendTroops(b)
        b.targetId = strikeId
        lossAcc[attacker] = [:]
        lossAcc[defender] = [:]
        battle = b
        events.append(.battle(b))
    }

    /// Tiên Tri bên thủ thôi miên lính đánh: mỗi `prophetEvery` giây một Tiên Tri biến một nhóm (số = cấp Tiên Tri)
    /// lính đánh thành lính bên thủ; mỗi con tốn một dân của bên thủ. Lính bị thôi miên rời kho bên đánh.
    @discardableResult
    private func mindControl(_ b: inout Battle, _ dt: Double) -> Int {
        guard economy[b.defender] != nil else { return 0 }
        let prophets = Double(homeArmy(b.defender)[.prophet] ?? 0)
        guard prophets > 0 else { b.mindTimer = nil; return 0 }
        var converted = 0
        var t = (b.mindTimer ?? 0) + dt * prophets / Config.prophetEvery
        let group = max(1, towns[b.defender]?.unitLevel(.prophet) ?? 1)
        while t >= 1 {
            t -= 1
            guard var e = economy[b.defender], var a = economy[b.attacker] else { break }
            var need = group
            for type in SoldierType.allCases.sorted(by: { (b.force[$0] ?? 0) > (b.force[$1] ?? 0) }) where need > 0 && type != .prophet {
                let have = min(Int((b.force[type] ?? 0).rounded(.down)), a.count(type))
                let k = min(need, have, e.workers)
                if k > 0 {
                    b.force[type] = (b.force[type] ?? 0) - Double(k)
                    a.add(type, -k)
                    e.add(type, k)
                    e.workers -= k
                    need -= k
                    converted += k
                }
            }
            economy[b.defender] = e
            economy[b.attacker] = a
        }
        b.mindTimer = t
        if converted > 0 {
            updateStrength(b.attacker)
            updateStrength(b.defender)
        }
        return converted
    }

    /// Tiên Tri bên đánh (đi trong đoàn quân) thôi miên lính thủ: mỗi `prophetEvery` giây một Tiên Tri biến một nhóm
    /// (số = cấp Tiên Tri) lính thủ đang ở nhà thành lính trong đoàn quân bên đánh; mỗi con tốn một dân của bên đánh.
    @discardableResult
    private func attackMindControl(_ b: inout Battle, _ dt: Double) -> Int {
        let prophets = (b.force[.prophet] ?? 0).rounded(.down)
        guard prophets > 0 else { b.attackMindTimer = nil; return 0 }
        var converted = 0
        var t = (b.attackMindTimer ?? 0) + dt * prophets / Config.prophetEvery
        let group = max(1, towns[b.attacker]?.unitLevel(.prophet) ?? 1)
        while t >= 1 {
            t -= 1
            guard var a = economy[b.attacker], var d = economy[b.defender] else { break }
            let home = homeArmy(b.defender)
            var need = group
            for type in SoldierType.allCases.sorted(by: { (home[$0] ?? 0) > (home[$1] ?? 0) }) where need > 0 && type != .prophet {
                let have = min(home[type] ?? 0, d.count(type))
                let k = min(need, have, a.workers)
                if k > 0 {
                    d.add(type, -k)
                    a.add(type, k)
                    a.workers -= k
                    b.force[type, default: 0] += Double(k)
                    need -= k
                    converted += k
                }
            }
            economy[b.attacker] = a
            economy[b.defender] = d
        }
        b.attackMindTimer = t
        if converted > 0 {
            updateStrength(b.attacker)
            updateStrength(b.defender)
        }
        return converted
    }

    /// Hệ số chết chậm nhờ Tu sĩ hồi máu (1 = không có Tu sĩ). Mỗi Tu sĩ +8%, tối đa gấp đôi.
    func healFactor(_ monks: Double) -> Double { 1 + min(1, max(0, monks) * Config.monkHealPerUnit) }

    /// Sức đánh một lính theo loại và cấp.
    private func unitPower(_ code: String, _ t: SoldierType) -> Double {
        let lv = towns[code]?.unitLevel(t) ?? 1
        // Pháp sư đánh diện rộng nên mạnh nhất; Tu sĩ không đánh (chỉ hồi máu, xem `healFactor`).
        let base: Double
        switch t {
        case .lancer: base = 1.2
        case .archer: base = 0.9
        case .mage: base = 1.6
        case .witch: base = 1.2
        case .monk, .prophet: base = 0.2
        case .warrior: base = 1.0
        }
        return base * (1 + Kingdom.starBonus * Double(lv - 1))
    }

    private func kingPower(_ code: String) -> Double { 2 + 0.5 * Double(towns[code]?.kingStars ?? 1) }

    /// Số lính bên thủ đang ở nhà.
    private func defendTroops(_ b: Battle) -> Double {
        Double(homeArmy(b.defender).values.reduce(0, +))
    }

    /// Sức đánh mỗi giây của hai bên (đơn vị: lính chuẩn).
    private func powers(_ b: Battle) -> (attack: Double, defend: Double) {
        var a = 0.0
        for (t, n) in b.force { a += n * unitPower(b.attacker, t) }
        if b.kingLeads { a += kingPower(b.attacker) + ringBonus(b.attacker) }
        var d = 0.0
        for (t, n) in homeArmy(b.defender) { d += Double(n) * unitPower(b.defender, t) }
        if posture(b.defender) == .defend { d *= 1.25 }
        if b.kingHP > 0 && !kingOnTrip(b.defender) { d += kingPower(b.defender) + ringBonus(b.defender) }
        // Tháp canh, tu viện, đồn gác, thành chính bắn ra.
        d += (towns[b.defender]?.bonusStrength ?? 0) / 25
        // Đồng minh của bên thủ gửi 1/4 lính giúp.
        for ally in allies(of: b.defender) where ally != b.attacker && !isFriendly(ally, b.attacker) {
            let he = economy[ally] ?? Economy()
            for t in SoldierType.allCases { d += Double(he.count(t)) / 4 * unitPower(ally, t) }
        }
        for (helper, target) in guards where target == b.defender && helper != b.attacker && alive.contains(helper) {
            let he = economy[helper] ?? Economy()
            for t in SoldierType.allCases { d += Double(he.count(t)) / 3 * unitPower(helper, t) }
        }
        return (a, d)
    }

    /// Trừ `amount` lính của một nước, chia theo tỉ lệ từng loại. Trả về số thực đã trừ theo loại.
    private func kill(_ code: String, _ amount: Double, from pool: [SoldierType: Double]) -> [SoldierType: Double] {
        let total = pool.values.reduce(0, +)
        guard total > 0, amount > 0 else { return [:] }
        var out: [SoldierType: Double] = [:]
        var acc = lossAcc[code] ?? [:]
        // Thuộc địa: lính chết trừ vào kho nước chủ và lính đóng ở đó.
        let realm = colonyOf[code] ?? code
        var e = economy[realm] ?? Economy()
        for (t, n) in pool where n > 0 {
            let d = min(n, amount * n / total)
            out[t] = d
            acc[t, default: 0] += d
            let whole = Int(acc[t]!)
            if whole > 0 {
                acc[t]! -= Double(whole)
                e.add(t, -whole)
                if colonyOf[code] != nil {
                    let left = max(0, (garrison[code]?[t] ?? 0) - whole)
                    garrison[code, default: [:]][t] = left
                }
            }
        }
        lossAcc[code] = acc
        economy[realm] = e
        updateStrength(realm)
        recordLoss(realm, out.values.reduce(0, +))
        return out
    }

    /// Một bước giao chiến.
    private func fightStep(_ dt: Double, _ events: inout [FlowEvent]) {
        guard var b = battle else { return }
        b.elapsed += dt
        if b.elapsed < b.marchSeconds {
            battle = b
            return
        }
        // Quá giờ: bên đánh mạnh dần lên (mỗi 5 phút game thêm 1 lần sức) để ván chắc chắn kết thúc.
        let boost = 1 + max(0, time - Config.matchSeconds) / 300
        var (pa, pd) = powers(b)
        // Khắc chế giữa các loại lính (Kỵ thương > Cung thủ > Kiếm sĩ > Kỵ thương).
        let defMix = homeArmy(b.defender).mapValues { Double($0) }
        pa *= SoldierType.counterMultiplier(b.force, vs: defMix)
        pd *= SoldierType.counterMultiplier(defMix, vs: b.force)
        // Công nghệ: rèn vũ khí (sức đánh), rèn giáp (bớt thiệt hại), tường thành (quân đánh yếu đi), canh gác (phe thủ bắn mạnh hơn).
        pa *= (1 + Tech.attackPerLevel * Double(techLevel(b.attacker, .forging))) * (1 - Tech.armorPerLevel * Double(techLevel(b.defender, .armoring)))
        pd *= (1 + Tech.attackPerLevel * Double(techLevel(b.defender, .forging))) * (1 - Tech.armorPerLevel * Double(techLevel(b.attacker, .armoring)))
        pa *= 1 - Tech.wallPerLevel * Double(techLevel(b.defender, .walls))
        pd *= 1 + Tech.watchPerLevel * Double(techLevel(b.defender, .watch))
        // Phù thuỷ đóng băng lính địch: mỗi Phù thuỷ băng tối đa `witchTargets` lính đối phương (sức đánh của phe bị băng giảm, tối đa 60%).
        let atkWitch = b.force[.witch] ?? 0
        let defHomeNow = homeArmy(b.defender)
        let defWitch = Double(defHomeNow[.witch] ?? 0)
        let atkCount = b.force.values.reduce(0, +)
        let defCount = Double(defHomeNow.values.reduce(0, +))
        pd *= 1 - min(0.6, atkWitch * Config.witchTargets / max(1, defCount))
        pa *= 1 - min(0.6, defWitch * Config.witchTargets / max(1, atkCount))
        // Bên thủ bắn hạ quân đánh.
        // Quá giờ thì bên thủ cũng hạ quân đánh chậm dần (chia cho `boost`): tháp, đồn không thể giữ ván mãi không hết.
        // Tu sĩ hồi máu: mỗi Tu sĩ làm quân bên mình chết chậm đi.
        let lost = kill(b.attacker, pd * Config.killRate * dt / boost / healFactor(b.force[.monk] ?? 0), from: b.force)
        for (t, n) in lost { b.force[t] = max(0, (b.force[t] ?? 0) - n) }
        let converted = mindControl(&b, dt)
        if converted > 0 { events.append(.mindControl(by: b.defender, at: b.defender, count: converted)) }
        let taken = attackMindControl(&b, dt)
        if taken > 0 { events.append(.mindControl(by: b.attacker, at: b.defender, count: taken)) }
        let home = homeArmy(b.defender)
        let defenders = Double(home.values.reduce(0, +))
        let defHeal = healFactor(Double(home[.monk] ?? 0))
        // Còn dưới nửa lính thủ thì coi như hết người giữ thành.
        let troopsLeft = defenders >= 1
        // Băng làm lính bị băng chết dần (cả hai phía).
        if atkWitch > 0 { _ = kill(b.defender, atkWitch * Config.witchChillRate * dt, from: home.mapValues { Double($0) }) }
        if defWitch > 0 { for (t, n) in kill(b.attacker, defWitch * Config.witchChillRate * dt, from: b.force) { b.force[t] = max(0, (b.force[t] ?? 0) - n) } }
        let hit = pa * Config.siegeDamage * dt * boost
        if b.kind == .raid {
            // Cướp: bỏ qua lính thủ, lao thẳng vào nhà kho đầy nhất.
            if case let .storage(id) = b.stage, towns[b.defender]?.buildings.contains(where: { $0.id == id && !$0.ruined }) == true {
                b.storeHP -= hit
                if b.storeHP <= 0 { raidStore(&b, id) }
            } else if let id = towns[b.defender]?.buildings.filter({ $0.kind == .storage && !$0.ruined })
                        .max(by: { (towns[b.defender]?.stored($0.id).total ?? 0) < (towns[b.defender]?.stored($1.id).total ?? 0) })?.id {
                let lv = towns[b.defender]?.buildings.first { $0.id == id }?.level ?? 1
                b.stage = .storage(id)
                b.storeMax = Config.storeHP * Double(lv)
                b.storeHP = b.storeMax
            } else {
                // Hết kho để cướp: mang chiến lợi phẩm về.
                b.stage = .done
            }
            // Lính thủ vẫn đánh trả trong lúc bị cướp.
            if troopsLeft { _ = kill(b.defender, pa * Config.killRate * dt * boost * 0.5 / defHeal, from: home.mapValues { Double($0) }) }
        } else if b.kind == .strike {
            // Đánh một nhà: lính thủ bên kia ra chặn ngay tại nhà được nhắm, rồi đánh sập đúng nhà đó (không cần hạ Vua).
            if troopsLeft {
                b.stage = .troops
                _ = kill(b.defender, pa * Config.killRate * dt * boost / defHeal, from: home.mapValues { Double($0) })
            } else if let id = b.targetId, let tb = towns[b.defender]?.buildings.first(where: { $0.id == id && !$0.ruined }) {
                if b.stage != .building(id) {
                    b.stage = .building(id)
                    b.storeMax = Config.buildingHP * Double(tb.level)
                    b.storeHP = b.storeMax
                }
                b.storeHP -= hit
                if b.storeHP <= 0 {
                    ruin(&b, id)
                    b.struck = tb.kind
                    b.stage = .done
                }
            } else {
                b.stage = .done
            }
        } else if troopsLeft {
            b.stage = .troops
            _ = kill(b.defender, pa * Config.killRate * dt * boost / defHeal, from: home.mapValues { Double($0) })
        } else if b.kingHP > 0 {
            b.stage = .king
            b.kingHP = max(0, b.kingHP - hit)
        } else {
            // Sập từng nhà một (mọi nhà trong menu xây dựng), thành chính đánh cuối cùng.
            // Sát thương dư khi một nhà sập chuyển sang nhà kế tiếp ngay trong bước này (không bỏ phí bước nào).
            var dmg = hit
            var guardSteps = 0
            while dmg > 0 && guardSteps < 500 {
                guardSteps += 1
                if case let .building(id) = b.stage, towns[b.defender]?.buildings.contains(where: { $0.id == id && !$0.ruined }) == true {
                    let d = min(dmg, max(0, b.storeHP))
                    b.storeHP -= d
                    dmg -= d
                    if b.storeHP <= 0 { ruin(&b, id) }
                } else if let id = nextRuin(b.defender) {
                    let lv = towns[b.defender]?.buildings.first { $0.id == id }?.level ?? 1
                    b.stage = .building(id)
                    b.storeMax = Config.buildingHP * Double(lv)
                    b.storeHP = b.storeMax
                } else {
                    b.stage = .castle
                    b.castleHP = max(0, b.castleHP - dmg)
                    dmg = 0
                }
            }
        }
        battle = b
        if b.kind == .conquer && b.kingHP <= 0 && b.castleHP <= 0 {
            endBattle(.conquered, &events)
        } else if b.kind == .raid && b.stage == .done {
            endBattle(b.loot.total > 0 ? .raided(b.loot) : .repelled, &events)
        } else if b.kind == .strike && b.stage == .done {
            endBattle(b.struck.map { .struck($0) } ?? .repelled, &events)
        } else if b.forceLeft < 0.5 || (b.kind != .conquer && b.elapsed - b.marchSeconds > b.fightSeconds) {
            // Đánh nước (không phải cướp) không hết giờ: quân đánh tiếp tới khi sập hết nhà và thành.
            // Hết hết quân thì mới lui; sức bên đánh tăng dần sau giờ nên ván vẫn kết thúc.
            endBattle(b.kind == .raid && b.loot.total > 0 ? .raided(b.loot) : .repelled, &events)
        }
    }

    /// Nhà kho bị đánh sập: bên đánh lấy toàn bộ tài nguyên trong kho.
    private func raidStore(_ b: inout Battle, _ id: Int) {
        guard var t = towns[b.defender], var e = economy[b.defender] else { return }
        t.reconcile(e)
        guard let loot = t.destroy(id) else { return }
        e.wood = max(0, e.wood - loot.wood)
        e.meat = max(0, e.meat - loot.meat)
        e.gold = max(0, e.gold - loot.gold)
        e.stone = max(0, e.stone - loot.stone)
        towns[b.defender] = t
        economy[b.defender] = e
        updateStrength(b.defender)
        b.loot = b.loot + loot
        b.stage = .march
    }

    /// Nhà đầu tiên (không phải thành chính, không thuộc các loại giữ lại khi thắng) còn đứng của nước `code`. nil = hết.
    /// Nhà bắn ra (tháp canh, đồn gác, tu viện) bị đánh sập trước, rồi tới các nhà khác theo thứ tự xây.
    private func nextRuin(_ code: String) -> Int? {
        let list = towns[code]?.buildings.filter { $0.kind != .castle && !$0.ruined && !Kingdom.keptOnWin.contains($0.kind) } ?? []
        // Đánh từ ngoài vào trong: nhà xa nhà chính nhất sập trước.
        if let far = buildingDistance {
            return list.max { far(code, $0.id) < far(code, $1.id) }?.id
        }
        let shooters: [BuildingKind] = [.tower, .fort, .monastery, .fortress]
        return (list.first { shooters.contains($0.kind) } ?? list.first)?.id
    }

    /// Nước đang bị công thành mà Vua đã chết: không xây, nâng cấp, luyện lính được nữa (tới khi trận kết thúc).
    public func underSiege(_ code: String) -> Bool {
        guard let b = battle, b.defender == code, b.kind == .conquer, b.fighting else { return false }
        return b.kingHP <= 0
    }

    /// Đánh sập một nhà: nhà kho mất hết tài nguyên trong kho (bên đánh không được gì); dân và quân luyện
    /// được cập nhật lại theo số nhà còn lại.
    private func ruin(_ b: inout Battle, _ id: Int) {
        guard var t = towns[b.defender], var e = economy[b.defender] else { return }
        t.reconcile(e)
        let lost = t.destroy(id) ?? Stock()
        e.wood = max(0, e.wood - lost.wood)
        e.meat = max(0, e.meat - lost.meat)
        e.gold = max(0, e.gold - lost.gold)
        e.stone = max(0, e.stone - lost.stone)
        e.houses = t.activeCount(.house)
        e.workers = min(e.workers, t.workerCap)
        towns[b.defender] = t
        economy[b.defender] = e
        updateStrength(b.defender)
        b.stage = .march
    }

    /// Sức hai bên trong trận: bên Tấn công mang 100% lính; bên thủ Phòng thủ mạnh hơn 25%,
    /// cộng 1/3 sức của các nước đang gửi lính sang bảo vệ (không tính bên đánh).
    public func battleStrength(_ b: Battle) -> (attack: Double, defend: Double) {
        let p = powers(b)
        return (p.attack * Kingdom.strengthPerSoldier, p.defend * Kingdom.strengthPerSoldier)
    }

    private func endBattle(_ result: BattleResult, _ events: inout [FlowEvent]) {
        guard let b = battle else { return }
        battle = nil
        gap = nextGap
        if case let .raided(loot) = result {
            // Chiến lợi phẩm mang về: bỏ vào kho bên đánh trước.
            grant(b.attacker, wood: loot.wood, meat: loot.meat, gold: loot.gold, stone: loot.stone)
            towns[b.attacker]?.deposit(loot)
        }
        recordBattle(b, result)
        events.append(.battleEnd(b, result))
        if b.kind == .strike {
            // Đánh xong một nhà (thắng hay thua): kéo quân về, thôi tấn công.
            attackBuilding[b.attacker] = nil
            if b.attacker == setup.viewer {
                attackTarget[b.attacker] = nil
                setStance(b.attacker, .patrol)
            }
        }
        guard result == .conquered else { return }
        let loser = b.defender
        if isGoblin(loser) {
            goblinFell(by: b.attacker, &events)
            return
        }
        if colonyOf[loser] != nil {
            // Chiếm thuộc địa: đổi chủ, lính đóng ở đó lui về nước chủ cũ.
            colonyOf[loser] = b.attacker
            colonyDefend.remove(loser)
            garrison[loser] = [:]
            attackTarget = attackTarget.filter { $0.value != loser }
            return
        }
        alive.removeAll { $0 == loser }
        if let le = economy[loser] {
            var we = economy[b.attacker] ?? Economy()
            we.wood += le.wood * Config.conquestLootShare
            we.meat += le.meat * Config.conquestLootShare
            we.gold += le.gold * Config.conquestLootShare
            we.stone += le.stone * Config.conquestLootShare
            we.workers += le.workers
            for t in SoldierType.allCases { we.add(t, le.count(t)) }
            economy[b.attacker] = we
            // Lính của nước thua đứng lại ở thuộc địa mới.
            var gl: [SoldierType: Int] = [:]
            for t in SoldierType.allCases { gl[t] = le.count(t) }
            garrison[loser] = gl
        }
        economy[loser]?.warriors = 0
        economy[loser]?.archers = 0
        economy[loser]?.lancers = 0
        economy[loser]?.monks = 0
        economy[loser]?.mages = 0
        economy[loser]?.witches = 0
        economy[loser]?.prophets = 0
        eliminated.append(loser)
        colonyOf[loser] = b.attacker
        // Thuộc địa của nước thua chuyển sang nước thắng.
        for c in colonies where colonyOf[c] == loser {
            colonyOf[c] = b.attacker
            garrison[c] = [:]
        }
        // Thuộc địa: thành chính cấp 1 + 2 nhà dân mới, mang theo mọi nhà đã sập (chủ sửa dần); bot của nước thuộc địa tự chơi.
        towns[loser] = (towns[loser] ?? Town()).asColony()
        economy[loser] = Economy()
        guards[loser] = nil
        for (k, v) in guards where v == loser { guards[k] = nil }
        attackTarget = attackTarget.filter { $0.value != loser }
        if attackTarget[b.attacker] == nil, stance(b.attacker) != .patrol, stance(b.attacker) != .auto, b.attacker == setup.viewer {
            // Chiếm xong nước được chọn: thôi tấn công, về Tuần tra.
            setStance(b.attacker, .patrol)
        }

        // Nước Goblin không tính: còn 1 nước thường là hết trận.
        if rivals.count == 1 {
            finish(rivals[0], &events)
            return
        }
        if loser == setup.viewer && timeScale == 1 {
            timeScale = Config.loseSpeedup
            events.append(.speedup(Config.loseSpeedup, .viewerLost))
        }
    }

    /// Nước Goblin bị đánh bại: bên thắng nhận rất nhiều tài nguyên; nước Goblin xây lại từ đầu, vẫn còn trong trận.
    private func goblinFell(by winner: String, _ events: inout [FlowEvent]) {
        guard let g = setup.goblin else { return }
        let reward = Stock(wood: Config.goblinRewardWood, meat: Config.goblinRewardMeat,
                           gold: Config.goblinRewardGold, stone: Config.goblinRewardStone)
        grant(winner, wood: reward.wood, meat: reward.meat, gold: reward.gold, stone: reward.stone)
        towns[winner]?.deposit(reward)
        goblinFalls += 1
        economy[g] = Economy()
        towns[g] = Town()
        growth[g] = Config.baseStrength
        workerTimer[g] = 0
        lossAcc[g] = [:]
        // Các toán quái đang đi cướp cũng tan.
        for band in bands { events.append(.goblinBandEnd(band)) }
        bands.removeAll()
        bandTimer = Config.goblinBandFirst
        attackTarget = attackTarget.filter { $0.value != g }
        if attackTarget[winner] == nil, stance(winner) != .patrol, stance(winner) != .auto, winner == setup.viewer { setStance(winner, .patrol) }
        updateStrength(g)
        events.append(.goblinFell(by: winner, reward: reward))
    }

    /// Toán quái Goblin: định kỳ kéo đi cướp phá một nước, đánh lính ở nhà nước đó.
    /// Mỗi lính quái giết được thì nước Goblin có thêm 1 quái.
    private func stepBands(_ dt: Double, _ events: inout [FlowEvent]) {
        guard let g = setup.goblin, alive.contains(g), phase != .over else { return }
        bandTimer -= dt
        if bandTimer <= 0 {
            bandTimer = Config.goblinBandEvery
            launchBand(g, &events)
        }
        var keep: [GoblinBand] = []
        for var band in bands {
            band.time += dt
            if alive.contains(band.target) {
                let home = homeArmy(band.target)
                let before = economy[band.target]?.soldiers ?? 0
                let lv = Double(towns[g]?.unitLevel(.warrior) ?? 1)
                let pa = band.count * Config.goblinPower * (1 + Kingdom.starBonus * (lv - 1))
                var pd = 0.0
                for (t, n) in home { pd += Double(n) * unitPower(band.target, t) }
                if posture(band.target) == .defend { pd *= 1.25 }
                pd += kingPower(band.target) + (towns[band.target]?.bonusStrength ?? 0) / 25
                _ = kill(band.target, pa * Config.killRate * dt, from: home.mapValues { Double($0) })
                let dead = max(0, before - (economy[band.target]?.soldiers ?? 0))
                if dead > 0 {
                    band.kills += dead
                    addSoldiers(g, .warrior, dead)
                }
                band.count = max(0, band.count - pd * Config.killRate * dt)
            }
            if band.count < 0.5 || band.time >= Config.goblinBandSeconds || !alive.contains(band.target) {
                // Quái còn sống rút về nước Goblin.
                let k = band.count / Double(max(1, band.start))
                for (t, n) in band.taken { addSoldiers(g, t, Int((Double(n) * k).rounded())) }
                events.append(.goblinBandEnd(band))
            } else {
                keep.append(band)
            }
        }
        bands = keep
    }

    /// Chế độ Ngẫu nhiên: tới giờ ngẫu nhiên thì Goblin cuồng nộ ở mọi nước, vài chục giây rồi hết.
    private func randomEventStep(_ dt: Double, _ events: inout [FlowEvent]) {
        guard randomEvents, phase != .over, time > Config.prepSeconds else { return }
        if eventTimer < 0 {
            let r = Config.eventFirst
            eventTimer = r.lowerBound + eventRand.next() * (r.upperBound - r.lowerBound)
        }
        guard var f = frenzy else {
            eventTimer -= dt
            if eventTimer <= 0 { startFrenzy(&events) }
            return
        }
        f.time += dt
        var active = false
        for code in alive where code != setup.goblin {
            let left = f.left[code] ?? 0
            if left < 0.5 { continue }
            active = true
            let home = homeArmy(code)
            let before = economy[code]?.soldiers ?? 0
            _ = kill(code, left * Config.goblinPower * Config.killRate * dt, from: home.mapValues { Double($0) })
            f.lost[code, default: 0] += max(0, before - (economy[code]?.soldiers ?? 0))
            var pd = kingPower(code) + (towns[code]?.bonusStrength ?? 0) / 25
            for (t, n) in home { pd += Double(n) * unitPower(code, t) }
            if posture(code) == .defend { pd *= 1.25 }
            let died = min(left, pd * Config.killRate * dt)
            f.left[code] = left - died
            // Mỗi quái bị hạ cho nước đó tài nguyên ngẫu nhiên 10 đến 100 (một loại).
            var acc = (lootAcc[code] ?? 0) + died
            while acc >= 1 {
                acc -= 1
                let amount = Double(Config.frenzyLoot.lowerBound + eventRand.int(Config.frenzyLoot.count))
                switch eventRand.int(4) {
                case 0: grant(code, wood: amount)
                case 1: grant(code, meat: amount)
                case 2: grant(code, gold: amount)
                default: grant(code, stone: amount)
                }
                f.slain[code, default: 0] += 1
                f.loot[code, default: 0] += amount
            }
            lootAcc[code] = acc
        }
        if !active || f.time >= Config.frenzySeconds {
            frenzy = nil
            lootAcc = [:]
            let g = Config.eventGap
            eventTimer = g.lowerBound + eventRand.next() * (g.upperBound - g.lowerBound)
            events.append(.frenzyEnd(f))
        } else {
            frenzy = f
        }
    }

    /// Bắt đầu ngay một đợt Goblin cuồng nộ với hệ số `mult` (bài thử, ảnh kiểm tra); nil thì bốc ngẫu nhiên.
    @discardableResult
    public func startFrenzy(mult: Int? = nil, _ events: inout [FlowEvent]) -> Frenzy? {
        guard frenzy == nil else { return nil }
        let m = mult ?? (Config.frenzyMult.lowerBound + eventRand.int(Config.frenzyMult.count))
        var left: [String: Double] = [:]
        for code in alive where code != setup.goblin { left[code] = Config.frenzyBase * Double(m) }
        let f = Frenzy(mult: m, left: left)
        frenzy = f
        frenzyCount += 1
        events.append(.frenzyStart(f))
        return f
    }

    /// Gửi ngay một toán quái sang `target` (ảnh kiểm tra trên CI). Trả về sự kiện để vẽ.
    public func sendGoblinBand(to target: String) -> [FlowEvent] {
        guard let g = setup.goblin else { return [] }
        var events: [FlowEvent] = []
        launchBand(g, &events, to: target)
        return events
    }

    private func launchBand(_ g: String, _ events: inout [FlowEvent], to forced: String? = nil) {
        let targets = forced.map { [$0] } ?? rivals.filter { c in !bands.contains { $0.target == c } }
        guard !targets.isEmpty, var e = economy[g] else { return }
        // Mang một nửa quái đang ở nhà (trừ quân đang đánh trận), tối đa `goblinBandMax`.
        let home = homeArmy(g)
        var want = min(Config.goblinBandMax, home.values.reduce(0, +) / 2)
        guard want >= 2 else { return }
        var taken: [SoldierType: Int] = [:]
        for t in [SoldierType.warrior, .lancer, .archer] where want > 0 {
            let n = min(want, home[t] ?? 0)
            taken[t] = n
            want -= n
            e.add(t, -n)
        }
        economy[g] = e
        updateStrength(g)
        bandId += 1
        let band = GoblinBand(id: bandId, target: pick(targets), count: Double(taken.values.reduce(0, +)), taken: taken)
        bands.append(band)
        events.append(.goblinBand(band))
    }

    func finish(_ winner: String, _ events: inout [FlowEvent]) {
        phase = .over
        self.winner = winner
        battle = nil
        events.append(.over(winner: winner, viewerWon: winner == setup.viewer))
    }
}

// MARK: - Lưu ván

/// Toàn bộ trạng thái một trận đang chạy, để lưu khi thoát app và chơi tiếp đúng chỗ đang dừng.
public struct MatchSnapshot: Codable, Sendable {
    public var setup: MatchSetup
    public var phase: Phase
    public var time: Double
    public var timeScale: Double
    public var alive: [String]
    public var strength: [String: Double]
    public var economy: [String: Economy]
    public var towns: [String: Town]
    public var battle: Battle?
    public var eliminated: [String]
    public var gap: Double
    public var growth: [String: Double]
    public var workerTimer: [String: Double]
    public var aiTimer: Double
    public var warMode: Set<String>
    public var warOn: Bool? = nil
    public var viewerAuto: Bool? = nil
    public var stances: [String: Stance]
    public var attackTarget: [String: String]
    public var guards: [String: String]
    public var attackTypes: [String: Set<SoldierType>]
    public var lossAcc: [String: [SoldierType: Double]]
    public var warWait: Double
    public var bands: [GoblinBand]
    public var bandTimer: Double
    public var bandId: Int
    public var goblinFalls: Int
    public var speeds: [String: Double]
    /// Trạng thái bộ số ngẫu nhiên, để sau khi mở lại các lượt đánh vẫn ra kết quả như đang chạy.
    public var rng: UInt32
    /// Nhà đang bị chọn để đánh (file lưu cũ không có).
    public var attackBuilding: [String: Int]? = nil
    /// Thuộc địa (file lưu cũ không có).
    public var colonyOf: [String: String]? = nil
    /// Lính đóng ở thuộc địa (file lưu cũ không có).
    public var garrison: [String: [SoldierType: Int]]? = nil
    public var treaties: [String: Treaty]? = nil
    public var tributes: [Tribute]? = nil
    public var scouted: [String: Intel]? = nil
    public var techs: [String: [Tech: Int]]? = nil
    public var diplomacyTimer: Double? = nil
    public var dipSeed: UInt32? = nil
    public var cooldown: [String: Double]? = nil
    public var stats: [String: NationStats]? = nil
    public var missionsDone: Set<String>? = nil
    public var wonder: [String: Double]? = nil
    public var kingTrip: KingTrip? = nil
    public var kingRest: Double? = nil
}

extension MatchFlow {
    /// Ảnh chụp trạng thái hiện tại (chỉ dùng khi trận đang chạy).
    public func snapshot() -> MatchSnapshot {
        var s = MatchSnapshot(setup: setup, phase: phase, time: time, timeScale: timeScale, alive: alive, strength: strength,
                      economy: economy, towns: towns, battle: battle, eliminated: eliminated, gap: gap, growth: growth,
                      workerTimer: workerTimer, aiTimer: aiTimer, warMode: warMode, warOn: warOn, viewerAuto: viewerAuto, stances: stances,
                      attackTarget: attackTarget, guards: guards, attackTypes: attackTypes, lossAcc: lossAcc,
                      warWait: warWait, bands: bands, bandTimer: bandTimer, bandId: bandId, goblinFalls: goblinFalls,
                      speeds: speeds, rng: rand.state)
        s.attackBuilding = attackBuilding
        s.colonyOf = colonyOf
        s.garrison = garrison
        s.treaties = treaties
        s.tributes = tributes
        s.scouted = scouted
        s.techs = techs
        s.diplomacyTimer = diplomacyTimer
        s.dipSeed = dipSeed
        s.cooldown = cooldown
        s.stats = stats
        s.missionsDone = missionsDone
        s.wonder = wonder
        s.kingTrip = kingTrip
        s.kingRest = kingRest
        return s
    }

    /// Dựng lại trận từ ảnh chụp đã lưu, chạy tiếp đúng chỗ đang dừng.
    public convenience init(restoring s: MatchSnapshot, travelTiles: @escaping (String, String) -> Int) {
        self.init(setup: s.setup, travelTiles: travelTiles, rand: Mulberry32(seed: s.rng))
        phase = s.phase
        time = s.time
        timeScale = s.timeScale
        alive = s.alive
        strength = s.strength
        economy = s.economy
        towns = s.towns
        battle = s.battle
        eliminated = s.eliminated
        gap = s.gap
        growth = s.growth
        workerTimer = s.workerTimer
        aiTimer = s.aiTimer
        warMode = s.warMode
        warOn = s.warOn ?? false
        viewerAuto = s.viewerAuto ?? false
        stances = s.stances
        attackTarget = s.attackTarget
        guards = s.guards
        attackTypes = s.attackTypes
        lossAcc = s.lossAcc
        warWait = s.warWait
        bands = s.bands
        bandTimer = s.bandTimer
        bandId = s.bandId
        goblinFalls = s.goblinFalls
        speeds = s.speeds
        attackBuilding = s.attackBuilding ?? [:]
        colonyOf = s.colonyOf ?? [:]
        garrison = s.garrison ?? [:]
        treaties = s.treaties ?? [:]
        tributes = s.tributes ?? []
        scouted = s.scouted ?? [:]
        techs = s.techs ?? [:]
        diplomacyTimer = s.diplomacyTimer ?? 0
        dipSeed = s.dipSeed ?? 12345
        cooldown = s.cooldown ?? [:]
        stats = s.stats ?? [:]
        kingTrip = s.kingTrip
        kingRest = s.kingRest ?? 0
        missionsDone = s.missionsDone ?? []
        wonder = s.wonder ?? [:]
    }
}


// MARK: - Vua đi xa và vòng vũ khí

public enum TripPhase: String, Codable, Sendable { case out, there, back }

/// Chuyến Vua hành quân sang một nước (cắm cờ trên bản đồ thế giới khi không chọn gì).
public struct KingTrip: Codable, Sendable, Equatable {
    public var from: String
    public var dest: String
    public var phase: TripPhase
    public var elapsed: Double
    public var travel: Double
    public var hp: Double
    public var maxHp: Double
    /// Tỉ lệ đường đã đi (0...1) của chặng đang đi.
    public var progress: Double { travel > 0 ? min(1, elapsed / travel) : 1 }
}

extension MatchFlow {
    public func kingOnTrip(_ code: String) -> Bool { code == setup.viewer && kingTrip != nil }

    /// Sức đánh thêm của vòng vũ khí (đơn vị lính chuẩn): tỉ lệ với diện tích vòng.
    func ringBonus(_ code: String) -> Double {
        guard code == setup.viewer, ringOn else { return 0 }
        let r = Config.ringRadius(stars: towns[code]?.kingStars ?? 1)
        return Config.ringPower * (r / Config.ringBaseRadius) * (r / Config.ringBaseRadius)
    }

    private func tripSeconds(_ a: String, _ b: String) -> Double {
        max(3, Double(travelTiles(a, b)) / Config.kingTripTilesPerSec)
    }

    /// Cắm cờ cho Vua trên bản đồ thế giới: Vua rời thủ đô hành quân tới nước `dest`. Trả về lời nhắn cho người chơi.
    @discardableResult
    public func sendKing(to dest: String) -> String {
        let me = setup.viewer
        guard phase != .over, alive.contains(me) else { return "👑 Nước bạn không còn" }
        if dest == me { return recallKing() }
        if let b = battle, b.attacker == me, b.kingLeads { return "👑 Vua đang dẫn quân đi đánh" }
        if let b = battle, b.defender == me { return "👑 Nước đang bị đánh, Vua phải ở lại giữ thành" }
        guard alive.contains(dest) || colonyOf[dest] != nil else { return "👑 Nước này không có trong ván hoặc đã bị diệt" }
        if var t = kingTrip {
            // Đang đi: đổi hướng sang nước khác.
            let from = t.phase == .out ? t.from : (t.phase == .there ? t.dest : me)
            if from == dest && t.phase == .there { return "👑 Vua đang ở đó rồi" }
            t.from = from
            t.dest = dest
            t.phase = .out
            t.elapsed = 0
            t.travel = tripSeconds(from, dest)
            kingTrip = t
            return "👑 Vua đổi hướng sang \(dest)"
        }
        if kingRest > 0 { return "👑 Vua đang dưỡng thương, còn \(Int(kingRest.rounded(.up))) giây" }
        let mx = Config.kingHP + Config.kingHPPerStar * Double(towns[me]?.kingStars ?? 1)
        kingTrip = KingTrip(from: me, dest: dest, phase: .out, elapsed: 0, travel: tripSeconds(me, dest), hp: mx, maxHp: mx)
        return "👑 Vua hành quân sang \(dest)"
    }

    /// Gọi Vua về thủ đô.
    @discardableResult
    public func recallKing() -> String {
        guard var t = kingTrip else { return "👑 Vua đang ở thủ đô" }
        let at = t.phase == .there ? t.dest : (t.phase == .out ? t.dest : setup.viewer)
        guard t.phase != .back else { return "👑 Vua đang trên đường về" }
        t.phase = .back
        t.elapsed = 0
        t.travel = tripSeconds(at, setup.viewer)
        kingTrip = t
        return "👑 Vua quay về thủ đô"
    }

    func kingTripStep(_ dt: Double, _ events: inout [FlowEvent]) {
        kingRest = max(0, kingRest - dt)
        guard var t = kingTrip else { return }
        let me = setup.viewer
        guard alive.contains(me), phase != .over else { kingTrip = nil; return }
        switch t.phase {
        case .out:
            t.elapsed += dt
            if t.elapsed >= t.travel {
                t.phase = .there
                t.elapsed = 0
                events.append(.diplomacy("👑 Vua đã tới nơi"))
            }
        case .back:
            t.elapsed += dt
            if t.elapsed >= t.travel {
                kingTrip = nil
                events.append(.diplomacy("👑 Vua đã về thủ đô"))
                return
            }
        case .there:
            let d = t.dest
            guard alive.contains(d), colonyOf[d] == nil, !isFriendly(me, d) else { break }
            // Một mình giao chiến với quân nước đó: Vua và vòng vũ khí hạ lính, lính đánh trả Vua.
            let army = homeArmy(d)
            let foes = Double(army.values.reduce(0, +))
            guard foes >= 1 else { break }
            var pd = 0.0
            for (ty, n) in army { pd += Double(n) * unitPower(d, ty) }
            pd += (towns[d]?.bonusStrength ?? 0) / 25
            let pa = kingPower(me) + ringBonus(me)
            _ = kill(d, pa * Config.killRate * dt / healFactor(Double(army[.monk] ?? 0)), from: army.mapValues { Double($0) })
            t.hp -= pd * Config.siegeDamage * Config.kingTripHurt * dt
            if t.hp <= t.maxHp * 0.2 {
                t.phase = .back
                t.elapsed = 0
                t.travel = tripSeconds(d, me)
                kingRest = Config.kingRestSeconds
                events.append(.diplomacy("👑 Vua bị thương nặng, rút về thủ đô"))
            }
        }
        kingTrip = t
    }
}


/// Tính cách một nước máy: sức mạnh (nhân sản lượng) và độ hung hăng (hay ra quân).
public struct BotTrait: Sendable, Equatable {
    public var power: Double
    public var aggression: Double
}
