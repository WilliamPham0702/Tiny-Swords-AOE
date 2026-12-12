// Xây dựng và thăng cấp công trình của một nước.
//
// - Thành chính có 5 cấp, mỗi cấp mở một loại nhà: 1 Nhà dân + Doanh trại, 2 Trường bắn, 3 Tháp canh,
//   4 Tu viện, 5 Đồn gác. Thành càng cao xây được càng nhiều nhà mỗi loại. Nhà mới xây luôn cấp 1 và
//   nâng cấp riêng từng nhà (chạm vào nhà). Thành luôn to hơn mọi nhà khác.
// - Lính mua theo số lượng ở nhà luyện, ra lần lượt; nhà cấp càng cao luyện càng nhanh. Lính mới luôn cấp 1;
//   nâng cấp theo loại lính (như nghiên cứu): mọi lính loại đó, cả lính luyện sau, cùng lên cấp. Vua có sao theo cấp thành.
// - Công trình khác có 3 cấp. Mỗi lần xây / nâng cấp tốn gỗ và thịt khác nhau.
// - Doanh trại luyện Kiếm sĩ (từ cấp 2 thêm Kỵ thương), Trường bắn luyện Cung thủ.
// - Nhà dân: thêm chỗ cho thợ và lính. Tháp canh, Tu viện: cộng sức mạnh.

public struct Cost: Sendable, Equatable {
    public let wood: Int
    public let meat: Int
    /// Vàng, đá: dùng để nâng cấp lính.
    public let gold: Int
    public let stone: Int
    public init(_ wood: Int, _ meat: Int, gold: Int = 0, stone: Int = 0) {
        self.wood = wood
        self.meat = meat
        self.gold = gold
        self.stone = stone
    }

    public func scaled(_ k: Double) -> Cost {
        Cost(Int(Double(wood) * k), Int(Double(meat) * k), gold: Int(Double(gold) * k), stone: Int(Double(stone) * k))
    }
}

public enum BuildingKind: String, CaseIterable, Sendable, Codable {
    case castle, house, storage, barracks, archery, tower, monastery, fort, wall, gate, fortress

    public var title: String {
        switch self {
        case .castle: return "Thành chính"
        case .house: return "Nhà dân"
        case .storage: return "Nhà kho"
        case .barracks: return "Doanh trại"
        case .archery: return "Trường bắn"
        case .tower: return "Tháp canh"
        case .monastery: return "Tu viện"
        case .fort: return "Đồn gác"
        case .wall: return "Bờ tường"
        case .gate: return "Cổng thành"
        case .fortress: return "Pháo đài"
        }
    }

    /// Tác dụng, hiện trong bảng xây dựng.
    public var role: String {
        switch self {
        case .castle: return "Mở khóa công trình, thêm chỗ cho lính"
        case .house: return "Thêm thợ (gỗ, thịt) và chỗ cho lính"
        case .storage: return "Chứa \(Kingdom.storePerLevel) tài nguyên mỗi cấp · dân bỏ vào kho trước, kho đầy mới vào nhà chính · kho bị phá thì mất hết"
        case .barracks: return "Luyện Kiếm sĩ, từ cấp 2 luyện thêm Kỵ thương"
        case .archery: return "Luyện Cung thủ"
        case .tower: return "+\(Int(Kingdom.towerBonus)) sức mạnh mỗi cấp"
        case .monastery: return "Luyện Tu sĩ (hồi máu), từ cấp 2 luyện thêm Pháp sư (lửa trời) và Phù thuỷ (băng) · +\(Int(Kingdom.monasteryBonus)) sức mạnh mỗi cấp"
        case .fort: return "+\(Int(Kingdom.fortBonus)) sức mạnh mỗi cấp"
        case .wall: return "Tường đá 1 ô, xây nhiều · +\(Int(Kingdom.wallBonus)) sức mạnh và +\(Int(Kingdom.wallHPPercent))% máu thành mỗi cấp"
        case .gate: return "Cổng thành 2 ô giữa tường · +\(Int(Kingdom.gateBonus)) sức mạnh mỗi cấp"
        case .fortress: return "Pháo đài 2x2 · +\(Int(Kingdom.fortressBonus)) sức mạnh mỗi cấp, bắn hạ quân địch"
        }
    }

    /// Thành chính 10 cấp (sao 6 đến 10 đổi màu), công trình khác 3 cấp.
    public var maxLevel: Int { self == .castle ? 10 : 3 }

    /// Cấp thành chính cần có để xây.
    public var unlockCastle: Int {
        switch self {
        case .archery: return 2
        case .tower: return 3
        case .monastery: return 4
        case .fort: return 5
        case .wall: return 2
        case .gate: return 3
        case .fortress: return 7
        default: return 1
        }
    }

    /// Giá để lên `level` (level 1 = xây mới).
    public func cost(level: Int) -> Cost? {
        let table: [Cost]
        switch self {
        // Cân bằng cho ván 30 phút: phút 10 khoảng thành cấp 3, doanh trại và trường bắn cấp 2 (sức mạnh khoảng 55-60% mức tối đa);
        // phút 20 gần đủ hết. Giá tăng mạnh theo cấp để mỗi lần nâng cấp là một lựa chọn.
        case .castle: table = [Cost(0, 0), Cost(300, 200), Cost(600, 400), Cost(1000, 700), Cost(1500, 1000),
                               Cost(2000, 1400, gold: 200, stone: 300), Cost(2600, 1800, gold: 300, stone: 450),
                               Cost(3300, 2300, gold: 450, stone: 600), Cost(4100, 2900, gold: 600, stone: 800),
                               Cost(5000, 3600, gold: 800, stone: 1000)]
        case .house: table = [Cost(100, 40), Cost(160, 80), Cost(240, 120)]
        case .storage: table = [Cost(120, 30), Cost(240, 90), Cost(400, 160)]
        case .barracks: table = [Cost(150, 100), Cost(300, 200), Cost(500, 350)]
        case .archery: table = [Cost(200, 120), Cost(350, 220), Cost(550, 380)]
        case .tower: table = [Cost(220, 120), Cost(380, 220), Cost(600, 350)]
        case .monastery: table = [Cost(280, 160), Cost(450, 280), Cost(700, 450)]
        case .fort: table = [Cost(400, 250), Cost(650, 400), Cost(950, 600)]
        case .wall: table = [Cost(30, 0, stone: 10), Cost(60, 0, stone: 25), Cost(110, 0, stone: 50)]
        case .gate: table = [Cost(250, 80, stone: 60), Cost(420, 140, stone: 120), Cost(650, 220, stone: 200)]
        case .fortress: table = [Cost(900, 500, gold: 100, stone: 250), Cost(1400, 800, gold: 200, stone: 450), Cost(2000, 1200, gold: 350, stone: 700)]
        }
        return level >= 1 && level <= table.count ? table[level - 1] : nil
    }

    /// Loại nhà mới mở khi thành chính lên `castleLevel`.
    public static func unlocked(at castleLevel: Int) -> [BuildingKind] {
        allCases.filter { $0 != .castle && $0.unlockCastle == castleLevel }
    }

    /// Công trình ra lính.
    public var trains: Bool { self == .barracks || self == .archery || self == .monastery }
}

extension SoldierType {
    public var title: String {
        switch self {
        case .warrior: return "Kiếm sĩ"
        case .archer: return "Cung thủ"
        case .lancer: return "Kỵ thương"
        case .monk: return "Tu sĩ"
        case .prophet: return "Tiên Tri"
        case .mage: return "Pháp sư"
        case .witch: return "Phù thuỷ"
        }
    }

    /// Giá luyện một lính.
    public var cost: Cost {
        switch self {
        case .warrior: return Cost(30, 40)
        case .archer: return Cost(45, 25)
        case .lancer: return Cost(55, 55)
        case .monk: return Cost(60, 80)
        case .prophet: return Cost(120, 120)
        case .mage: return Cost(90, 70)
        case .witch: return Cost(80, 90)
        }
    }

    /// Công trình luyện loại lính này.
    public var trainedAt: BuildingKind {
        switch self {
        case .archer: return .archery
        case .monk, .mage, .witch, .prophet: return .monastery
        default: return .barracks
        }
    }

    /// Số sao lâu đài tối thiểu để luyện được (Tiên Tri chỉ mở khi thành đạt 10 sao).
    public var needsCastleStars: Int { self == .prophet ? Kingdom.kingMaxStars : 1 }

    /// Cấp công trình cần có để luyện (Kỵ thương cần doanh trại cấp 2, Pháp sư cần tu viện cấp 2).
    public var needsBuildingLevel: Int { self == .lancer || self == .mage || self == .witch ? 2 : 1 }

    /// Giá nâng cả loại lính lên `level` (2 hoặc 3). Nâng một lần là mọi lính loại đó, cả lính luyện sau, đều lên cấp.
    /// Vàng và đá là phần chính: dân phải đi đào mỏ mới nâng được.
    public func upgradeCost(level: Int) -> Cost? {
        let table: [Cost]
        switch self {
        case .warrior: table = [Cost(80, 60, gold: 120, stone: 100), Cost(160, 120, gold: 300, stone: 240)]
        case .archer: table = [Cost(90, 60, gold: 130, stone: 90), Cost(180, 120, gold: 320, stone: 220)]
        case .lancer: table = [Cost(100, 80, gold: 160, stone: 130), Cost(200, 160, gold: 380, stone: 300)]
        case .monk: table = [Cost(100, 100, gold: 150, stone: 100), Cost(200, 200, gold: 350, stone: 250)]
        case .mage: table = [Cost(120, 100, gold: 200, stone: 150), Cost(240, 200, gold: 450, stone: 350)]
        case .witch: table = [Cost(110, 110, gold: 180, stone: 130), Cost(220, 220, gold: 380, stone: 280)]
        case .prophet: table = [Cost(130, 130, gold: 200, stone: 150), Cost(260, 260, gold: 420, stone: 320)]
        }
        return level >= 2 && level <= 3 ? table[level - 2] : nil
    }
}

public enum Kingdom {
    /// Giây game để luyện xong một lính theo cấp công trình (chia cho hệ số Tốc độ).
    /// Giây ra một lính theo cấp nhà luyện (user 22:25: giảm một nửa).
    public static let spawnSeconds = [6.0, 4.0, 2.5]
    /// Mua một lần tối đa bấy nhiêu lính.
    public static let maxBatch = 9999
    /// Các loại nhà KHÔNG bị đánh sập khi thắng 1 nước. Hiện để trống; Thành Trì (chưa làm) sẽ thêm vào đây.
    public static let keptOnWin: Set<BuildingKind> = [.wall, .gate]
    public static let towerBonus = 25.0
    public static let monasteryBonus = 20.0
    public static let fortBonus = 35.0
    /// Tường: mỗi cấp cộng ít sức mạnh nhưng xây được nhiều; tổng cộng thêm % máu thành chính (tối đa `wallHPCap`).
    public static let wallBonus = 2.0
    public static let wallHPPercent = 1.0
    public static let wallHPCap = 30.0
    public static let gateBonus = 20.0
    public static let fortressBonus = 60.0
    /// Sức mạnh cộng thêm mỗi cấp thành chính trên cấp 1.
    public static let castleBonus = 20.0
    /// Sao tối đa của lính, Vua.
    public static let maxStars = 3
    /// Vua và thành chính: 5 sao (5 cấp).
    public static let kingMaxStars = 10
    /// Mỗi sao cộng thêm bấy nhiêu phần máu và sức đánh.
    public static let starBonus = 0.15
    public static let strengthPerSoldier = 12.0
    public static let maxSoldiers = 30
    /// Bên thắng giữ lại bấy nhiêu phần lính sau một lượt đánh.
    public static let survivors = 0.65
    /// Sức chứa mỗi cấp nhà kho (tổng 4 loại tài nguyên).
    public static let storePerLevel = 2000
    /// Sửa nhà sập tốn bấy nhiêu phần tổng giá xây.
    public static let repairFraction = 0.5
}

/// Tài nguyên dạng số thực (kho chứa, chiến lợi phẩm).
public struct Stock: Sendable, Equatable, Codable {
    public var wood = 0.0
    public var meat = 0.0
    public var gold = 0.0
    public var stone = 0.0
    public init(wood: Double = 0, meat: Double = 0, gold: Double = 0, stone: Double = 0) {
        self.wood = wood
        self.meat = meat
        self.gold = gold
        self.stone = stone
    }
    public var total: Double { wood + meat + gold + stone }
    public static func + (a: Stock, b: Stock) -> Stock { Stock(wood: a.wood + b.wood, meat: a.meat + b.meat, gold: a.gold + b.gold, stone: a.stone + b.stone) }
    public static func - (a: Stock, b: Stock) -> Stock { Stock(wood: a.wood - b.wood, meat: a.meat - b.meat, gold: a.gold - b.gold, stone: a.stone - b.stone) }
}

public struct Building: Sendable, Equatable, Identifiable, Codable {
    public let id: Int
    public let kind: BuildingKind
    public var level: Int
    /// Nhà đã bị đánh sập: vẫn nằm đó (hình đổ nát), mất chức năng cho tới khi chủ sửa lại (tốn một phần giá).
    public var ruined = false

    enum CodingKeys: String, CodingKey { case id, kind, level, ruined }
}

extension Building {
    /// Đọc được cả file lưu cũ (chưa có nhà sập).
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        kind = try c.decode(BuildingKind.self, forKey: .kind)
        level = try c.decode(Int.self, forKey: .level)
        ruined = try c.decodeIfPresent(Bool.self, forKey: .ruined) ?? false
    }
}

public enum BuildAction: Sendable, Equatable, Hashable {
    case build(BuildingKind)
    case upgrade(Int)
}

public enum BuildBlock: Sendable, Equatable {
    case maxed
    /// Cần thành chính đạt cấp này.
    case needCastle(Int)
    /// Đã đủ số lượng (nhà dân: tối đa cấp thành + 2).
    case limit
    case resources
    /// Nước đã bị loại / hết trận.
    case closed
}

/// Một dòng trong bảng xây dựng: công trình đang có (nâng cấp) hoặc công trình mới (xây).
public struct BuildOffer: Sendable, Equatable {
    public let action: BuildAction
    public let kind: BuildingKind
    /// Cấp hiện tại (0 = chưa xây).
    public let level: Int
    /// Giá lên cấp kế tiếp (nil khi đã tối đa).
    public let cost: Cost?
    public let block: BuildBlock?
    /// Nhà đang sập: hành động `.upgrade(id)` là sửa nhà (giá là một phần giá xây), không lên cấp.
    public var ruined = false
}

/// Công trình và lính của một nước.
public struct Town: Sendable, Equatable, Codable {
    public private(set) var buildings: [Building] = []
    private var nextId = 0
    /// Giây đã tích luỹ của từng công trình ra lính (theo id).
    var timers: [Int: Double] = [:]
    /// Hàng chờ luyện lính của từng công trình.
    public private(set) var queues: [Int: [SoldierType]] = [:]
    /// Cấp từng loại lính (1 đến 3), cũng là số sao.
    public private(set) var unitLevels: [SoldierType: Int] = [:]
    /// Tài nguyên đang nằm trong từng nhà kho (theo id). Phần còn lại của Economy là ở nhà chính.
    public private(set) var stores: [Int: Stock] = [:]

    public init() {
        add(.castle)
        add(.house)
        add(.house)
    }

    mutating func add(_ kind: BuildingKind) {
        buildings.append(Building(id: nextId, kind: kind, level: 1))
        nextId += 1
    }

    /// Phá dỡ: trả lại tổng giá mọi cấp đã xây. Không phá thành chính.
    mutating func demolish(_ id: Int, _ e: inout Economy) -> Cost? {
        guard let i = buildings.firstIndex(where: { $0.id == id }), buildings[i].kind != .castle else { return nil }
        let b = buildings[i]
        var wood = 0, meat = 0
        // Dọn nhà sập: không hoàn tiền (đã mất).
        for l in 1...max(1, b.level) where !b.ruined {
            if let c = b.kind.cost(level: l) {
                wood += c.wood
                meat += c.meat
            }
        }
        buildings.remove(at: i)
        timers[id] = nil
        // Dỡ nhà kho: tài nguyên trong kho chuyển về nhà chính (tổng không đổi).
        stores[id] = nil
        // Lính đang chờ luyện ở nhà bị phá: hoàn tiền.
        for t in queues[id] ?? [] { e.gain(t.cost) }
        queues[id] = nil
        e.gain(Cost(wood, meat))
        return Cost(wood, meat)
    }

    /// Sức chứa một nhà kho.
    public func storeCapacity(_ id: Int) -> Double {
        guard let b = buildings.first(where: { $0.id == id && $0.kind == .storage && !$0.ruined }) else { return 0 }
        return Double(Kingdom.storePerLevel * b.level)
    }

    public func stored(_ id: Int) -> Stock { stores[id] ?? Stock() }

    /// Tổng tài nguyên trong các kho.
    public var storedTotal: Stock { stores.values.reduce(Stock(), +) }

    /// Dân mang tài nguyên về: bỏ vào nhà kho còn chỗ trước (kho xây trước nhận trước), kho đầy mới vào nhà chính.
    mutating func deposit(_ got: Stock) {
        var left = got
        for b in buildings where b.kind == .storage {
            var s = stored(b.id)
            var room = storeCapacity(b.id) - s.total
            guard room > 0.0001 else { continue }
            func take(_ v: inout Double, _ into: inout Double) {
                let n = min(v, room)
                v -= n
                into += n
                room -= n
            }
            take(&left.wood, &s.wood)
            take(&left.meat, &s.meat)
            take(&left.gold, &s.gold)
            take(&left.stone, &s.stone)
            stores[b.id] = s
            if left.total <= 0.0001 { break }
        }
    }

    /// Tiêu tài nguyên: lấy ở nhà chính trước; nhà chính hết mới rút từ kho (để tổng trong kho không vượt tổng đang có).
    mutating func reconcile(_ e: Economy) {
        var over = storedTotal - Stock(wood: e.wood, meat: e.meat, gold: e.gold, stone: e.stone)
        guard over.wood > 0.0001 || over.meat > 0.0001 || over.gold > 0.0001 || over.stone > 0.0001 else { return }
        for id in stores.keys.sorted(by: >) {
            var s = stores[id]!
            func cut(_ v: inout Double, _ o: inout Double) {
                guard o > 0 else { return }
                let n = min(v, o)
                v -= n
                o -= n
            }
            cut(&s.wood, &over.wood)
            cut(&s.meat, &over.meat)
            cut(&s.gold, &over.gold)
            cut(&s.stone, &over.stone)
            stores[id] = s
        }
    }

    /// Nhà kho bị đánh sập: mất nhà và toàn bộ tài nguyên trong kho. Trả về số tài nguyên bị cướp.
    mutating func destroy(_ id: Int) -> Stock? {
        guard let i = buildings.firstIndex(where: { $0.id == id }), buildings[i].kind != .castle, !buildings[i].ruined else { return nil }
        let loot = stored(id)
        // Nhà sập không biến mất: đổi sang trạng thái sập, mất chức năng (kho trống, hàng chờ luyện lính mất).
        buildings[i].ruined = true
        stores[id] = nil
        timers[id] = nil
        queues[id] = nil
        return loot
    }

    /// Giá sửa một nhà sập: một nửa tổng giá xây mọi cấp đã có.
    public func repairCost(_ id: Int) -> Cost? {
        guard let b = buildings.first(where: { $0.id == id }), b.ruined else { return nil }
        var wood = 0, meat = 0, gold = 0, stone = 0
        for l in 1...max(1, b.level) {
            if let c = b.kind.cost(level: l) {
                wood += c.wood; meat += c.meat; gold += c.gold; stone += c.stone
            }
        }
        return Cost(wood, meat, gold: gold, stone: stone).scaled(Kingdom.repairFraction)
    }

    /// Số nhà còn dùng được (không tính nhà sập) của một loại.
    public func activeCount(_ kind: BuildingKind) -> Int { buildings.filter { $0.kind == kind && !$0.ruined }.count }

    /// Số nhà đang sập.
    public var ruinedCount: Int { buildings.filter(\.ruined).count }

    /// Nước bị chiếm thành thuộc địa: mang theo mọi nhà đã sập (chủ mới sửa dần), thành chính dựng lại cấp 1,
    /// thêm 2 nhà dân mới để có dân làm việc như đầu ván. Kho, hàng chờ, cấp lính đặt lại.
    func asColony() -> Town {
        var t = self
        t.buildings = buildings.map { b in
            var n = b
            if b.kind == .castle { n.level = 1 } else { n.ruined = true }
            return n
        }
        t.timers = [:]
        t.queues = [:]
        t.stores = [:]
        t.unitLevels = [:]
        t.add(.house)
        t.add(.house)
        return t
    }

    mutating func raise(_ id: Int) {
        if let i = buildings.firstIndex(where: { $0.id == id }) { buildings[i].level += 1 }
    }

    public var castleLevel: Int { buildings.first { $0.kind == .castle }?.level ?? 1 }

    public func count(_ kind: BuildingKind) -> Int { buildings.filter { $0.kind == kind }.count }

    /// Tổng cấp các nhà còn dùng được (nhà sập không tính).
    public func levels(_ kind: BuildingKind) -> Int { buildings.filter { $0.kind == kind && !$0.ruined }.reduce(0) { $0 + $1.level } }

    public func maxCount(_ kind: BuildingKind) -> Int {
        switch kind {
        // Mỗi loại nhà xây được bằng số cấp thành. Nhà dân là ngoại lệ (cấp thành + 2) vì số dân làng dựa vào nhà dân
        // và đầu ván đã có sẵn 2 nhà.
        case .house: return castleLevel + 2
        case .castle: return 1
        case .wall: return castleLevel >= kind.unlockCastle ? 8 * castleLevel : 0
        case .gate, .fortress: return castleLevel >= kind.unlockCastle ? max(1, castleLevel / 3) : 0
        default: return castleLevel >= kind.unlockCastle ? castleLevel : 0
        }
    }

    /// Phần máu thành chính cộng thêm nhờ tường còn lành (tối đa `wallHPCap` %).
    public var wallHPFactor: Double { min(Kingdom.wallHPCap, Double(levels(.wall)) * Kingdom.wallHPPercent) / 100 }

    /// Số lính tối đa.
    /// Không giới hạn lính: có tiền là mua được.
    public var soldierCap: Int { 9999 }

    /// Số thợ tối đa.
    public var workerCap: Int { min(Config.maxWorkers, levels(.house)) }

    /// Sức mạnh cộng thêm từ tháp canh, tu viện.
    public var bonusStrength: Double {
        Double(levels(.tower)) * Kingdom.towerBonus + Double(levels(.monastery)) * Kingdom.monasteryBonus + Double(levels(.fort)) * Kingdom.fortBonus
            + Double(levels(.wall)) * Kingdom.wallBonus + Double(levels(.gate)) * Kingdom.gateBonus + Double(levels(.fortress)) * Kingdom.fortressBonus
            + Double(castleLevel - 1) * Kingdom.castleBonus
    }

    /// Cấp (= số sao) của loại lính: mọi lính mới luyện đều cấp 1, nâng cấp theo loại.
    public func unitLevel(_ type: SoldierType) -> Int { unitLevels[type] ?? 1 }

    public func stars(for type: SoldierType) -> Int { unitLevel(type) }

    /// Số lính đang chờ luyện.
    public var queued: Int { queues.values.reduce(0) { $0 + $1.count } }

    public func queued(_ type: SoldierType) -> Int { queues.values.reduce(0) { $0 + $1.filter { $0 == type }.count } }

    /// Công trình luyện được loại lính này (đủ cấp).
    public func trainers(_ type: SoldierType) -> [Building] {
        if kingStars < type.needsCastleStars { return [] }
        return buildings.filter { $0.kind == type.trainedAt && $0.level >= type.needsBuildingLevel && !$0.ruined }
    }

    /// Mua được tối đa bao nhiêu lính loại này lúc này (theo chỗ trống, tiền, tối đa một lần).
    public func maxTrain(_ type: SoldierType, _ e: Economy) -> Int {
        if trainers(type).isEmpty { return 0 }
        let c = type.cost
        // Thanh trượt chỉ tới đúng số lính đủ tiền mua.
        let money = min(c.wood > 0 ? Int(e.wood) / c.wood : Kingdom.maxBatch, c.meat > 0 ? Int(e.meat) / c.meat : Kingdom.maxBatch)
        return max(0, min(money, Kingdom.maxBatch))
    }

    /// Mua `count` lính loại `type`: trả tiền, chia vào hàng chờ của các công trình luyện (nhà ngắn hàng nhất trước).
    mutating func train(_ type: SoldierType, _ count: Int, _ e: inout Economy) -> Int {
        let n = min(count, maxTrain(type, e))
        guard n > 0 else { return 0 }
        for _ in 0..<n {
            guard let b = trainers(type).min(by: { (queues[$0.id]?.count ?? 0, -$0.level) < (queues[$1.id]?.count ?? 0, -$1.level) }) else { break }
            queues[b.id, default: []].append(type)
            e.pay(type.cost)
        }
        return n
    }

    /// Nâng cấp cả loại lính. Trả về cấp mới.
    mutating func research(_ type: SoldierType, _ e: inout Economy) -> Int? {
        let next = unitLevel(type) + 1
        guard count(type.trainedAt) > 0, let c = type.upgradeCost(level: next), e.afford(c) else { return nil }
        e.pay(c)
        unitLevels[type] = next
        return next
    }

    /// Sao của Vua theo cấp thành: 1 → 0 sao, 2 → 1, 3 → 2, 4 và 5 → 3.
    public var kingStars: Int { min(Kingdom.kingMaxStars, castleLevel) }

    /// Giây giữa hai lính của một công trình ra lính (chưa tính Tốc độ).
    public static func spawnInterval(_ level: Int) -> Double { Kingdom.spawnSeconds[max(0, min(Kingdom.spawnSeconds.count - 1, level - 1))] }

    /// Bảng xây dựng: công trình đang có trước (thành, rồi theo thứ tự xây), sau đó công trình mới xây được.
    public func offers(_ e: Economy, open: Bool = true) -> [BuildOffer] {
        var out: [BuildOffer] = []
        for b in buildings {
            // Nhà sập: hành động là sửa nhà, tốn một nửa giá xây.
            let cost = b.ruined ? repairCost(b.id) : b.kind.cost(level: b.level + 1)
            var block: BuildBlock?
            if !open { block = .closed }
            else if cost == nil { block = .maxed }
            else if !e.afford(cost!) { block = .resources }
            var o = BuildOffer(action: .upgrade(b.id), kind: b.kind, level: b.level, cost: cost, block: block)
            o.ruined = b.ruined
            out.append(o)
        }
        // Loại chưa mở vẫn hiện (khóa) để người chơi biết lên cấp thành sẽ có.
        for k in BuildingKind.allCases where k != .castle && count(k) < max(maxCount(k), castleLevel < k.unlockCastle ? 1 : 0) {
            let cost = k.cost(level: 1)!
            var block: BuildBlock?
            if !open { block = .closed }
            else if castleLevel < k.unlockCastle { block = .needCastle(k.unlockCastle) }
            else if !e.afford(cost) { block = .resources }
            out.append(BuildOffer(action: .build(k), kind: k, level: 0, cost: cost, block: block))
        }
        // Loại đã đủ số lượng: cho biết lên cấp thành sẽ xây thêm được.
        if castleLevel < BuildingKind.castle.maxLevel {
            for k in BuildingKind.allCases where k != .castle && count(k) > 0 && count(k) >= maxCount(k) {
                out.append(BuildOffer(action: .build(k), kind: k, level: 0, cost: k.cost(level: 1), block: .limit))
            }
        }
        return out
    }

    /// Thực hiện xây / nâng cấp nếu được. Trả về công trình sau khi đổi.
    @discardableResult
    mutating func perform(_ action: BuildAction, _ e: inout Economy) -> Building? {
        guard let offer = offers(e).first(where: { $0.action == action && $0.block == nil }), let cost = offer.cost else { return nil }
        e.pay(cost)
        switch action {
        case let .build(kind):
            add(kind)
            return buildings.last
        case let .upgrade(id):
            if let i = buildings.firstIndex(where: { $0.id == id }), buildings[i].ruined {
                // Sửa nhà sập: dựng lại đúng cấp cũ.
                buildings[i].ruined = false
            } else {
                raise(id)
            }
            return buildings.first { $0.id == id }
        }
    }

    /// Chia đều hàng chờ của từng loại lính giữa các nhà cùng loại (khi có nhà mới thì lính đang chờ ra từ mọi nhà).
    mutating func rebalanceQueues() {
        for type in SoldierType.allCases {
            let bs = trainers(type)
            guard bs.count > 1 else { continue }
            let lens = bs.map { queues[$0.id]?.filter { $0 == type }.count ?? 0 }
            guard let lo = lens.min(), let hi = lens.max(), hi - lo > 1 else { continue }
            var pending = 0
            for b in bs {
                let q = queues[b.id] ?? []
                pending += q.filter { $0 == type }.count
                queues[b.id] = q.filter { $0 != type }
            }
            for _ in 0..<pending {
                guard let b = bs.min(by: { (queues[$0.id]?.count ?? 0, -$0.level) < (queues[$1.id]?.count ?? 0, -$1.level) }) else { break }
                queues[b.id, default: []].append(type)
            }
        }
    }

    /// Luyện lính theo hàng chờ: mỗi công trình luyện lần lượt từng lính, cấp càng cao càng nhanh. `k` là hệ số Tốc độ.
    mutating func step(_ dt: Double, _ k: Double, _ e: inout Economy) {
        rebalanceQueues()
        for b in buildings where b.kind.trains && !b.ruined {
            guard let q = queues[b.id], let type = q.first else {
                timers[b.id] = 0
                continue
            }
            let every = Town.spawnInterval(b.level)
            var t = (timers[b.id] ?? 0) + dt * k
            if t >= every && e.soldiers < soldierCap {
                t -= every
                queues[b.id] = Array(q.dropFirst())
                e.add(type, 1)
            } else if t >= every {
                t = every
            }
            timers[b.id] = t
        }
    }

    /// Hàng chờ của một nhà luyện: số lính còn chờ ra và giây (game) tới lính kế tiếp. nil nếu nhà không luyện gì.
    public func trainingStatus(_ id: Int) -> (left: Int, next: Double, type: SoldierType)? {
        guard let b = buildings.first(where: { $0.id == id }), let q = queues[id], let type = q.first else { return nil }
        return (q.count, max(0, Town.spawnInterval(b.level) - (timers[id] ?? 0)), type)
    }

    /// Thời gian còn lại để luyện xong toàn bộ hàng chờ (giây game).
    public func queueSeconds(_ type: SoldierType? = nil) -> Double {
        var worst = 0.0
        for b in buildings where b.kind.trains && !b.ruined {
            let q = queues[b.id] ?? []
            if q.isEmpty { continue }
            if let type, !q.contains(type) { continue }
            worst = max(worst, Double(q.count) * Town.spawnInterval(b.level) - (timers[b.id] ?? 0))
        }
        return max(0, worst)
    }

    /// Máy tự luyện lính và nâng cấp lính khi dư tiền.
    func aiArmy(_ e: Economy, _ rand: () -> Double) -> (train: SoldierType?, research: SoldierType?) {
        let kinds = SoldierType.allCases.filter { !trainers($0).isEmpty }
        if let t = kinds.filter({ unitLevel($0) < 3 && (($0.upgradeCost(level: unitLevel($0) + 1).map { e.afford($0.scaled(1.3)) }) ?? false) }).first {
            return (nil, t)
        }
        // Quân vừa đủ theo cấp thành, chừa tiền cho xây dựng.
        if queued < 2, !kinds.isEmpty, e.soldiers + queued < 2 + 2 * castleLevel {
            let t = kinds[Int(rand() * Double(kinds.count)) % kinds.count]
            if maxTrain(t, e) > 0 && e.wood > Double(t.cost.wood) + 150 && e.meat > Double(t.cost.meat) + 80 { return (t, nil) }
        }
        return (nil, nil)
    }

    /// Máy tự xây: mua món đầu tiên đủ tiền theo thứ tự ưu tiên, nhưng chừa tiền để lên cấp thành.
    func aiChoice(_ e: Economy) -> BuildAction? {
        let list = offers(e)
        // Nhà sập sửa trước (rẻ hơn xây mới).
        if let r = list.first(where: { $0.ruined && $0.block == nil }) { return r.action }
        let castle = list.first { $0.kind == .castle }
        let reserve = castle?.cost.map { castle?.block == .maxed ? 0 : Double($0.wood) * 0.5 } ?? 0
        // Chưa có doanh trại thì xây ngay (đầu ván chưa có lính).
        if count(.barracks) == 0, let b = list.first(where: { $0.action == .build(.barracks) && $0.block == nil }) { return b.action }
        if let c = castle, c.block == nil { return c.action }
        let order: [BuildingKind] = [.barracks, .house, .storage, .archery, .tower, .monastery, .fort, .fortress, .gate, .wall]
        let candidates = list.filter { $0.block == nil && $0.kind != .castle && !($0.kind == .wall && $0.level == 0 && count(.wall) >= 4) }
            .sorted { a, b in
                // Mỗi loại nhà xây 1 cái trước (loại chưa có đứng đầu), rồi mới tới đủ số lượng.
                let ca = count(a.kind) > 0 ? 1 : 0, cb = count(b.kind) > 0 ? 1 : 0
                if ca != cb { return ca < cb }
                let ia = order.firstIndex(of: a.kind) ?? 9, ib = order.firstIndex(of: b.kind) ?? 9
                return (a.level, ia) < (b.level, ib)
            }
        for o in candidates {
            guard let cost = o.cost else { continue }
            if e.wood - Double(cost.wood) >= reserve { return o.action }
        }
        return nil
    }
}

extension Economy {
    public func afford(_ c: Cost) -> Bool {
        wood >= Double(c.wood) && meat >= Double(c.meat) && gold >= Double(c.gold) && stone >= Double(c.stone)
    }

    mutating func pay(_ c: Cost) {
        wood -= Double(c.wood)
        meat -= Double(c.meat)
        gold -= Double(c.gold)
        stone -= Double(c.stone)
    }

    mutating func gain(_ c: Cost) {
        wood += Double(c.wood)
        meat += Double(c.meat)
        gold += Double(c.gold)
        stone += Double(c.stone)
    }
}
