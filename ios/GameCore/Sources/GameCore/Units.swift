// Lính, quái, thú, Vua trên bản đồ riêng của một nước (port từ src/game/units.ts).
//
// - Lính tuần tra khắp lãnh thổ nước mình; thấy quái thì bật chế độ chiến đấu (PK), đuổi đánh
//   nhưng không quá xa thành; hết nguy hiểm thì về tuần tra.
// - Có chiến tranh (nước mình đang đánh hoặc bị đánh) thì tập hợp trước thành chính.
// - Quái (goblin) quanh trại, thấy lính thì đánh. Cừu chỉ đi lang thang.
// - Vua: một loại lính vẽ to gấp đôi, máu và sức mạnh bằng sức mạnh nước, đi quanh cổng thành
//   hoặc lên tường thành. Lính thường đi gần Vua thì theo hộ tống.
// Tọa độ tính theo ô (số thực), ô (c, r) có tâm ở (c + 0.5, r + 0.5).

import Foundation

public enum UnitKind: Sendable { case soldier, goblin, sheep, king, villager }
/// Tu sĩ (Monk): không đánh, hồi máu cho quân mình đứng gần. Tiên Tri (Prophet, hình Tu sĩ): không đánh, thôi miên lính đánh thành lính bên mình, mở khi thành 10 sao. Pháp sư (Mage): gọi lửa từ trời rơi xuống, gây sát thương diện rộng.
/// Phù thuỷ (Witch): gọi tuyết đóng băng quái trong vùng (không cho đi, không đánh); hết băng thì quái mất máu.
public enum SoldierType: String, CaseIterable, Sendable, Codable {
    case warrior = "Warrior", archer = "Archer", lancer = "Lancer", monk = "Monk", mage = "Mage", witch = "Witch", prophet = "Prophet"

    /// Ba loại lính gốc (Vua chỉ là một trong ba loại này).
    public static let basic: [SoldierType] = [.warrior, .archer, .lancer]
    /// Đánh từ xa (đứng hàng sau khi giao chiến).
    public var ranged: Bool { self == .archer || self == .mage || self == .monk || self == .witch || self == .prophet }
    /// Không đánh (Tu sĩ, Tiên Tri): đứng yên, không nhận lệnh tấn công.
    public var noFight: Bool { self == .monk || self == .prophet }
    /// Tên hình vẽ dùng chung: Tiên Tri dùng bộ hình Tu sĩ.
    public var artName: String { self == .prophet ? "Monk" : rawValue }
    /// Loại gọi phép từ xa (Pháp sư lửa, Phù thuỷ băng).
    public var caster: Bool { self == .mage || self == .witch }
}

extension SoldierType {
    /// Hệ số nhận sát thương (nhỏ hơn = trâu hơn). Phòng thủ giảm dần: kiếm sĩ > kỵ thương > cung > pháp sư > phù thuỷ > tu sĩ.
    public var armor: Double {
        switch self {
        case .warrior: return 0.7
        case .lancer: return 0.8
        case .archer: return 0.9
        case .mage: return 1.0
        case .witch: return 1.1
        case .monk, .prophet: return 1.2
        }
    }

    /// Hệ số gây sát thương. Giảm dần: cung thủ > pháp sư > kỵ thương > phù thuỷ > kiếm sĩ > tu sĩ.
    public var power: Double {
        switch self {
        case .archer: return 1.25
        case .mage: return 1.15
        case .lancer: return 1.1
        case .witch: return 1.0
        case .warrior: return 0.95
        case .monk, .prophet: return 0.85
        }
    }
}

extension SoldierType {
    /// Vòng khắc chế: Kỵ thương > Cung thủ > Kiếm sĩ > Kỵ thương (bên khắc +30% sức đánh, bên bị khắc -20%). Các loại khác trung tính.
    public static let counterBonus = 1.3
    public static let counterPenalty = 0.8

    /// Loại bị loại này khắc.
    public var beats: SoldierType? {
        switch self {
        case .lancer: return .archer
        case .archer: return .warrior
        case .warrior: return .lancer
        default: return nil
        }
    }

    /// Hệ số sức đánh của loại này khi đối đầu loại `other`.
    public func counterFactor(vs other: SoldierType) -> Double {
        if beats == other { return SoldierType.counterBonus }
        if other.beats == self { return SoldierType.counterPenalty }
        return 1
    }

    /// Hệ số khắc chế trung bình của đội `mine` khi đánh đội `theirs` (theo tỉ lệ số lính từng loại; không có lính thì 1).
    public static func counterMultiplier(_ mine: [SoldierType: Double], vs theirs: [SoldierType: Double]) -> Double {
        let m = mine.values.reduce(0, +), t = theirs.values.reduce(0, +)
        guard m > 0, t > 0 else { return 1 }
        var f = 0.0
        for (a, na) in mine where na > 0 {
            for (b, nb) in theirs where nb > 0 { f += (na / m) * (nb / t) * a.counterFactor(vs: b) }
        }
        return f
    }
}

/// Phép vừa thi triển trên bản đồ riêng (để vẽ): hồi máu ở chỗ `pos`, hoặc lửa từ trời rơi xuống `pos`.
public struct Spell: Sendable {
    public let pos: Pt
    public let heal: Bool
    /// Bán kính vùng ảnh hưởng (ô).
    public let radius: Double
    /// Tuyết (băng) thay vì lửa.
    public var frost = false
}
public enum UnitState: Sendable { case patrol, rest, fight, gather, escort, dead }

public struct Pt: Sendable, Equatable {
    public var x: Double
    public var y: Double
    public init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
}

func dist(_ a: Pt, _ b: Pt) -> Double { hypot(a.x - b.x, a.y - b.y) }
func cell(_ v: Double) -> Int { Int(floor(v)) }

public final class SimUnit {
    public let id: Int
    public let kind: UnitKind
    public let type: SoldierType?
    public var x: Double
    public var y: Double
    public var hp: Double
    public var maxHp: Double
    public var state: UnitState = .rest
    /// Chế độ chiến đấu: đang đánh, được đi ra khỏi lãnh thổ.
    public var pk = false
    public var target: Int?
    public var path: [Pt] = []
    public var wait = 0.0
    public var cooldown = 0.0
    /// Giây còn lại của động tác đánh (để vẽ).
    public var swing = 0.0
    /// Còn bao nhiêu giây bị đóng băng (đứng yên, không làm gì).
    public var frozen = 0.0
    public var caster: Bool { type == .mage || type == .witch }
    public var faceLeft = false
    public var moving = false
    public var home: Pt
    public var escortCd = 0.0
    /// Cận vệ đang bước theo Vua (để không giật khi gần tới chỗ).
    public var escortMoving = false
    /// Số đòn đã đánh (để xen kẽ hai kiểu chém của Kiếm sĩ).
    public var hits = 0
    /// Vua đang đứng trên tường thành (vẽ đè lên thành).
    public var onWall = false
    /// Chỗ cố định trong đội canh Vua (khi đang ở trạng thái `.escort`).
    public var escortSlot = 0
    /// Lính đang rời nước đi đánh: đi bộ tới mép bản đồ `leaving` rồi biến mất (không tính là lính ở nhà).
    public var leaving: Pt?
    /// Đã ra khỏi bản đồ, gỡ khỏi mô phỏng cuối bước.
    var gone = false
    /// Điểm người chơi ra lệnh đi tới (nil = tự do: tuần tra, hộ tống, tập hợp).
    public var order: Pt?
    /// Sao (cấp) 1 đến 3 với lính, 1 đến 5 với Vua: mỗi sao trên 1 thêm máu và sức đánh.
    public var stars = 1
    /// Giây kể từ lần đánh / bị đánh gần nhất (đủ lâu thì hồi máu).
    public var calm = 99.0
    /// Quãng đường lao tới mục tiêu (Kỵ thương lao đủ xa thì cú đâm đầu mạnh gấp đôi).
    public var charge = 0.0
    /// Giây còn lại của động tác mừng thắng (nhảy lên) sau khi hạ quái.
    public var cheer = 0.0
    /// Giây còn lại của dáng "bị thôi miên" (lính vừa bị Tiên Tri kéo sang phe này): vẽ tím, có 🌀 trên đầu.
    public var charmed = 0.0
    /// Dân làng: việc đang làm; món đang mang về thành (lính mang thịt quái cũng dùng `.hunt`).
    public var job: Job?
    public var carry: Job?
    /// Đang ở trong nhà (vào thành nộp đồ, hoặc vào nhà dân hồi máu): không vẽ.
    public var inside = false
    /// Giây còn lại của lần làm việc (chặt, cuốc, cắt): > 0 là đang làm.
    public var working = 0.0
    /// Chỗ làm việc đang giữ (cây, mỏ): dân chọn một chỗ gần nhất rồi làm tới khi đổi việc.
    public var site: Pt?
    /// Chỗ đang đi tới (để không tính lại đường mỗi khung).
    public var goal: Pt?
    /// Quái của nước Goblin sang cướp phá: đi khắp nước, đánh ai gặp; chết là mất hẳn (không hồi sinh).
    public var raider = false
    /// Hệ số sức mạnh (Goblin cuồng nộ nhân máu và sức đánh).
    public var might = 1.0

    init(id: Int, kind: UnitKind, type: SoldierType?, x: Double, y: Double, hp: Double, wait: Double) {
        self.id = id
        self.kind = kind
        self.type = type
        self.x = x
        self.y = y
        self.hp = hp
        maxHp = hp
        self.wait = wait
        home = Pt(x, y)
    }

    public var pos: Pt { Pt(x, y) }
}

public struct SimGrid {
    public let cols: Int
    public let rows: Int
    /// Đi được từ ô này sang ô kề.
    public let step: (Int, Int, Int, Int) -> Bool
    /// Ô thuộc lãnh thổ nước mình.
    public let own: (Int, Int) -> Bool

    public init(cols: Int, rows: Int, step: @escaping (Int, Int, Int, Int) -> Bool, own: @escaping (Int, Int) -> Bool) {
        self.cols = cols
        self.rows = rows
        self.step = step
        self.own = own
    }
}

/// Chế độ của một loại lính (người chơi chọn cho cả loại).
public enum UnitMode: String, CaseIterable, Sendable {
    /// Chiến đấu: thấy xa, đuổi xa, rảnh là đi săn quái khắp lãnh thổ.
    case fight
    /// Bảo vệ Vua: đi vòng quanh Vua canh gác, chỉ đánh quái lại gần Vua.
    case guardKing
    /// Tuần tra: đi dạo trong lãnh thổ, chỉ đánh quái lọt vào tầm mắt.
    case patrol

    public var title: String {
        switch self {
        case .fight: return "Chiến đấu"
        case .guardKing: return "Bảo vệ Vua"
        case .patrol: return "Tuần tra"
        }
    }
}

/// Thông số (đơn vị ô, giây).
/// Cá tính từng loại lính: tầm nhìn, đuổi xa bao nhiêu, chạy nhanh bao nhiêu, hay đi săn quái cỡ nào.
public struct Temper: Sendable {
    public let sight: Double
    public let leash: Double
    public let chase: Double
    /// Khả năng tự đi săn quái mỗi lần rảnh (0..1).
    public let hunt: Double

    public static func of(_ t: SoldierType?) -> Temper {
        switch t {
        // Kiếm sĩ: máu chiến, hay chém chí mạng.
        case .warrior?: return Temper(sight: 5, leash: 11, chase: 2.0, hunt: 0.35)
        // Kỵ thương: hiếu thắng, thấy xa, lao nhanh, cú đâm đầu mạnh gấp đôi.
        case .lancer?: return Temper(sight: 6.5, leash: 13, chase: 2.6, hunt: 0.5)
        // Cung thủ: bắn từ xa, lùi lại khi bị áp sát.
        default: return Temper(sight: 5.5, leash: 10, chase: 1.7, hunt: 0.2)
        }
    }
}

public enum SIM {
    public static let soldierSpeed = 1.3
    /// Vòng vũ khí của Vua: nhịp đánh (giây), hệ số sát thương, độ đẩy lùi (ô).
    public static let ringEvery = 0.4
    public static let ringDamage = 1.2
    public static let ringKnock = 0.9
    public static let chaseSpeed = 1.8
    public static let goblinSpeed = 1.1
    public static let sheepSpeed = 0.45
    public static let sight = 3.5
    public static let goblinSight = 2.5
    public static let reach = 0.75
    public static let archerReach = 2.6
    public static let leash = 9.0
    public static let goblinLeash = 5.0
    public static let soldierHp = 100.0
    public static let goblinHp = 60.0
    public static let soldierHit = 12.0
    public static let goblinHit = 9.0
    public static let hitEvery = 0.9
    public static let regen = 4.0
    /// Hết đánh nhau bấy nhiêu giây thì bắt đầu hồi máu; mỗi giây hồi bấy nhiêu phần máu tối đa.
    public static let calmAfter = 2.0
    public static let regenFrac = 0.08
    public static let critChance = 0.2
    public static let soldierRespawn = 15.0
    public static let goblinRespawn = 25.0
    public static let kingSpeed = 0.7
    public static let kingHpPerStrength = 10.0
    public static let kingHitPerStrength = 0.3
    public static let kingRoam = 3.0
    public static let kingSight = 3.0
    public static let escortRange = 2.5
    /// Dân làng.
    public static let villagerHp = 60.0
    public static let villagerHit = 6.0
    public static let villagerSpeed = 1.2
    public static let workSeconds = 3.5
    /// Trong nhà dân mỗi giây hồi bấy nhiêu phần máu.
    public static let houseHeal = 0.25
    /// Vòng hào quang: Vua Cung thủ hồi máu (phần máu mỗi giây), Vua Kiếm sĩ tăng sát thương, Vua Kỵ thương tăng tốc.
    public static let auraHeal = 0.06
    public static let auraDamage = 1.3
    public static let auraSpeed = 1.3
    public static let escortMax = 6
    public static let escortFor = 25.0
    public static let escortCooldown = 20.0
    /// Tu sĩ: mỗi `monkEvery` giây hồi `monkHeal` phần máu tối đa cho mọi quân mình trong bán kính `monkRange` ô.
    public static let monkHeal = 0.22
    public static let monkEvery = 1.8
    public static let monkRange = 2.6
    public static let monkSight = 4.5
    /// Pháp sư: đứng xa `mageReach` ô, mỗi `mageEvery` giây gọi lửa rơi xuống, trúng mọi quái trong bán kính `mageSplash` ô.
    public static let mageReach = 3.2
    public static let mageEvery = 2.4
    public static let mageSplash = 1.6
    public static let mageHit = 1.1
    /// Phù thuỷ: đứng xa `witchReach` ô, mỗi `witchEvery` giây gọi tuyết trong bán kính `witchRadius` ô,
    /// quái trong vùng bị đóng băng `witchFreeze` giây (không đi, không đánh). Hết băng thì mất `witchChill` phần máu tối đa.
    public static let witchReach = 3.2
    public static let witchEvery = 3.0
    public static let witchRadius = 1.8
    public static let witchFreeze = 4.0
    public static let witchChill = 0.3
}

public final class LocalSim {
    public private(set) var units: [SimUnit] = []
    /// Tổng số quái lính đã hạ.
    public private(set) var kills = 0
    /// Ô thành chính (đổi được khi người chơi dời thành).
    public private(set) var castle: (col: Int, row: Int)
    private var nextId = 1
    private var ownCells: [(c: Int, r: Int)] = []
    private let grid: SimGrid
    private let rand: Mulberry32
    /// Tuyến duyệt binh: vòng qua cả nước, các điểm cách nhau 0,25 ô. Rỗng thì tuần tra kiểu cũ.
    private var paradeRoute: [Pt] = []
    /// Quãng đường mà đoàn duyệt binh đã đi (ô).
    private var paradeT = 0.0

    public init(grid: SimGrid, castle: (col: Int, row: Int), rand: Mulberry32) {
        self.grid = grid
        self.castle = castle
        self.rand = rand
        for r in 0..<grid.rows { for c in 0..<grid.cols where grid.own(c, r) { ownCells.append((c, r)) } }
        paradeRoute = buildParadeRoute()
    }

    /// Tuyến duyệt binh: nối 8 điểm xa nhất của đất nước theo 8 hướng từ thành bằng đường trong nước.
    /// Không đủ đường thì rỗng: lính tuần tra kiểu cũ.
    private func buildParadeRoute() -> [Pt] {
        let cx = Double(castle.col) + 0.5, cy = Double(castle.row) + 0.5
        var wps: [(c: Int, r: Int)] = []
        for k in 0..<8 {
            let a = Double(k) / 8 * 2 * Double.pi
            var last: (c: Int, r: Int)? = nil
            var rad = 1.0
            while rad <= 12 {
                let c = cell(cx + rad * cos(a)), r = cell(cy + rad * sin(a))
                guard c >= 0, r >= 0, c < grid.cols, r < grid.rows, grid.own(c, r) else { break }
                last = (c, r)
                rad += 0.5
            }
            if let l = last, hypot(Double(l.c) - cx, Double(l.r) - cy) >= 3 { wps.append(l) }
        }
        guard wps.count >= 3 else { return [] }
        var corners: [Pt] = []
        for i in 0..<wps.count {
            let a = wps[i], b = wps[(i + 1) % wps.count]
            let seg = findPath(from: Pt(Double(a.c) + 0.5, Double(a.r) + 0.5), to: b)
            guard !seg.isEmpty else { return [] }
            corners += seg
        }
        // Rải đều điểm: mỗi 0,25 ô một điểm, để hàng duyệt binh giữ khoảng cách.
        var pts: [Pt] = []
        for i in 0..<corners.count {
            let p = corners[i], q = corners[(i + 1) % corners.count]
            let steps = max(1, Int(hypot(q.x - p.x, q.y - p.y) / 0.25))
            for s in 0..<steps {
                let t = Double(s) / Double(steps)
                pts.append(Pt(p.x + (q.x - p.x) * t, p.y + (q.y - p.y) * t))
            }
        }
        return pts
    }

    public var soldiers: [SimUnit] { units.filter { $0.kind == .soldier } }
    /// Chế độ từng loại lính (mặc định Tuần tra).
    public var modes: [SoldierType: UnitMode] = [:]
    /// Thế Phòng thủ của cả nước: lính (trừ cận vệ Vua) giữ quanh thành, không đi săn xa.
    public var defend = false
    /// Nước đang bị đánh: mọi lính và Vua kéo tới chỗ bị đánh (ô, toạ độ thực) và đánh tới cùng. nil = không bị đánh.
    public var rally: Pt? {
        didSet { if rally == nil && oldValue != nil { for u in units where u.state == .fight && (u.kind == .soldier || u.kind == .king) && u.target == nil { u.state = .rest; u.wait = 0.5 } } }
    }
    /// Thứ tự lính khi đứng thủ (tính lại mỗi bước).
    private var defendOrder: [Int: Int]?
    public func mode(_ t: SoldierType?) -> UnitMode { t.flatMap { modes[$0] } ?? .patrol }
    /// Đồng hồ mô phỏng (giây) cho vòng đi canh quanh Vua.
    private var clock = 0.0
    public var villagers: [SimUnit] { units.filter { $0.kind == .villager } }

    /// Chỗ làm của từng việc (ô, toạ độ giữa ô): rừng, ruộng, mỏ vàng, mỏ đá; săn cừu thì đuổi theo cừu.
    public var sites: [Job: [Pt]] = [:]
    /// Số lần đốn để một cây đổ (đổ xong thì ô đó thành đất trống).
    public static let treeHits = 4
    private var chopHits: [String: Int] = [:]
    /// Cây vừa đổ (ô): LocalView dọn hình cây và cho xây nhà.
    private var felled: [(c: Int, r: Int)] = []

    /// Một lần đốn xong ở chỗ `s`: đủ số lần thì cây đổ và chỗ đó biến khỏi danh sách rừng.
    private func chopHit(_ s: Pt) {
        let c = Int(s.x), r = Int(s.y)
        let key = "\(c),\(r)"
        let n = (chopHits[key] ?? 0) + 1
        chopHits[key] = n
        if n >= LocalSim.treeHits {
            sites[.wood]?.removeAll { Int($0.x) == c && Int($0.y) == r }
            felled.append((c, r))
        }
    }

    /// Lấy các cây vừa đổ từ lần trước (để dọn hình).
    public func takeFelled() -> [(c: Int, r: Int)] {
        defer { felled = [] }
        return felled
    }

    /// Số lần làm việc để mỏ vàng / mỏ đá cạn và ruộng cạn.
    public static let mineHits = 20
    public static let farmHits = 12
    private var workHits: [String: Int] = [:]
    /// Chỗ vừa cạn (việc, toạ độ): LocalView dọn hình và trả đất trống.
    private var exhausted: [(job: Job, x: Double, y: Double)] = []

    /// Một lần làm việc ở mỏ / ruộng `s`: đủ số lần thì chỗ đó cạn và biến khỏi danh sách.
    private func workHit(_ job: Job, _ s: Pt) {
        let key = "\(job.rawValue),\(s.x),\(s.y)"
        let n = (workHits[key] ?? 0) + 1
        workHits[key] = n
        let need = job == .farm ? LocalSim.farmHits : LocalSim.mineHits
        if n >= need {
            sites[job]?.removeAll { $0.x == s.x && $0.y == s.y }
            exhausted.append((job, s.x, s.y))
        }
    }

    /// Lấy các chỗ vừa cạn từ lần trước (để dọn hình và trả đất).
    public func takeExhausted() -> [(job: Job, x: Double, y: Double)] {
        defer { exhausted = [] }
        return exhausted
    }
    /// Cửa các nhà dân (dân bị thương về đây hồi máu).
    public var houses: [Pt] = []
    /// Cửa các nhà kho còn chỗ: dân mang tài nguyên vào kho gần nhất, kho đầy hết mới vào nhà chính.
    public var depots: [Pt] = []
    /// Chỗ người chơi chỉ cho dân tới làm (nil = mỗi người tới chỗ làm của việc mình).
    public var villagerSite: Pt?
    /// Thịt lính mang về thành (chưa cộng vào kinh tế).
    private var meatIn = 0
    /// Cửa vừa mở (dân, lính ra vào nhà) để vẽ hiệu ứng.
    private var doorQueue: [Pt] = []
    /// Phép Tu sĩ, Pháp sư vừa thi triển (để vẽ).
    private var spellQueue: [Spell] = []

    public func takeSpells() -> [Spell] {
        defer { spellQueue = [] }
        return spellQueue
    }

    /// Số máu vừa bị trừ trên đầu một đơn vị (LocalView vẽ chữ nổi lên).
    public struct Pop: Sendable {
        public let x: Double
        public let y: Double
        public let amount: Double
        /// Đơn vị bị đánh là phe ta (lính, dân, Vua) chứ không phải quái.
        public let ours: Bool
    }
    public private(set) var pops: [Pop] = []
    public func takePops() -> [Pop] {
        defer { pops = [] }
        return pops
    }
    fileprivate func pop(_ t: SimUnit, _ amount: Double) {
        if pops.count < 60, amount >= 0.5 { pops.append(Pop(x: t.x, y: t.y, amount: amount, ours: t.kind != .goblin)) }
    }

    /// Lấy số thịt đã mang về từ lần gọi trước.
    public func takeMeat() -> Int {
        defer { meatIn = 0 }
        return meatIn
    }

    public func takeDoors() -> [Pt] {
        defer { doorQueue = [] }
        return doorQueue
    }

    /// Đồng bộ dân làng với kinh tế: số người từng việc.
    public func setVillagers(_ jobs: [Job: Int]) {
        var want: [Job] = []
        for j in Job.allCases { want += Array(repeating: j, count: max(0, jobs[j] ?? 0)) }
        var have = villagers
        while have.count > want.count {
            let v = have.first { $0.inside || $0.state == .dead } ?? have.last!
            units.removeAll { $0 === v }
            have.removeAll { $0 === v }
        }
        while have.count < want.count {
            let g = gate
            let u = make(.villager, nil, g.x + (rand.next() - 0.5) * 0.6, g.y - 0.1, SIM.villagerHp)
            u.home = g
            u.wait = 0.3 + rand.next()
            u.inside = true
            have.append(u)
        }
        // Giữ việc cũ nếu còn chỗ, người dư đổi sang việc còn thiếu.
        var need: [Job: Int] = [:]
        for j in want { need[j, default: 0] += 1 }
        var free: [SimUnit] = []
        for v in have {
            if let j = v.job, (need[j] ?? 0) > 0 { need[j]! -= 1 } else { free.append(v) }
        }
        for v in free {
            guard let j = Job.allCases.first(where: { (need[$0] ?? 0) > 0 }) else { break }
            need[j]! -= 1
            if v.job != j {
                v.job = j
                v.goal = nil
                v.path = []
                v.working = 0
                v.target = nil
                v.site = nil
            }
        }
    }

    /// Vua hiện tại (nil khi chưa có hoặc nước đã bị loại).
    public var king: SimUnit? { units.first { $0.kind == .king } }

    /// Cổng thành: ô ngay trước thành.
    public var gate: Pt { Pt(Double(castle.col) + 0.5, Double(castle.row) + 1.5) }

    @discardableResult
    private func make(_ kind: UnitKind, _ type: SoldierType?, _ x: Double, _ y: Double, _ hp: Double) -> SimUnit {
        let u = SimUnit(id: nextId, kind: kind, type: type, x: x, y: y, hp: hp, wait: rand.next() * 2)
        nextId += 1
        units.append(u)
        return u
    }

    /// Máu tối đa của lính theo cấp.
    static func soldierHp(_ stars: Int) -> Double { SIM.soldierHp * (1 + Kingdom.starBonus * Double(max(0, stars - 1))) }

    /// Thêm lính. `at`: chỗ lính xuất hiện (cửa nhà luyện); nil thì quanh cổng thành.
    @discardableResult
    public func addSoldier(_ type: SoldierType, stars: Int = 1, at: Pt? = nil) -> SimUnit {
        let a = rand.next() * .pi * 2
        let s = max(1, min(Kingdom.maxStars, stars))
        let p = at ?? Pt(Double(castle.col) + 0.5 + cos(a) * 1.5, Double(castle.row) + 1.5 + sin(a) * 0.8)
        let u = make(.soldier, type, p.x, p.y, LocalSim.soldierHp(s))
        u.stars = s
        u.home = gate
        if at != nil {
            // Mới ra khỏi nhà: đứng một chút trước cửa rồi mới đi.
            u.wait = 0.8
            u.state = .rest
        }
        return u
    }

    /// Nâng cấp cả loại lính: mọi lính loại đó lên sao mới (giữ tỉ lệ máu).
    public func setStars(_ type: SoldierType, _ stars: Int) {
        let s = max(1, min(Kingdom.maxStars, stars))
        for u in units where u.kind == .soldier && u.type == type && u.stars != s {
            let mx = LocalSim.soldierHp(s)
            u.hp = u.state == .dead ? u.hp : u.hp / u.maxHp * mx
            u.maxHp = mx
            u.stars = s
        }
    }

    /// Dời thành chính sang ô khác: lính, Vua lấy cổng mới làm nhà.
    public func moveCastle(to c: (col: Int, row: Int)) {
        castle = c
        let g = gate
        for u in units where u.kind == .soldier || u.kind == .villager { u.home = g }
        if let k = king {
            k.home = Pt(g.x, g.y + 0.3)
            k.onWall = false
            if k.order == nil {
                k.path = []
                if k.state != .dead { k.path = findPath(from: k.pos, to: (cell(g.x), cell(g.y))) }
            }
        }
    }

    // MARK: Vòng hào quang của Vua

    /// Bán kính vòng hào quang dưới chân Vua (ô): sao càng nhiều vòng càng rộng.
    public var auraRadius: Double {
        guard let k = king, k.state != .dead else { return 0 }
        let st = Double(k.stars)
        return 1.6 + 0.4 * min(st, 5) + 0.15 * max(0, st - 5)
    }

    /// Tâm vòng hào quang.
    public var auraCenter: Pt? {
        guard let k = king, k.state != .dead else { return nil }
        return k.onWall ? gate : k.pos
    }

    // MARK: Vòng vũ khí quanh Vua

    /// Vua đang đi xa (không ở trên bản đồ này): không có vòng vũ khí.
    public var kingAway = false
    /// Góc quay của vòng vũ khí (radian), để vẽ.
    public var ringAngle = 0.0
    /// Số lần vòng đã đánh trúng (để hiệu ứng biết khi nào có đòn mới) và các điểm trúng của lần gần nhất.
    public private(set) var ringStrikes = 0
    public private(set) var ringHitSpots: [Pt] = []
    private var ringTimer = 0.0

    /// Vòng vũ khí bật khi loại lính của Vua đang ở chế độ Chiến đấu.
    public var ringEnabled: Bool {
        guard let k = king, k.state != .dead else { return false }
        return ringForced || mode(k.type) == .fight
    }

    /// Vòng vũ khí luôn quay (Vua nước máy, hay nước đang có chiến sự): mọi Vua đều cầm vũ khí xoay quanh mình.
    public var ringForced = false

    /// Vòng đang quay trên bản đồ này (Vua có mặt, không đi xa).
    public var ringOn: Bool { !kingAway && ringEnabled }

    /// Bán kính vòng vũ khí (ô): sao tướng càng cao vòng càng rộng.
    public var ringRadius: Double {
        guard let k = king else { return 0 }
        return Config.ringRadius(stars: k.stars)
    }

    /// Vòng quay quanh Vua: mỗi nhịp đẩy lùi và gây sát thương mọi quái (kể cả quái cướp phá) trong vòng.
    private func ringStep(_ dt: Double) {
        guard ringOn, let k = king, let c = auraCenter else { ringTimer = 0; return }
        ringAngle += dt * 3.4
        ringTimer += dt
        guard ringTimer >= SIM.ringEvery else { return }
        ringTimer = 0
        let r = ringRadius + 0.3
        let dmg = (k.maxHp / SIM.kingHpPerStrength) * SIM.kingHitPerStrength * SIM.ringDamage
        var spots: [Pt] = []
        for g in units where g.kind == .goblin && g.state != .dead && !g.gone && dist(g.pos, c) <= r {
            spots.append(g.pos)
            g.hp -= dmg
            pop(g, dmg)
            g.calm = 0
            g.cooldown = max(g.cooldown, 0.5)
            if g.hp <= 0 {
                g.hp = 0
                g.state = .dead
                g.target = nil
                g.path = []
                g.wait = SIM.goblinRespawn
                kills += 1
                continue
            }
            // Đẩy lùi ra ngoài vòng.
            let d = max(0.2, dist(g.pos, c))
            let nx = (g.x - c.x) / d, ny = (g.y - c.y) / d
            let face = g.faceLeft
            _ = moveTo(g, Pt(g.x + nx * SIM.ringKnock, g.y + ny * SIM.ringKnock), 1000, 1)
            g.faceLeft = face
        }
        if !spots.isEmpty {
            ringStrikes += 1
            ringHitSpots = spots
        }
    }

    /// Lính đứng trong vòng hào quang của Vua.
    public func inAura(_ u: SimUnit) -> Bool {
        guard u.kind == .soldier, u.state != .dead, let c = auraCenter else { return false }
        return dist(u.pos, c) <= auraRadius
    }

    /// Đưa lính ra mép bản đồ theo đội hình: `slot` là vị trí đầu tiên còn trống trong hàng (từ mép vào).
    /// Trả về vị trí kế tiếp để loại lính sau nối tiếp hàng.
    @discardableResult
    public func dispatch(_ type: SoldierType, count n: Int, to exit: Pt, slot: Int = 0) -> Int {
        let cands = units.filter { $0.kind == .soldier && $0.type == type && $0.state != .dead && $0.leaving == nil }
            .sorted { ($0.order == nil ? 0 : 1) < ($1.order == nil ? 0 : 1) }
        var sent = 0
        for (i, u) in cands.prefix(max(0, n)).enumerated() {
            // Rải lính ở mép bản đồ thành hàng, không dồn một chỗ.
            let s = slot + i
            u.leaving = Pt(exit.x + Double(s % 5 - 2) * 0.3, exit.y + Double(s / 5) * 0.25)
            u.order = nil
            u.target = nil
            u.path = []
            sent += 1
        }
        return sent
    }

    /// Thêm lính về ở mép bản đồ `entry` (lính đi đánh về thiếu so với số đang có ở nhà), rồi đi bộ về nhà.
    public func recall(_ type: SoldierType, count n: Int, from entry: Pt, stars: Int) {
        for i in 0..<max(0, n) {
            addSoldier(type, stars: stars, at: Pt(entry.x + Double(i % 5 - 2) * 0.3, entry.y + Double(i / 5) * 0.25))
        }
    }

    public func removeSoldier(_ type: SoldierType? = nil) {
        // Bớt lính đang chết hoặc không theo lệnh trước.
        let mine = units.indices.filter { units[$0].kind == .soldier && units[$0].leaving == nil && (type == nil || units[$0].type == type) }
        let pick = mine.first { units[$0].state == .dead } ?? mine.first { units[$0].order == nil } ?? mine.first
        if let i = pick { units.remove(at: i) }
    }

    /// Người chơi ra lệnh: lính loại `type` (nil = tất cả) đi tới ô (c, r), xếp đội hình quanh đó.
    /// Trả về số lính nhận lệnh.
    @discardableResult
    public func command(_ type: SoldierType?, to goal: (c: Int, r: Int)) -> Int {
        let group = soldiers.filter { $0.state != .dead && (type == nil || $0.type == type) }
        guard !group.isEmpty else { return 0 }
        let spots = formation(around: goal, count: group.count)
        guard !spots.isEmpty else { return 0 }
        // Lính gần đích nhận chỗ gần đích.
        let sorted = group.sorted { dist($0.pos, Pt(Double(goal.c) + 0.5, Double(goal.r) + 0.5)) < dist($1.pos, Pt(Double(goal.c) + 0.5, Double(goal.r) + 0.5)) }
        var n = 0
        for (i, u) in sorted.enumerated() {
            let s = spots[i % spots.count]
            let path = findPath(from: u.pos, to: s)
            if path.isEmpty && (cell(u.x) != s.c || cell(u.y) != s.r) { continue }
            u.order = Pt(Double(s.c) + 0.5, Double(s.r) + 0.5)
            u.path = path
            u.state = .patrol
            u.pk = false
            u.target = nil
            n += 1
        }
        return n
    }

    /// Bỏ lệnh: lính loại `type` (nil = tất cả) về tự do.
    public func release(_ type: SoldierType?) {
        for u in soldiers where u.order != nil && (type == nil || u.type == type) {
            u.order = nil
            u.state = .rest
            u.wait = 0.5
            u.path = []
        }
    }

    /// Các ô đi được gần đích nhất (theo vòng), cho cả nhóm đứng.
    private func formation(around goal: (c: Int, r: Int), count: Int) -> [(c: Int, r: Int)] {
        var out: [(c: Int, r: Int)] = []
        var rad = 0
        while out.count < count && rad <= 6 {
            var ring: [(c: Int, r: Int)] = []
            for dr in -rad...rad {
                for dc in -rad...rad where max(abs(dc), abs(dr)) == rad {
                    let c = goal.c + dc, r = goal.r + dr
                    if c < 0 || r < 0 || c >= grid.cols || r >= grid.rows || !grid.step(c, r, c, r) { continue }
                    ring.append((c, r))
                }
            }
            ring.sort { hypot(Double($0.c - goal.c), Double($0.r - goal.r)) < hypot(Double($1.c - goal.c), Double($1.r - goal.r)) }
            out += ring.prefix(count - out.count)
            rad += 1
        }
        return out
    }

    @discardableResult
    public func addKing(_ type: SoldierType, strength: Double) -> SimUnit {
        let g = gate
        let u = make(.king, type, g.x, g.y + 0.3, max(1, strength * SIM.kingHpPerStrength))
        u.home = Pt(g.x, g.y + 0.3)
        return u
    }

    /// Cập nhật sức mạnh Vua theo sức mạnh nước (giữ nguyên tỉ lệ máu còn lại).
    public func setKingStrength(_ strength: Double) {
        guard let k = king else { return }
        let mx = max(1, strength * SIM.kingHpPerStrength)
        k.hp = k.state == .dead ? 0 : (k.hp / k.maxHp) * mx
        k.maxHp = mx
    }

    /// Sao của Vua (theo cấp thành).
    public func setKingStars(_ s: Int) { king?.stars = max(1, min(Kingdom.kingMaxStars, s)) }

    /// Nước bị loại: Vua mất.
    public func removeKing() {
        units.removeAll { $0.kind == .king }
        for u in units where u.state == .escort { u.state = .rest }
    }

    @discardableResult
    public func addGoblin(_ col: Int, _ row: Int) -> SimUnit {
        make(.goblin, nil, Double(col) + 0.5 + (rand.next() - 0.5), Double(row) + 0.5 + (rand.next() - 0.5), SIM.goblinHp)
    }

    /// Quái Goblin kéo sang cướp phá: xuất hiện ở rìa lãnh thổ (ô xa thành nhất trong vài ô bốc ngẫu nhiên).
    @discardableResult
    public func addRaider() -> SimUnit? {
        guard !ownCells.isEmpty else { return nil }
        func far(_ c: (c: Int, r: Int)) -> Double { hypot(Double(c.c - castle.col), Double(c.r - castle.row)) }
        var best = ownCells[Int(rand.next() * Double(ownCells.count))]
        for _ in 0..<8 {
            let c = ownCells[Int(rand.next() * Double(ownCells.count))]
            if far(c) > far(best) { best = c }
        }
        let u = make(.goblin, nil, Double(best.c) + 0.5 + (rand.next() - 0.5) * 0.6, Double(best.r) + 0.5 + (rand.next() - 0.5) * 0.6, SIM.goblinHp)
        u.raider = true
        u.home = u.pos
        return u
    }

    /// Goblin cuồng nộ: quái hiện có nhân `mult` lần (tối đa `cap` con vẽ), máu và sức đánh nhân `mult`.
    /// Trả về số quái thêm vào.
    @discardableResult
    public func addFrenzy(mult: Int, cap: Int) -> Int {
        let base = max(Int(Config.frenzyBase), units.filter { $0.kind == .goblin && !$0.raider && $0.state != .dead }.count)
        let n = min(cap, base * mult)
        for _ in 0..<n {
            if let u = addRaider() {
                u.might = Double(mult)
                u.hp = SIM.goblinHp * Double(mult)
                u.maxHp = u.hp
            }
        }
        return n
    }

    /// Hết cuồng nộ: gỡ quái cuồng nộ.
    public func clearFrenzy() { units.removeAll { $0.might > 1 } }

    /// Quái cướp phá còn sống.
    public var raiders: Int { units.filter { $0.raider && $0.state != .dead }.count }

    /// Bớt quái cướp phá còn `n` con (nil = rút hết).
    public func trimRaiders(to n: Int?) {
        let live = units.filter { $0.raider && $0.might == 1 && $0.state != .dead }
        let drop = live.count - (n ?? 0)
        guard drop > 0 else { return }
        let gone = Set(live.suffix(drop).map(\.id))
        units.removeAll { gone.contains($0.id) }
    }

    /// Đàn cừu: số con còn lại theo đàn; đàn bị săn hết thì biến mất luôn (không sống lại).
    private var herdOf: [Int: Int] = [:]
    private var herdLeft: [Int: Int] = [:]
    private var nextHerd = 0

    /// Tạo một đàn `count` con cừu quanh (col, row).
    public func addHerd(_ col: Int, _ row: Int, count: Int) {
        let id = nextHerd
        nextHerd += 1
        herdLeft[id] = count
        for _ in 0..<count { herdOf[addSheep(col, row).id] = id }
    }

    /// Một con cừu vừa bị hạ: hết cả đàn thì đàn biến mất.
    private func herdKill(_ s: SimUnit) {
        guard let h = herdOf[s.id] else { return }
        let left = (herdLeft[h] ?? 1) - 1
        herdLeft[h] = left
        if left <= 0 {
            for o in units where herdOf[o.id] == h {
                o.state = .dead
                o.wait = .greatestFiniteMagnitude
                o.gone = true
            }
        }
    }

    @discardableResult
    public func addSheep(_ col: Int, _ row: Int) -> SimUnit {
        make(.sheep, nil, Double(col) + 0.5 + (rand.next() - 0.5) * 1.5, Double(row) + 0.5 + (rand.next() - 0.5), 1)
    }

    /// Bước mô phỏng. `war`: nước này đang trong một lượt đánh (tập hợp trước thành).
    /// Lính đứng gần nhau (hoặc sát Vua) thì dạt ra một chút, để đoàn quân không dồn cục.
    /// Vua đứng yên làm mốc; lính đang đánh nhau không bị đẩy.
    private func separate() {
        let live = units.indices.filter { i in
            let u = units[i]
            return !u.inside && u.state != .dead && !u.gone && u.swing <= 0 && (u.kind == .soldier || u.kind == .king)
        }
        guard live.count > 1 else { return }
        for a in 0..<live.count {
            for b in (a + 1)..<live.count {
                let i = live[a], j = live[b]
                let ui = units[i], uj = units[j]
                let dx = uj.x - ui.x, dy = uj.y - ui.y
                let d = hypot(dx, dy)
                let minD = (ui.kind == .king || uj.kind == .king) ? 1.3 : 0.6
                guard d > 0.001, d < minD else { continue }
                let push = (minD - d) / 2 * 0.5
                let nx = dx / d, ny = dy / d
                if ui.kind != .king { units[i].x -= nx * push; units[i].y -= ny * push }
                if uj.kind != .king { units[j].x += nx * push; units[j].y += ny * push }
            }
        }
    }

    public func step(_ dt: Double, war: Bool) {
        clock += dt
        paradeT += SIM.soldierSpeed * dt * 0.8
        defendOrder = nil
        for u in units {
            u.swing = max(0, u.swing - dt)
            u.cooldown = max(0, u.cooldown - dt)
            u.cheer = max(0, u.cheer - dt)
            u.charmed = max(0, u.charmed - dt)
            u.calm += dt
            u.moving = false
            if u.frozen > 0 {
                // Bị băng: đứng yên; hết băng thì mất máu. Bị giết khi đang băng thì băng tan luôn.
                if u.state == .dead {
                    u.frozen = 0
                } else {
                    u.frozen -= dt
                    if u.frozen <= 0 { thaw(u) }
                    continue
                }
            }
            if let exit = u.leaving {
                // Lính đi đánh: đi bộ ra mép bản đồ rồi biến mất.
                if moveTo(u, exit, SIM.soldierSpeed * 1.5, dt, free: true) { u.gone = true }
                continue
            }
            if u.state == .dead {
                u.wait -= dt
                if u.wait <= 0 && !u.raider { respawn(u) }
                continue
            }
            switch u.kind {
            case .sheep: stepSheep(u, dt)
            case .goblin: if u.raider { stepRaider(u, dt) } else { stepGoblin(u, dt) }
            case .king: stepKing(u, dt, war)
            case .soldier: stepSoldier(u, dt, war)
            case .villager: stepVillager(u, dt)
            }
        }
        ringStep(dt)
        // Quái cướp phá chết thì nằm một lúc rồi mất hẳn.
        separate()
        units.removeAll { $0.raider && $0.state == .dead && $0.wait < SIM.goblinRespawn - 2 }
        units.removeAll { $0.gone }
    }

    private func byId(_ id: Int?) -> SimUnit? {
        guard let id else { return nil }
        return units.first { $0.id == id && $0.state != .dead && !$0.inside && $0.leaving == nil }
    }

    private func nearest(_ u: SimUnit, _ kind: UnitKind, _ range: Double) -> SimUnit? {
        var best: SimUnit?
        var bd = range
        for o in units where o.kind == kind && o.state != .dead && !o.inside && o.leaving == nil {
            let d = dist(u.pos, o.pos)
            if d <= bd {
                bd = d
                best = o
            }
        }
        return best
    }

    private func respawn(_ u: SimUnit) {
        u.hp = u.maxHp
        u.state = .rest
        u.wait = 1
        u.pk = false
        u.target = nil
        u.path = []
        u.order = nil
        u.carry = nil
        u.inside = false
        u.working = 0
        u.goal = nil
        u.x = u.home.x
        u.y = u.home.y
    }

    /// Đi thẳng về phía p; trả về true nếu tới nơi (hoặc bị chặn). Không bước vào ô không đi được.
    @discardableResult
    private func moveTo(_ u: SimUnit, _ p: Pt, _ speed: Double, _ dt: Double, free: Bool = false) -> Bool {
        let d = dist(u.pos, p)
        if d < 0.05 { return true }
        let s = min(d, speed * dt)
        let nx = u.x + (p.x - u.x) / d * s
        let ny = u.y + (p.y - u.y) / d * s
        let c0 = cell(u.x), r0 = cell(u.y), c1 = cell(nx), r1 = cell(ny)
        let ok = free
            || (c0 == c1 && r0 == r1)
            || (abs(c1 - c0) + abs(r1 - r0) == 1 && grid.step(c0, r0, c1, r1))
            || (abs(c1 - c0) == 1 && abs(r1 - r0) == 1 && grid.step(c0, r0, c1, r0) && grid.step(c1, r0, c1, r1))
        if !ok { return true }
        if abs(nx - u.x) > 0.001 { u.faceLeft = nx < u.x }
        u.x = nx
        u.y = ny
        u.moving = true
        return s >= d - 1e-6
    }

    @discardableResult
    private func followPath(_ u: SimUnit, _ speed: Double, _ dt: Double) -> Bool {
        guard let p = u.path.first else { return true }
        if moveTo(u, p, speed, dt) { u.path.removeFirst() }
        return u.path.isEmpty
    }

    /// Đường đi theo ô (BFS) tới ô đích; rỗng nếu không tới được.
    public func findPath(from: Pt, to: (c: Int, r: Int)) -> [Pt] {
        let cols = grid.cols, rows = grid.rows
        let fc = cell(from.x), fr = cell(from.y)
        guard fc >= 0, fr >= 0, fc < cols, fr < rows else { return [] }
        let s = fr * cols + fc
        let g = to.r * cols + to.c
        if s == g { return [Pt(Double(to.c) + 0.5, Double(to.r) + 0.5)] }
        var prev = [Int](repeating: -1, count: cols * rows)
        prev[s] = s
        var q = [s]
        var h = 0
        while h < q.count {
            let i = q[h]
            h += 1
            if i == g { break }
            let c = i % cols, r = i / cols
            for (dc, dr) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                let c2 = c + dc, r2 = r + dr
                if c2 < 0 || r2 < 0 || c2 >= cols || r2 >= rows { continue }
                let j = r2 * cols + c2
                if prev[j] >= 0 || !grid.step(c, r, c2, r2) { continue }
                prev[j] = i
                q.append(j)
            }
        }
        guard g >= 0, g < prev.count, prev[g] >= 0 else { return [] }
        var out: [Pt] = []
        var i = g
        while i != s {
            out.append(Pt(Double(i % cols) + 0.5, Double(i / cols) + 0.5))
            i = prev[i]
        }
        return out.reversed()
    }

    private func walkable(_ p: Pt) -> Bool { grid.step(cell(p.x), cell(p.y), cell(p.x), cell(p.y)) }

    private func stepSheep(_ u: SimUnit, _ dt: Double) {
        if !u.path.isEmpty {
            followPath(u, SIM.sheepSpeed, dt)
            return
        }
        u.wait -= dt
        if u.wait > 0 { return }
        u.wait = 2 + rand.next() * 4
        let p = Pt(u.home.x + (rand.next() - 0.5) * 3, u.home.y + (rand.next() - 0.5) * 2)
        if walkable(p) { u.path = [p] }
    }

    private func attack(_ u: SimUnit, _ t: SimUnit, _ hit: Double) {
        if u.cooldown > 0 { return }
        u.cooldown = SIM.hitEvery
        // Đủ thời gian cho trọn động tác: Cung thủ giương cung bắn (8 khung), Kiếm sĩ chém (4 khung), Kỵ thương đâm (3 khung).
        u.swing = u.type == .archer ? 0.8 : u.type == .lancer ? 0.4 : u.caster ? 1.0 : 0.45
        u.hits += 1
        u.faceLeft = t.x < u.x
        u.calm = 0
        t.calm = 0
        // Sao cao hơn: phòng thủ mạnh hơn (cùng loại). Hệ số theo loại đứng trước.
        let taken = hit * (t.type?.armor ?? 1) / (1 + Kingdom.starBonus * Double(max(0, t.stars - 1)))
        t.hp -= taken
        pop(t, taken)
        if t.hp <= 0 {
            t.hp = 0
            t.state = .dead
            t.target = nil
            t.path = []
            t.wait = t.kind == .goblin ? SIM.goblinRespawn : SIM.soldierRespawn
            t.onWall = false
            if t.kind == .goblin {
                kills += 1
                // Lính hạ quái mang thịt về thành; lính đang giữ chỗ cờ thì gửi về luôn.
                if u.kind == .soldier {
                    if u.order == nil { u.carry = .hunt } else { meatIn += Config.goblinMeat }
                }
            }
            u.target = nil
            u.cheer = 0.8
        }
    }

    /// Hết băng: quái mất một phần máu tối đa; có thể chết (tính là hạ quái).
    private func thaw(_ u: SimUnit) {
        u.frozen = 0
        guard u.state != .dead else { return }
        u.hp -= u.maxHp * SIM.witchChill
        if u.hp <= 0 {
            u.hp = 0
            u.state = .dead
            u.target = nil
            u.path = []
            u.wait = u.kind == .goblin ? SIM.goblinRespawn : SIM.soldierRespawn
            u.onWall = false
            if u.kind == .goblin { kills += 1 }
            u.cheer = 0.8
        }
    }

    /// Quái cướp phá: thấy lính, Vua, dân là xông vào đánh; không thấy ai thì đi lung tung khắp nước.
    private func stepRaider(_ u: SimUnit, _ dt: Double) {
        var t = byId(u.target)
        if let tt = t, tt.state == .dead || tt.inside || dist(tt.pos, u.pos) > SIM.goblinSight * 2 { t = nil }
        if t == nil {
            t = nearest(u, .soldier, SIM.goblinSight + 1) ?? nearest(u, .king, SIM.goblinSight + 1) ?? nearest(u, .villager, SIM.goblinSight + 1)
        }
        u.target = t?.id
        if let t {
            u.state = .fight
            u.path = []
            if dist(u.pos, t.pos) > SIM.reach { moveTo(u, t.pos, u.might > 1 ? SIM.chaseSpeed : SIM.goblinSpeed, dt, free: true) } else { attack(u, t, SIM.goblinHit * u.might) }
            return
        }
        u.state = .patrol
        if !u.path.isEmpty {
            followPath(u, SIM.goblinSpeed * 0.8, dt)
            return
        }
        // Tới chỗ khác trong nước: ưu tiên quanh thành và nơi dân làm việc.
        guard !ownCells.isEmpty else { return }
        let goal = rand.next() < 0.4 ? (c: castle.col, r: castle.row + 2) : ownCells[Int(rand.next() * Double(ownCells.count))]
        let p = findPath(from: u.pos, to: goal)
        u.path = p.isEmpty ? [Pt(Double(goal.c) + 0.5, Double(goal.r) + 0.5)] : p
    }

    private func stepGoblin(_ u: SimUnit, _ dt: Double) {
        var t = byId(u.target)
        if let tt = t, dist(tt.pos, u.home) > SIM.goblinLeash + 2 || dist(u.pos, u.home) > SIM.goblinLeash + 2 { t = nil }
        if t == nil {
            let seen = nearest(u, .soldier, SIM.goblinSight) ?? nearest(u, .king, SIM.goblinSight) ?? nearest(u, .villager, SIM.goblinSight)
            if let s = seen, dist(s.pos, u.home) <= SIM.goblinLeash { t = s }
        }
        u.target = t?.id
        if let t {
            u.state = .fight
            u.path = []
            if dist(u.pos, t.pos) > SIM.reach { moveTo(u, t.pos, SIM.goblinSpeed, dt, free: true) } else { attack(u, t, SIM.goblinHit) }
            return
        }
        if u.state == .fight {
            u.state = .patrol
            u.path = [u.home]
        }
        if !u.path.isEmpty {
            followPath(u, SIM.goblinSpeed * 0.6, dt)
            return
        }
        u.state = .rest
        u.wait -= dt
        if u.wait > 0 { return }
        u.wait = 1.5 + rand.next() * 3
        let p = Pt(u.home.x + (rand.next() - 0.5) * 4, u.home.y + (rand.next() - 0.5) * 3)
        if walkable(p) {
            u.path = [p]
            u.state = .patrol
        }
    }

    private func stepSoldier(_ u: SimUnit, _ dt: Double, _ war: Bool) {
        // Không đánh nhau một lúc thì máu tự đầy dần.
        if u.calm >= SIM.calmAfter { u.hp = min(u.maxHp, u.hp + u.maxHp * SIM.regenFrac * dt) }
        // Vua Cung thủ: vòng hồi máu, hồi cả lúc đang đánh.
        if king?.type == .archer, inAura(u) { u.hp = min(u.maxHp, u.hp + u.maxHp * SIM.auraHeal * dt) }
        let tp = Temper.of(u.type)
        if u.type == .monk && monkStep(u, dt) { return }
        if let r = rally {
            rallyStep(u, r, dt)
            return
        }

        if u.order != nil {
            stepOrdered(u, dt)
            return
        }
        let mode = self.mode(u.type)
        let k = king
        let kingUp = k != nil && k!.state != .dead
        let castlePt = gate
        // Vùng đánh theo chế độ: Bảo vệ Vua lấy Vua làm tâm, vùng nhỏ; Chiến đấu vùng rộng, thấy xa.
        let guarding = mode == .guardKing && kingUp
        let center = guarding ? (k!.onWall ? gate : k!.pos) : castlePt
        let leash = guarding ? 3.5 : defend ? 4.5 : mode == .fight ? tp.leash * 1.6 : tp.leash
        let sight = guarding ? 3.0 : defend ? 4.5 : mode == .fight ? tp.sight * 1.5 : tp.sight
        var t = byId(u.target)
        // Đang đuổi mục tiêu thì giữ tới khi nó ra xa hẳn: nếu bỏ ngay khi vượt mép vùng canh,
        // lính sẽ qua lại giữa "đuổi" và "về canh" ở mép (gây giật quanh Vua).
        let keep = guarding ? leash * 1.8 : leash
        if let tt = t, dist(tt.pos, center) > keep { t = nil }
        if t == nil, let seen = nearest(u, .goblin, sight), dist(seen.pos, center) <= leash { t = seen }
        // Tu sĩ không đánh.
        if u.type?.noFight == true { t = nil }
        if let t {
            fight(u, t, tp, dt)
            return
        }
        if u.pk {
            u.pk = false
            u.target = nil
            u.state = .rest
            u.wait = 0.5
            u.path = []
        }

        // Mang thịt quái về thành.
        if u.carry != nil && !war {
            u.state = .patrol
            if goTo(u, castlePt, SIM.soldierSpeed * 1.2, dt) {
                meatIn += Config.goblinMeat
                u.carry = nil
                u.goal = nil
                u.state = .rest
                u.wait = 0.5
            }
            return
        }

        // Chiến tranh: tập hợp trước thành.
        if war {
            if u.state != .gather {
                u.state = .gather
                let slot = soldiers.firstIndex { $0 === u } ?? 0
                let row = slot / 6
                let col = Double(slot % 6) - 2.5
                let spot = (c: max(0, min(grid.cols - 1, cell(castlePt.x + col))), r: min(grid.rows - 1, cell(castlePt.y + 1 + Double(row))))
                u.path = findPath(from: u.pos, to: spot)
            }
            followPath(u, SIM.soldierSpeed * 1.4, dt)
            if u.path.isEmpty { u.faceLeft = false }
            return
        }
        if u.state == .gather {
            u.state = .rest
            u.wait = rand.next() * 2
        }

        // Bảo vệ Vua: đi vòng quanh Vua canh gác (vòng chậm, nhiều lính thì xếp nhiều vòng).
        if guarding, let k {
            if u.state != .escort {
                // Giữ chỗ cố định: lấy chỗ trống nhỏ nhất. Đếm theo thứ tự danh sách thì mỗi lần một lính
                // ra/vào đội canh cả đội bị xếp lại chỗ, và mọi lính cùng trượt tới chỗ mới.
                let taken = Set(units.filter { $0.state == .escort && $0 !== u }.map(\.escortSlot))
                var s = 0
                while taken.contains(s) { s += 1 }
                u.escortSlot = s
                u.state = .escort
                u.path = []
            }
            let i = u.escortSlot
            let perRing = 8
            let ring = i / perRing
            let spin = clock * 0.22 * (ring % 2 == 0 ? 1 : -1)
            let a = Double(i % perRing) / Double(perRing) * .pi * 2 + spin
            let base = k.onWall ? gate : k.pos
            // Chỗ đứng cách nhau khoảng 1,7 ô (trước là 1,1 ô) để lính không chồng lên nhau.
            let r = max(2.2, min(auraRadius * 0.8, 2.2)) + 1.0 * Double(ring)
            let slot = Pt(base.x + cos(a) * r, base.y + 0.4 + sin(a) * r * 0.6)
            let d = dist(u.pos, slot)
            if d > 0.08 {
                // Xa thì chạy theo, gần thì bước chậm theo vòng canh.
                let speed = d > 0.6 ? max(SIM.soldierSpeed, k.moving ? SIM.kingSpeed * 1.6 : 0) * (d > 2 ? 1.3 : 1) : SIM.soldierSpeed * 0.6
                moveTo(u, slot, speed, dt, free: true)
            } else {
                u.faceLeft = k.faceLeft
            }
            return
        }
        if u.state == .escort {
            u.state = .rest
            u.wait = 0.5
            u.path = []
        }

        // Phòng thủ: về đứng canh quanh cổng thành.
        if defend {
            let post = defendPost(u)
            if dist(u.pos, post) > 0.4 {
                u.state = .patrol
                if goTo(u, post, SIM.soldierSpeed, dt) { u.state = .rest }
            } else {
                u.state = .rest
                u.faceLeft = post.x < castlePt.x
            }
            return
        }

        // Tuần tra.
        if u.state == .patrol {
            if followPath(u, SIM.soldierSpeed, dt) {
                u.state = .rest
                // Duyệt binh: đến điểm nào thì nhận ngay điểm kế tiếp trên vòng để cả hàng liền nhau.
                u.wait = paradeRoute.isEmpty ? 0.5 + rand.next() * 1.5 : 0
            }
            return
        }
        u.wait -= dt
        if u.wait > 0 { return }
        // Máu chiến: rảnh tay và còn khoẻ thì tự đi săn quái trong vùng.
        // Chiến đấu: luôn đi săn khi còn khoẻ; Tuần tra: không đi săn, chỉ đánh quái lọt vào tầm mắt.
        let huntChance = defend || u.type?.noFight == true ? 0 : mode == .fight ? 1.0 : mode == .patrol ? 0 : tp.hunt
        if u.hp > u.maxHp * (mode == .fight ? 0.5 : 0.7), rand.next() < huntChance,
           let prey = nearest(u, .goblin, leash), dist(prey.pos, castlePt) <= leash {
            u.target = prey.id
            u.charge = 0
            return
        }
        // Tuần tra: đội bảo vệ đứng quanh nhà chính; phần còn lại duyệt binh thành một hàng dọc theo tuyến.
        if mode == .patrol, !defend {
            let cx = Double(castle.col) + 0.5, cy = Double(castle.row) + 0.5
            let group = units.filter { $0.kind == .soldier && $0.state != .dead && $0.leaving == nil && self.mode($0.type) == .patrol }
                .sorted { $0.id < $1.id }
            let guards = min(4, group.count / 3)
            if let rank = group.firstIndex(where: { $0.id == u.id }) {
                if rank < guards {
                    let a = Double(rank) / Double(guards) * 2 * Double.pi
                    var p = Pt(cx + 2.5 * cos(a), cy + 2.5 * sin(a))
                    if !grid.own(cell(p.x), cell(p.y)) { p = Pt(cx, cy) }
                    if hypot(u.x - p.x, u.y - p.y) < 0.2 {
                        u.wait = 0.8 + rand.next() * 0.8
                        return
                    }
                    u.path = [p]
                    u.state = .patrol
                    u.wait = 0
                    return
                }
                if !paradeRoute.isEmpty {
                    let k = Double(rank - guards)
                    let n = paradeRoute.count
                    var i = Int(((paradeT - k * 0.9) / 0.25).rounded(.down)) % n
                    if i < 0 { i += n }
                    u.path = [paradeRoute[i]]
                    u.state = .patrol
                    u.wait = 0
                    return
                }
            }
        }
        for _ in 0..<6 {
            guard let goal = patrolGoal(u) else { break }
            let path = findPath(from: u.pos, to: goal)
            let outside = !grid.own(cell(u.x), cell(u.y))
            if !path.isEmpty && path.allSatisfy({ grid.own(cell($0.x), cell($0.y)) || outside }) {
                u.path = path
                u.state = .patrol
                return
            }
        }
        u.wait = 1
    }

    /// Đánh một mục tiêu theo cá tính: Kỵ thương lao tới (đâm đầu gấp đôi), Kiếm sĩ có đòn chí mạng,
    /// Cung thủ lùi lại khi quái áp sát.
    private func fight(_ u: SimUnit, _ t: SimUnit, _ tp: Temper, _ dt: Double) {
        if u.target != t.id { u.charge = 0 }
        u.pk = true
        u.target = t.id
        u.state = .fight
        u.path = []
        let reach = u.type == .archer ? SIM.archerReach : u.type == .mage ? SIM.mageReach : u.type == .witch ? SIM.witchReach : SIM.reach
        let d = dist(u.pos, t.pos)
        if (u.type == .archer || u.caster) && d < 1.0 {
            // Lùi ra xa rồi bắn tiếp.
            let away = Pt(u.x + (u.x - t.x) / max(0.01, d) * 1.5, u.y + (u.y - t.y) / max(0.01, d) * 1.5)
            moveTo(u, away, SIM.soldierSpeed * 1.2, dt)
            u.faceLeft = t.x < u.x
            if u.cooldown <= 0 { if u.caster { fireRain(u, t) } else { attack(u, t, hit(u)) } }
            return
        }
        if d > reach {
            let before = u.pos
            moveTo(u, t.pos, tp.chase * (king?.type == .lancer && inAura(u) ? SIM.auraSpeed : 1), dt, free: true)
            u.charge += dist(before, u.pos)
            return
        }
        if u.cooldown > 0 { return }
        if u.caster {
            fireRain(u, t)
            return
        }
        var h = hit(u)
        if u.type == .lancer && u.charge >= 1.5 { h *= 2 }
        if u.type == .warrior && rand.next() < SIM.critChance { h *= 1.8 }
        u.charge = 0
        attack(u, t, h)
    }

    /// Nước bị đánh: chạy tới chỗ bị đánh, đứng thành vòng quanh đó và ra đòn liên tục (Vua đứng giữa, trước mặt).
    private func rallyStep(_ u: SimUnit, _ r: Pt, _ dt: Double) {
        u.path = []
        u.goal = nil
        let slot: Pt
        if u.kind == .king {
            slot = Pt(r.x, r.y + 0.6)
        } else {
            let i = (units.firstIndex { $0 === u } ?? 0)
            let ring = 1.2 + Double(i % 3) * 0.7
            let a = Double(i) * 2.399
            slot = Pt(r.x + cos(a) * ring, r.y + 0.3 + sin(a) * ring * 0.6)
        }
        let d = dist(u.pos, slot)
        if d > 0.25 {
            u.state = .gather
            moveTo(u, slot, SIM.chaseSpeed * 1.2, dt, free: true)
            return
        }
        u.state = .fight
        u.faceLeft = r.x < u.x
        if u.type?.noFight == true || u.cooldown > 0 { return }
        u.cooldown = u.type == .witch ? SIM.witchEvery : u.type == .mage ? SIM.mageEvery : SIM.hitEvery * (0.9 + rand.next() * 0.4)
        u.swing = u.type == .archer ? 0.8 : u.type == .lancer ? 0.4 : u.caster ? 1.0 : 0.45
        u.hits += 1
    }

    /// Phù thuỷ: tuyết rơi xuống chỗ mục tiêu, mọi quái trong vùng bị đóng băng (đứng yên) một lúc.
    private func snowFall(_ u: SimUnit, _ center: Pt) {
        for v in units where v.kind == .goblin && v.state != .dead && !v.inside && v.leaving == nil && dist(v.pos, center) <= SIM.witchRadius {
            v.frozen = SIM.witchFreeze
        }
        u.cooldown = SIM.witchEvery
        u.swing = 1.0
        u.faceLeft = center.x < u.x
        spellQueue.append(Spell(pos: center, heal: false, radius: SIM.witchRadius, frost: true))
    }

    /// Pháp sư: lửa từ trời rơi xuống chỗ mục tiêu, trúng mọi quái trong vùng.
    private func fireRain(_ u: SimUnit, _ t: SimUnit) {
        let center = t.pos
        if u.type == .witch { snowFall(u, center); return }
        let h = hit(u) * SIM.mageHit
        let victims = units.filter { $0.kind == .goblin && $0.state != .dead && !$0.inside && $0.leaving == nil && dist($0.pos, center) <= SIM.mageSplash }
        for v in victims {
            u.cooldown = 0
            attack(u, v, h)
        }
        u.cooldown = SIM.mageEvery
        u.swing = 1.0
        u.faceLeft = center.x < u.x
        spellQueue.append(Spell(pos: center, heal: false, radius: SIM.mageSplash))
    }

    /// Tu sĩ: có quân mình bị thương gần đó thì tới gần và hồi máu cho cả vùng. Trả về true khi đang lo việc hồi máu.
    private func monkStep(_ u: SimUnit, _ dt: Double) -> Bool {
        let hurt = units.filter { ($0.kind == .soldier || $0.kind == .king || $0.kind == .villager) && $0 !== u && !$0.raider
            && $0.state != .dead && !$0.inside && $0.leaving == nil && $0.hp < $0.maxHp * 0.9 && dist($0.pos, u.pos) <= SIM.monkSight }
        guard let near = hurt.min(by: { dist($0.pos, u.pos) < dist($1.pos, u.pos) }) else { return false }
        u.state = .fight
        u.path = []
        if dist(near.pos, u.pos) > SIM.monkRange * 0.7 {
            moveTo(u, near.pos, SIM.soldierSpeed, dt, free: true)
            return true
        }
        u.faceLeft = near.x < u.x
        guard u.cooldown <= 0 else { return true }
        u.cooldown = SIM.monkEvery
        u.swing = 1.2
        u.hits += 1
        let k = 1 + Kingdom.starBonus * Double(max(0, u.stars - 1))
        for v in hurt where dist(v.pos, u.pos) <= SIM.monkRange {
            v.hp = min(v.maxHp, v.hp + v.maxHp * SIM.monkHeal * k)
        }
        spellQueue.append(Spell(pos: u.pos, heal: true, radius: SIM.monkRange))
        return true
    }

    private func hit(_ u: SimUnit) -> Double {
        let base = SIM.soldierHit * (1 + Kingdom.starBonus * Double(max(0, u.stars - 1))) * (u.type?.power ?? 1)
        // Vua Kiếm sĩ: vòng tăng sát thương.
        return king?.type == .warrior && inAura(u) ? base * SIM.auraDamage : base
    }

    /// Người chơi ra lệnh cho Vua đi tới ô (c, r). Trả về true nếu đi được.
    @discardableResult
    public func commandKing(to goal: (c: Int, r: Int)) -> Bool {
        guard let k = king, k.state != .dead else { return false }
        let path = findPath(from: k.onWall ? gate : k.pos, to: goal)
        if path.isEmpty && (cell(k.x) != goal.c || cell(k.y) != goal.r) { return false }
        let wasOnWall = k.onWall
        k.onWall = false
        k.order = Pt(Double(goal.c) + 0.5, Double(goal.r) + 0.5)
        k.path = (wasOnWall ? [gate] : []) + path
        k.state = .patrol
        k.target = nil
        return true
    }

    /// Bỏ lệnh của Vua: về đi dạo quanh cổng thành.
    public func releaseKing() {
        guard let k = king else { return }
        k.order = nil
        k.path = []
        k.state = .rest
        k.wait = 0.5
    }

    /// Vua theo lệnh: tới chỗ được chỉ, đánh quái quanh đó rồi đứng giữ chỗ.
    private func stepKingOrdered(_ u: SimUnit, _ dt: Double) {
        guard let spot = u.order else { return }
        var t = byId(u.target)
        if let tt = t, dist(tt.pos, spot) > 5 { t = nil }
        if t == nil, let seen = nearest(u, .goblin, SIM.kingSight + 1), dist(seen.pos, spot) <= 5 { t = seen }
        if let t {
            u.target = t.id
            u.state = .fight
            u.path = []
            let reach = u.type == .archer ? SIM.archerReach : SIM.reach * 1.5
            if dist(u.pos, t.pos) > reach {
                moveTo(u, t.pos, SIM.kingSpeed * 1.6, dt, free: true)
            } else {
                attack(u, t, (u.maxHp / SIM.kingHpPerStrength) * SIM.kingHitPerStrength)
            }
            return
        }
        if u.state == .fight {
            u.target = nil
            let back = findPath(from: u.pos, to: (cell(spot.x), cell(spot.y)))
            u.path = back.isEmpty ? [spot] : back
        }
        if let p = u.path.first {
            u.state = .patrol
            if moveTo(u, p, SIM.kingSpeed * 1.3, dt, free: true) { u.path.removeFirst() }
            return
        }
        u.state = .rest
    }

    /// Lính theo lệnh: đi tới điểm được chỉ rồi đứng giữ chỗ; quái tới gần thì đánh nhưng không đuổi xa
    /// khỏi chỗ được giao, đánh xong quay về.
    private func stepOrdered(_ u: SimUnit, _ dt: Double) {
        guard let spot = u.order else { return }
        let leash = u.type == .lancer ? 7.0 : 6.0
        var t = byId(u.target)
        let tp = Temper.of(u.type)
        if let tt = t, dist(tt.pos, spot) > leash { t = nil }
        if t == nil, let seen = nearest(u, .goblin, tp.sight), dist(seen.pos, spot) <= leash { t = seen }
        if u.type?.noFight == true { t = nil }
        if let t {
            fight(u, t, tp, dt)
            return
        }
        if u.pk {
            u.pk = false
            u.target = nil
            let back = findPath(from: u.pos, to: (cell(spot.x), cell(spot.y)))
            u.path = back.isEmpty ? [spot] : back
        }
        if !u.path.isEmpty {
            u.state = .patrol
            followPath(u, SIM.soldierSpeed * 1.25, dt)
            return
        }
        // Tới cờ rồi: đi tuần, canh gác quanh cột cờ.
        u.state = .rest
        u.wait -= dt
        if u.wait > 0 { return }
        u.wait = 2 + rand.next() * 3
        for _ in 0..<6 {
            let a = rand.next() * .pi * 2, r = 0.5 + rand.next() * 2.2
            let p = Pt(spot.x + cos(a) * r, spot.y + sin(a) * r * 0.7)
            if walkable(p) {
                u.path = [p]
                return
            }
        }
    }

    /// Đi tới điểm p theo đường ô (tính một lần cho mỗi đích); trả về true khi tới nơi.
    @discardableResult
    private func goTo(_ u: SimUnit, _ p: Pt, _ speed: Double, _ dt: Double) -> Bool {
        if u.goal.map({ dist($0, p) > 0.3 }) ?? true {
            u.goal = p
            u.path = findPath(from: u.pos, to: (cell(p.x), cell(p.y)))
            if let last = u.path.last, dist(last, p) > 0.05 { u.path[u.path.count - 1] = p }
            if u.path.isEmpty { u.path = [p] }
        }
        if let q = u.path.first {
            if moveTo(u, q, speed, dt, free: true) { u.path.removeFirst() }
            return false
        }
        if dist(u.pos, p) < 0.35 { return true }
        return moveTo(u, p, speed, dt, free: true)
    }

    /// Dân làng: đi tới chỗ làm, làm vài giây, mang đồ về thành; quái đánh thì đánh lại;
    /// máu thấp thì về nhà dân gần nhất hồi máu nhanh.
    private func stepVillager(_ u: SimUnit, _ dt: Double) {
        if u.inside {
            u.hp = min(u.maxHp, u.hp + u.maxHp * SIM.houseHeal * dt)
            u.wait -= dt
            if u.wait <= 0 && u.hp >= u.maxHp {
                u.inside = false
                u.state = .rest
                u.goal = nil
                u.path = []
                doorQueue.append(u.pos)
            }
            return
        }
        if u.calm >= SIM.calmAfter { u.hp = min(u.maxHp, u.hp + u.maxHp * 0.02 * dt) }
        u.working = max(0, u.working - dt)

        // Yếu thì chạy về nhà dân hồi máu.
        if u.hp < u.maxHp * 0.4 {
            let home = houses.min { dist($0, u.pos) < dist($1, u.pos) } ?? gate
            u.state = .patrol
            u.working = 0
            u.target = nil
            if goTo(u, home, SIM.villagerSpeed * 1.3, dt) {
                u.inside = true
                u.wait = 1
                doorQueue.append(home)
            }
            return
        }
        // Quái đánh mình hoặc sát bên: đánh lại.
        if let g = units.first(where: { $0.kind == .goblin && $0.state != .dead && ($0.target == u.id || dist($0.pos, u.pos) < 1.1) }) {
            u.state = .fight
            u.working = 0
            u.goal = nil
            u.path = []
            if dist(u.pos, g.pos) > SIM.reach { moveTo(u, g.pos, SIM.villagerSpeed, dt, free: true) } else { attack(u, g, SIM.villagerHit) }
            return
        }
        // Mang đồ về thành: vào cổng nộp rồi ra.
        if u.carry != nil {
            u.state = .patrol
            let drop = depots.min { dist($0, u.pos) < dist($1, u.pos) } ?? gate
            if goTo(u, drop, SIM.villagerSpeed, dt) {
                u.carry = nil
                u.inside = true
                u.wait = 0.8 + rand.next() * 0.8
                doorQueue.append(drop)
            }
            return
        }
        if u.working > 0 {
            u.state = .gather
            if u.working <= dt {
                u.carry = u.job ?? .wood
                if u.carry == .wood, let s = u.site {
                    chopHit(s)
                } else if let job = u.carry, job == .gold || job == .stone || job == .farm, let s = u.site {
                    workHit(job, s)
                }
            }
            return
        }
        guard let job = u.job else { return }
        // Săn cừu: đuổi theo con cừu gần nhất, hạ rồi mang thịt về.
        if job == .hunt && villagerSite == nil {
            var prey = byId(u.target)
            if prey?.kind != .sheep { prey = nil }
            if prey == nil { prey = nearest(u, .sheep, 30) }
            if let sheep = prey {
                u.target = sheep.id
                u.state = .patrol
                if dist(u.pos, sheep.pos) > 0.6 {
                    moveTo(u, sheep.pos, SIM.villagerSpeed * 1.2, dt, free: true)
                } else {
                    sheep.state = .dead
                    sheep.wait = 40
                    sheep.path = []
                    herdKill(sheep)
                    u.target = nil
                    u.working = SIM.workSeconds * 0.6
                    u.faceLeft = sheep.x < u.x
                }
                return
            }
        }
        let list = sites[job] ?? []
        // Giữ chỗ đã chọn; chỉ chọn lại khi chưa có hoặc đổi việc. Chọn chỗ gần nhất để khỏi đi xa.
        let site: Pt
        if let s = villagerSite {
            site = s
        } else if let kept = u.site, list.contains(where: { $0.x == kept.x && $0.y == kept.y }) {
            site = kept
        } else {
            site = list.min { dist($0, u.pos) < dist($1, u.pos) } ?? gate
            u.site = site
        }
        let spot = Pt(site.x + Double(u.id % 3 - 1) * 0.35, site.y + 0.3)
        u.state = .patrol
        if goTo(u, spot, SIM.villagerSpeed, dt) {
            u.goal = nil
            u.working = SIM.workSeconds + rand.next() * 1.5
            u.faceLeft = site.x < u.x
        }
    }

    /// Phòng thủ: lính đứng thành nhiều vòng quanh nhà chính (vòng trong 10 chỗ, mỗi vòng ngoài thêm 6 chỗ).
    private func defendPost(_ u: SimUnit) -> Pt {
        if defendOrder == nil {
            var m: [Int: Int] = [:]
            for (i, s) in units.filter({ $0.kind == .soldier && $0.state != .dead }).sorted(by: { $0.id < $1.id }).enumerated() { m[s.id] = i }
            defendOrder = m
        }
        var i = defendOrder?[u.id] ?? 0
        var ring = 0, slots = 10
        while i >= slots {
            i -= slots
            ring += 1
            slots += 6
        }
        // Tâm là giữa nhà chính; lệch pha mỗi vòng để lính vòng ngoài đứng vào khe vòng trong.
        let a = (Double(i) + (ring % 2 == 0 ? 0 : 0.5)) / Double(slots) * .pi * 2
        let rx = 2.6 + Double(ring) * 1.1, ry = 1.7 + Double(ring) * 0.8
        let c = Pt(Double(castle.col) + 0.5, Double(castle.row) - 0.2)
        return Pt(c.x + cos(a) * rx, c.y + sin(a) * ry)
    }

    /// Ô tuần tra kế tiếp: bất kỳ đâu trong lãnh thổ (đi khắp nước), xa chỗ đang đứng ít nhất 4 ô.
    private func patrolGoal(_ u: SimUnit) -> (c: Int, r: Int)? {
        if ownCells.isEmpty { return nil }
        for _ in 0..<20 {
            let p = ownCells[Int(rand.next() * Double(ownCells.count))]
            let d = hypot(Double(p.c) + 0.5 - u.x, Double(p.r) + 0.5 - u.y)
            if d >= 4 { return p }
        }
        return ownCells[Int(rand.next() * Double(ownCells.count))]
    }

    /// Vua: đánh quái tới gần thành; chiến tranh thì đứng trước cổng; lúc thường đi dạo quanh cổng
    /// hoặc lên tường thành đứng nhìn.
    private func stepKing(_ u: SimUnit, _ dt: Double, _ war: Bool) {
        if u.calm >= SIM.calmAfter { u.hp = min(u.maxHp, u.hp + u.maxHp * 0.03 * dt) }
        if let r = rally {
            u.order = nil
            u.onWall = false
            rallyStep(u, r, dt)
            return
        }
        if u.order != nil && !war {
            stepKingOrdered(u, dt)
            return
        }
        if war && u.order != nil {
            u.order = nil
            u.path = []
        }
        let g = gate
        var t = byId(u.target)
        if let tt = t, dist(tt.pos, g) > (SIM.kingRoam + 2) * 1.5 { t = nil }
        if t == nil, let seen = nearest(u, .goblin, SIM.kingSight), dist(seen.pos, g) <= SIM.kingRoam + 2 { t = seen }
        if let t {
            u.target = t.id
            u.state = .fight
            u.path = []
            u.onWall = false
            let reach = u.type == .archer ? SIM.archerReach : SIM.reach * 1.5
            if dist(u.pos, t.pos) > reach {
                moveTo(u, t.pos, SIM.kingSpeed * 1.5, dt, free: true)
            } else {
                attack(u, t, (u.maxHp / SIM.kingHpPerStrength) * SIM.kingHitPerStrength)
            }
            return
        }
        u.target = nil
        if u.state == .fight {
            u.state = .rest
            u.wait = 1
        }
        if war && u.path.isEmpty && (u.onWall || dist(u.pos, g) > 0.8) { u.path = kingRoute(u, Pt(g.x, g.y + 0.4)) }
        if let p = u.path.first {
            u.state = .patrol
            // Lên/xuống tường thành đi xuyên qua cổng (không theo ô đất).
            if moveTo(u, p, SIM.kingSpeed, dt, free: true) { u.path.removeFirst() }
            // Có vùng đệm: chỉ đổi khi đi hẳn lên/xuống tường. Nếu cờ bật tắt từng khung ở mép tường,
            // tâm đội canh nhảy giữa cổng và chân Vua, lính giật liên tục.
            if u.onWall {
                if u.y > Double(castle.row) + 1.25 || abs(u.x - g.x) > 1.7 { u.onWall = false }
            } else if u.y < Double(castle.row) + 0.7 && abs(u.x - g.x) < 1.2 {
                u.onWall = true
            }
            if u.path.isEmpty {
                u.state = .rest
                u.wait = 3 + rand.next() * 5
                u.faceLeft = rand.next() < 0.5
            }
            return
        }
        if war { return }
        u.wait -= dt
        if u.wait > 0 { return }
        // 1/3 số lần lên tường thành, còn lại đi dạo trước cổng.
        var goal: Pt
        if rand.next() < 0.34 {
            goal = Pt(g.x + (rand.next() - 0.5) * 1.8, Double(castle.row) + 0.2)
        } else {
            goal = g
            for _ in 0..<10 {
                let a = rand.next() * .pi
                let r = 0.8 + rand.next() * (SIM.kingRoam - 0.8)
                let p = Pt(g.x + cos(a) * r * 1.3, g.y + 0.2 + sin(a) * r * 0.7)
                if walkable(p) {
                    goal = p
                    break
                }
            }
        }
        u.path = kingRoute(u, goal)
    }

    /// Đường đi của Vua: lên hay xuống tường thành thì đi qua cổng.
    private func kingRoute(_ u: SimUnit, _ goal: Pt) -> [Pt] {
        let g = gate
        let goalUp = goal.y < Double(castle.row) + 0.95
        if u.onWall == goalUp { return [goal] }
        return [Pt(g.x, g.y - 0.1), goal]
    }
}
