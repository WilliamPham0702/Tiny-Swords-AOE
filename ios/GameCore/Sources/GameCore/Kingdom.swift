// Xây dựng và thăng cấp công trình của một nước.
//
// - Thành chính có 5 cấp, mỗi cấp mở một loại nhà: 1 Nhà dân + Doanh trại, 2 Trường bắn, 3 Tháp canh,
//   4 Tu viện, 5 Đồn gác. Cấp thành chỉ quyết định loại nhà nào xây được; nhà mới xây luôn cấp 1 và
//   nâng cấp riêng từng nhà (chạm vào nhà), không phụ thuộc cấp thành. Thành luôn to hơn mọi nhà khác.
// - Lính có 0 đến 3 sao theo cấp công trình ra lính lúc đó (lính ban đầu 0 sao); Vua có sao theo cấp thành.
// - Công trình khác có 3 cấp. Mỗi lần xây / nâng cấp tốn gỗ và thịt khác nhau.
// - Doanh trại ra Kiếm sĩ (từ cấp 2 xen thêm Kỵ thương), Trường bắn ra Cung thủ. Cấp càng cao ra lính càng nhanh.
// - Nhà dân: thêm chỗ cho thợ và lính. Tháp canh, Tu viện: cộng sức mạnh.

public struct Cost: Sendable, Equatable {
    public let wood: Int
    public let meat: Int
    public init(_ wood: Int, _ meat: Int) { self.wood = wood; self.meat = meat }
}

public enum BuildingKind: String, CaseIterable, Sendable {
    case castle, house, barracks, archery, tower, monastery, fort

    public var title: String {
        switch self {
        case .castle: return "Thành chính"
        case .house: return "Nhà dân"
        case .barracks: return "Doanh trại"
        case .archery: return "Trường bắn"
        case .tower: return "Tháp canh"
        case .monastery: return "Tu viện"
        case .fort: return "Đồn gác"
        }
    }

    /// Tác dụng, hiện trong bảng xây dựng.
    public var role: String {
        switch self {
        case .castle: return "Mở khóa công trình, thêm chỗ cho lính"
        case .house: return "Thêm thợ (gỗ, thịt) và chỗ cho lính"
        case .barracks: return "Ra Kiếm sĩ, từ cấp 2 thêm Kỵ thương"
        case .archery: return "Ra Cung thủ"
        case .tower: return "+\(Int(Kingdom.towerBonus)) sức mạnh mỗi cấp"
        case .monastery: return "+\(Int(Kingdom.monasteryBonus)) sức mạnh mỗi cấp"
        case .fort: return "+\(Int(Kingdom.fortBonus)) sức mạnh mỗi cấp"
        }
    }

    public var maxLevel: Int { self == .castle ? 5 : 3 }

    /// Cấp thành chính cần có để xây.
    public var unlockCastle: Int {
        switch self {
        case .archery: return 2
        case .tower: return 3
        case .monastery: return 4
        case .fort: return 5
        default: return 1
        }
    }

    /// Giá để lên `level` (level 1 = xây mới).
    public func cost(level: Int) -> Cost? {
        let table: [Cost]
        switch self {
        // Cân bằng cho ván 30 phút: phút 10 khoảng thành cấp 3, doanh trại và trường bắn cấp 2 (sức mạnh khoảng 55-60% mức tối đa);
        // phút 20 gần đủ hết. Giá tăng mạnh theo cấp để mỗi lần nâng cấp là một lựa chọn.
        case .castle: table = [Cost(0, 0), Cost(300, 200), Cost(600, 400), Cost(1000, 700), Cost(1500, 1000)]
        case .house: table = [Cost(100, 40), Cost(160, 80), Cost(240, 120)]
        case .barracks: table = [Cost(150, 100), Cost(300, 200), Cost(500, 350)]
        case .archery: table = [Cost(200, 120), Cost(350, 220), Cost(550, 380)]
        case .tower: table = [Cost(220, 120), Cost(380, 220), Cost(600, 350)]
        case .monastery: table = [Cost(280, 160), Cost(450, 280), Cost(700, 450)]
        case .fort: table = [Cost(400, 250), Cost(650, 400), Cost(950, 600)]
        }
        return level >= 1 && level <= table.count ? table[level - 1] : nil
    }

    /// Loại nhà mới mở khi thành chính lên `castleLevel`.
    public static func unlocked(at castleLevel: Int) -> [BuildingKind] {
        allCases.filter { $0 != .castle && $0.unlockCastle == castleLevel }
    }

    /// Công trình ra lính.
    public var trains: Bool { self == .barracks || self == .archery }
}

public enum Kingdom {
    /// Giây game giữa hai lính theo cấp công trình (chia cho hệ số Tốc độ).
    public static let spawnSeconds = [40.0, 26.0, 16.0]
    public static let towerBonus = 25.0
    public static let monasteryBonus = 20.0
    public static let fortBonus = 35.0
    /// Sức mạnh cộng thêm mỗi cấp thành chính trên cấp 1.
    public static let castleBonus = 20.0
    /// Sao tối đa của lính, Vua.
    public static let maxStars = 3
    /// Vua và thành chính: 5 sao (5 cấp).
    public static let kingMaxStars = 5
    /// Mỗi sao cộng thêm bấy nhiêu phần máu và sức đánh.
    public static let starBonus = 0.15
    public static let strengthPerSoldier = 12.0
    public static let maxSoldiers = 30
    /// Bên thắng giữ lại bấy nhiêu phần lính sau một lượt đánh.
    public static let survivors = 0.65
}

public struct Building: Sendable, Equatable, Identifiable {
    public let id: Int
    public let kind: BuildingKind
    public var level: Int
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
}

/// Công trình và lính của một nước.
public struct Town: Sendable, Equatable {
    public private(set) var buildings: [Building] = []
    private var nextId = 0
    /// Giây đã tích luỹ của từng công trình ra lính (theo id).
    var timers: [Int: Double] = [:]
    /// Số lính doanh trại đã ra (để xen Kỵ thương).
    var barracksMade = 0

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
        for l in 1...max(1, b.level) {
            if let c = b.kind.cost(level: l) {
                wood += c.wood
                meat += c.meat
            }
        }
        buildings.remove(at: i)
        timers[id] = nil
        e.wood += Double(wood)
        e.meat += Double(meat)
        return Cost(wood, meat)
    }

    mutating func raise(_ id: Int) {
        if let i = buildings.firstIndex(where: { $0.id == id }) { buildings[i].level += 1 }
    }

    public var castleLevel: Int { buildings.first { $0.kind == .castle }?.level ?? 1 }

    public func count(_ kind: BuildingKind) -> Int { buildings.filter { $0.kind == kind }.count }

    public func levels(_ kind: BuildingKind) -> Int { buildings.filter { $0.kind == kind }.reduce(0) { $0 + $1.level } }

    public func maxCount(_ kind: BuildingKind) -> Int {
        switch kind {
        case .house: return castleLevel + 2
        default: return 1
        }
    }

    /// Số lính tối đa.
    public var soldierCap: Int { min(Kingdom.maxSoldiers, 6 + 2 * castleLevel + 2 * levels(.house)) }

    /// Số thợ tối đa.
    public var workerCap: Int { min(Config.maxWorkers, levels(.house)) }

    /// Sức mạnh cộng thêm từ tháp canh, tu viện.
    public var bonusStrength: Double {
        Double(levels(.tower)) * Kingdom.towerBonus + Double(levels(.monastery)) * Kingdom.monasteryBonus + Double(levels(.fort)) * Kingdom.fortBonus
            + Double(castleLevel - 1) * Kingdom.castleBonus
    }

    /// Sao của lính `type` ra lúc này: cấp công trình ra loại lính đó (0 nếu chưa có), tối đa 3.
    public func stars(for type: SoldierType) -> Int {
        let kind: BuildingKind = type == .archer ? .archery : .barracks
        return min(Kingdom.maxStars, buildings.filter { $0.kind == kind }.map(\.level).max() ?? 0)
    }

    /// Sao của Vua theo cấp thành: 1 → 0 sao, 2 → 1, 3 → 2, 4 và 5 → 3.
    public var kingStars: Int { min(Kingdom.kingMaxStars, castleLevel) }

    /// Giây giữa hai lính của một công trình ra lính (chưa tính Tốc độ).
    public static func spawnInterval(_ level: Int) -> Double { Kingdom.spawnSeconds[max(0, min(Kingdom.spawnSeconds.count - 1, level - 1))] }

    /// Bảng xây dựng: công trình đang có trước (thành, rồi theo thứ tự xây), sau đó công trình mới xây được.
    public func offers(_ e: Economy, open: Bool = true) -> [BuildOffer] {
        var out: [BuildOffer] = []
        for b in buildings {
            let cost = b.kind.cost(level: b.level + 1)
            var block: BuildBlock?
            if !open { block = .closed }
            else if cost == nil { block = .maxed }
            else if !e.afford(cost!) { block = .resources }
            out.append(BuildOffer(action: .upgrade(b.id), kind: b.kind, level: b.level, cost: cost, block: block))
        }
        for k in BuildingKind.allCases where k != .castle && count(k) < maxCount(k) {
            let cost = k.cost(level: 1)!
            var block: BuildBlock?
            if !open { block = .closed }
            else if castleLevel < k.unlockCastle { block = .needCastle(k.unlockCastle) }
            else if !e.afford(cost) { block = .resources }
            out.append(BuildOffer(action: .build(k), kind: k, level: 0, cost: cost, block: block))
        }
        // Nhà dân đã đủ số lượng: cho biết lên cấp thành sẽ xây thêm được.
        if count(.house) >= maxCount(.house) && castleLevel < BuildingKind.castle.maxLevel {
            out.append(BuildOffer(action: .build(.house), kind: .house, level: 0, cost: BuildingKind.house.cost(level: 1), block: .limit))
        }
        return out
    }

    /// Thực hiện xây / nâng cấp nếu được. Trả về công trình sau khi đổi.
    @discardableResult
    mutating func perform(_ action: BuildAction, _ e: inout Economy) -> Building? {
        guard let offer = offers(e).first(where: { $0.action == action && $0.block == nil }), let cost = offer.cost else { return nil }
        e.wood -= Double(cost.wood)
        e.meat -= Double(cost.meat)
        switch action {
        case let .build(kind):
            add(kind)
            return buildings.last
        case let .upgrade(id):
            raise(id)
            return buildings.first { $0.id == id }
        }
    }

    /// Ra lính theo thời gian. `k` là hệ số Tốc độ.
    mutating func train(_ dt: Double, _ k: Double, _ e: inout Economy) {
        for b in buildings where b.kind.trains {
            let every = Town.spawnInterval(b.level)
            var t = (timers[b.id] ?? 0) + dt * k
            if t >= every {
                if e.soldiers < soldierCap {
                    t -= every
                    if b.kind == .archery {
                        e.archers += 1
                    } else {
                        barracksMade += 1
                        if b.level >= 2 && barracksMade % 3 == 0 { e.lancers += 1 } else { e.warriors += 1 }
                    }
                } else {
                    t = every
                }
            }
            timers[b.id] = t
        }
    }

    /// Máy tự xây: mua món đầu tiên đủ tiền theo thứ tự ưu tiên, nhưng chừa tiền để lên cấp thành.
    func aiChoice(_ e: Economy) -> BuildAction? {
        let list = offers(e)
        let castle = list.first { $0.kind == .castle }
        let reserve = castle?.cost.map { castle?.block == .maxed ? 0 : Double($0.wood) * 0.5 } ?? 0
        // Chưa có doanh trại thì xây ngay (đầu ván chưa có lính).
        if count(.barracks) == 0, let b = list.first(where: { $0.action == .build(.barracks) && $0.block == nil }) { return b.action }
        if let c = castle, c.block == nil { return c.action }
        let order: [BuildingKind] = [.barracks, .house, .archery, .tower, .monastery, .fort]
        let candidates = list.filter { $0.block == nil && $0.kind != .castle }
            .sorted { a, b in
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
    public func afford(_ c: Cost) -> Bool { wood >= Double(c.wood) && meat >= Double(c.meat) }
}
