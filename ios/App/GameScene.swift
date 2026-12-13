import GameCore
import SpriteKit
import UIKit

/// Số liệu HUD gửi sang SwiftUI 4 lần mỗi giây.
struct HUDChip: Identifiable, Equatable {
    let id: String
    let name: String
    let color: UInt32
    let viewer: Bool
    let alive: Bool
    let strength: Int
    let focused: Bool
}

struct MiniDot: Equatable {
    let code: String
    let col: Double
    let row: Double
    let color: UInt32
    let viewer: Bool
    var alive = true
}

/// Chọn quân để ra lệnh: một loại lính, tất cả lính, Vua, hoặc dân làng.
enum ArmyPick: Equatable {
    case type(SoldierType)
    case all
    case king
    case villagers

    var soldierType: SoldierType? {
        if case let .type(t) = self { return t }
        return nil
    }
}

/// Một dòng trong bảng xây dựng.
struct BuildRow: Identifiable, Equatable {
    let id: String
    let action: BuildAction
    let image: String
    let title: String
    let detail: String
    let cost: Cost?
    /// Lý do không xây / nâng được (nil = được, hoặc chỉ thiếu tài nguyên).
    let status: String?
    let enabled: Bool
    let isNew: Bool
    /// Cho bảng thăng cấp khi chạm vào công trình.
    var name = ""
    var level = 0
    var maxLevel = 1
    /// Cần thành chính đạt cấp này mới nâng được (nil = không cần).
    var needCastle: Int?
    /// Thành chính: cấp kế tiếp mở loại nhà nào.
    var unlock: String?
    var kind = BuildingKind.house
    /// Phá dỡ thì được hoàn lại bấy nhiêu (nil = không phá được: thành chính, hoặc chưa xây).
    var refund: Cost?
    /// Nhà đã bị đánh sập: mất chức năng, bảng hiện nút Sửa nhà (giá trong `cost`).
    var ruined = false
}

/// Một loại lính của nước bạn: số lượng, hàng chờ, cấp (sao), mua, nâng cấp.
struct UnitInfo: Equatable, Identifiable {
    let type: SoldierType
    var id: String { type.rawValue }
    var count = 0
    var queued = 0
    var level = 1
    /// Mua tối đa được bấy nhiêu lúc này.
    var maxTrain = 0
    var cost = Cost(0, 0)
    /// Giá nâng lên cấp kế tiếp (nil = đã tối đa).
    var upgrade: Cost?
    /// Đã có nhà luyện loại này (đủ cấp).
    var canTrain = false
    /// Có nhà luyện (để nâng cấp loại lính).
    var hasHome = false
    /// Giây luyện một lính ở nhà nhanh nhất; giây còn lại của hàng chờ.
    var seconds = 0
    var queueSeconds = 0
    /// Vì sao chưa luyện được.
    var needs: String?
    /// Chế độ của loại lính này: Chiến đấu, Bảo vệ Vua, Tuần tra.
    var mode = UnitMode.patrol
}

struct HUDSnapshot: Equatable {
    /// Lính từng loại: Kiếm sĩ, Cung thủ, Kỵ thương.
    var units: [UnitInfo] = []
    /// Còn chỗ cho bấy nhiêu lính (trừ lính đang chờ luyện).
    var room = 0
    /// Bảng xây dựng của nước bạn.
    var build: [BuildRow] = []
    var castleLevel = 1
    var myWood = 0
    var myMeat = 0
    var myGold = 0
    var myStone = 0
    /// Cấp công nghệ theo thứ tự `Tech.allCases`, và cấp thành chính của bạn.
    var techLevels: [Int] = []
    var myCastle = 1
    var statKills = 0, statLosses = 0, statGathered = 0, statWon = 0, statLost = 0
    var missionTitles: [String] = [], missionProgress: [Int] = [], missionGoals: [Int] = []
    /// Kỳ quan của bạn: -1 chưa xây, 0...100 phần trăm; và tên nước khác đang xây (nếu có).
    var wonderPct = -1
    var wonderFoe = ""
    /// Số dân từng việc (theo Job.allCases).
    var jobs = [0, 0, 0, 0, 0]
    /// Dân đang tự chia việc (ưu tiên tài nguyên ít).
    var jobsAuto = true
    var warOn = false
    var autoOn = false
    var stance = Stance.patrol
    /// Nước bạn đang gửi lính bảo vệ; nước bạn đang nhắm đánh.
    var guarding: String?
    var guardingName = ""
    var attackName = ""
    var soldierCap = 0
    /// Kiếm sĩ, cung thủ, kỵ thương của nước bạn.
    /// Số lính theo `SoldierType.allCases`: Kiếm sĩ, Cung thủ, Kỵ thương, Tu sĩ, Pháp sư, Phù thuỷ, Tiên Tri.
    var army = [0, 0, 0, 0, 0, 0, 0]
    var ordered = 0
    var villagers = 0
    var kingAlive = true
    var kingOrdered = false
    var villagersSent = false
    var pick: ArmyPick?
    /// Nhãn 3 ô đội hình (rỗng = ô trống) và ô đang chọn (-1 = không).
    var squadLabels: [String] = ["", "", ""]
    var squadActive = -1
    var canCommand = false
    /// Đang xem thuộc địa của mình: số lính đóng ở đó (để hiện nút gọi về thủ đô).
    var garrisonHere = 0
    /// Đang xem thuộc địa của mình: thanh điều khiển chuyển sang thuộc địa.
    var onColony = false
    var colonyDefend = false
    /// Thống kê quốc gia (bảng nhà chính): số nhà đã xây, số thuộc địa.
    var buildingCount = 0
    var colonyCount = 0
    /// Nước bạn đang bị đánh và còn lính ở thuộc địa.
    var rescue = 0
    /// Nước đang xem để ngoại giao / do thám (rỗng = không có) và quan hệ hiện tại.
    var foeName = ""
    var relation = ""
    var myTeam = TeamColor.blue
    var onOwnMap = false
    /// Mức zoom đang xem: 0 Bản đồ vùng game, 1 Quốc gia, 2 Vùng đất 5 nước, 3 Châu lục, 4 Toàn thế giới.
    var zoom = 0
    var chips: [HUDChip] = []
    var focusColor: UInt32 = 0xFFFFFF
    var focusAlive = true
    /// Gỗ, thịt, vàng, thợ, nhà, lính của nước đang xem.
    var res: [Int] = [0, 0, 0, 0, 0, 0]
    var timer = ""
    var barFrac = 0.0
    var barWar = false
    var barLabel = ""
    var status = ""
    var dots: [MiniDot] = []
    /// Khung đang xem trên bản đồ nhỏ (đơn vị ô châu Âu).
    var view = CGRect.zero
}

/// Cảnh chính: một trận 5 nước (port từ src/scenes/MapScene.ts). Có hai "không gian": toàn cảnh châu Âu,
/// và bản đồ riêng của từng nước (chỉ hiện một bản đồ một lúc). Camera tự động theo CameraDirector;
/// một ngón kéo để xem chỗ khác (không thu phóng).
final class GameScene: SKScene {
    /// Số điểm ảnh màn hình thật cho mỗi điểm ảnh của tranh. Số nguyên để pixel art không méo, không nhòe.
    static let pixelScale: CGFloat = 2

    var onHUD: ((HUDSnapshot) -> Void)?
    var onFlash: ((String) -> Void)?
    /// Người chơi chạm vào một công trình của mình (mã công trình) để mở bảng thăng cấp.
    var onBuildingTap: ((Int) -> Void)?
    /// Người chơi chạm vào một lính của mình (mở bảng nâng cấp loại lính).
    var onUnitTap: ((SoldierType) -> Void)?
    /// Chạm nhà chính của nước khác: mở bảng Tấn công / Bảo vệ.
    /// Chạm nhà nước khác: mã nước, tên nước, id nhà được chạm.
    var onForeignCastle: ((String, String, Int?) -> Void)?

    /// Loại nhà (và có phải nhà chính) của nước khác theo id.
    func foreignBuilding(_ code: String, _ id: Int?) -> Building? {
        guard let id else { return nil }
        return flow?.towns[code]?.buildings.first { $0.id == id }
    }
    var onBanner: ((String?, Bool) -> Void)?
    /// Tua nhanh do người chơi chọn (1, 10, 30).
    var fast = 1.0

    let europe: EuropeMap
    private let geo: EuropeGeo
    private let overview: OverviewView
    /// Số điểm ảnh màn hình cho mỗi điểm ảnh tranh ở bản đồ riêng (1 = xa nhất, 4 = cận cảnh lính).
    private var localZoom: CGFloat = GameScene.pixelScale
    private var eliminatedCodes: Set<String> = []
    /// Chủ thuộc địa đang hiện trên bản đồ (để chỉ đổi cờ khi thuộc địa đổi chủ).
    private var colonyShown: [String: String] = [:]

    private func syncColonies() {
        guard let flow, let m = match else { return }
        for (c, o) in flow.colonyOf where colonyShown[c] != o {
            colonyShown[c] = o
            overview.colonize(c, by: o)
            if let team = m.country(o)?.color { locals[c]?.becomeColony(team, owner: countryName(o)) }
        }
    }
    private var pinchOver: CGFloat = 1
    /// Giữ tay camera lâu hơn khi người chơi tự zoom.
    static let zoomHold = 45.0
    private let world = SKNode()
    private let cam = SKCameraNode()
    private let curtain = SKSpriteNode(color: SKColor(rgb: 0x0F1C24), size: CGSize(width: 4000, height: 4000))
    private(set) var locals: [String: LocalView] = [:]
    private(set) var match: MatchSetup?
    private(set) var flow: MatchFlow?
    private var director = CameraDirector()
    private var space = "europe"
    private var lastUpdate: TimeInterval?
    private var now = 0.0
    private var switching = false
    private var snap = true
    private var pathCache: [String: [(col: Int, row: Int)]] = [:]
    private var armyPath: [(col: Int, row: Int)] = []
    /// Ô của mỗi nước trên bản đồ ghép: hai nước sát ô (cạnh nhau) thì quân đi qua được.
    private var cellOf: [String: (Int, Int)] = [:]
    /// Thời gian đoàn quân đang hành quân về sau trận (nil: không có).
    private var returnElapsed: Double?
    /// Số lính từng loại của nước đánh lúc bắt đầu trận (để tính số sống sót).
    private var sentCount: [SoldierType: Int] = [:]
    private static let returnSeconds = 4.0
    private var hudTimer = 0.0
    private var patrolTimer = 0.0
    /// Hết giờ báo động (giây game) khi nước bạn bị đánh.
    private var alarmUntil = 0.0
    private var patrolStep = 0
    private var localFlag: SKNode?
    private var nextMatchAt: Double?
    private var touchStart: CGPoint?
    private var lastTouch: CGPoint?
    private var dragging = false
    /// Gốc (toạ độ kiểu web, y xuống) của bản đồ riêng từng nước trong một bản đồ lớn liền mạch.
    private var localOrigin: [String: CGPoint] = [:]
    /// Khung bao toàn bộ bản đồ lớn (toạ độ kiểu web).
    private var localBounds = CGRect.zero
    /// Giữ ngón trên một nhà của mình: đủ lâu thì nhấc nhà lên để kéo đi chỗ khác.
    private var pressId: Int?
    private var pressAt = 0.0
    private var movingId: Int?
    private static let holdToMove = 0.45
    private var focusCode: String?
    /// Lính đang chọn để ra lệnh (chạm bản đồ để đi tới).
    private(set) var pick: ArmyPick?
    /// 3 ô đội hình lưu nhanh: chạm ô trống để lưu lựa chọn lính hiện tại, chạm ô có đội để chọn lại, chạm lần nữa để xóa.
    private var squads: [ArmyPick?] = [nil, nil, nil]

    init(viewSize: CGSize) {
        // Bản đồ thế giới (dựng như bản đồ châu Âu, châu Âu trùng khít từng ô).
        europe = EuropeMap.world ?? EuropeMap.shared!
        geo = EuropeGeo(europe)
        overview = OverviewView(map: europe)
        super.init(size: viewSize)
        scaleMode = .resizeFill
        backgroundColor = SKColor(rgb: 0x47ABA9)
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        addChild(world)
        addChild(cam)
        camera = cam
        curtain.alpha = 0
        curtain.zPosition = 10_000
        cam.addChild(curtain)
        if !restoreGame() { newMatch() }
        // Thoát ra ngoài (app vào nền hoặc sắp tắt): lưu ván để lần mở sau chơi tiếp.
        for name in [UIApplication.didEnterBackgroundNotification, UIApplication.willTerminateNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.saveGame() }
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func didMove(to view: SKView) {
        view.ignoresSiblingOrder = true
        view.isMultipleTouchEnabled = true
        snap = true
        if !(view.gestureRecognizers ?? []).contains(where: { $0 is UIPinchGestureRecognizer }) {
            view.addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(pinched(_:))))
        }
    }

    private var screenScale: CGFloat { view?.contentScaleFactor ?? UIScreen.main.scale }

    // MARK: - Trận

    func newMatch() {
        let seed = UInt32.random(in: 1...UInt32.max)
        let m = createMatch(seed: seed, playable: europe.pool.map(\.code), previousViewer: match?.viewer, geo: geo)
        startMatch(m, flow: MatchFlow(setup: m, travelTiles: { [unowned self] a, b in self.pathBetween(a, b).count }, rand: Mulberry32(seed: seed ^ 0x5EED)))
    }

    /// Bắt đầu một trận (mới, hoặc đã lưu rồi mở lại): dựng bản đồ các nước, bản đồ thế giới và diễn biến `f`.
    private func startMatch(_ m: MatchSetup, flow f: MatchFlow) {
        // Đánh sập từ ngoài vào trong: nhà xa nhà chính nhất sập trước (theo bản đồ riêng).
        f.buildingDistance = { [weak self] code, id in self?.locals[code]?.distanceFromCastle(id) ?? 0 }
        // Nước máy mỗi ván một tính cách, liên tục đi đánh chiếm.
        f.botAggression = true
        f.randomEvents = true
        colonyShown = f.colonyOf
        match = m
        nextMatchAt = nil
        onBanner?(nil, false)
        for lv in locals.values { lv.root.removeFromParent() }
        locals = [:]
        for mc in m.countries {
            let title = mc.goblin ? "Goblin" : (europe.info(mc.code)?.name ?? mc.code)
            if let lv = LocalView(code: mc.code, name: title, color: mc.color, viewer: mc.code == m.viewer) {
                // Máy: Kỵ thương đi săn, Cung thủ bảo vệ Vua, Kiếm sĩ tuần tra.
                if mc.code != m.viewer { lv.sim.modes = [.lancer: .fight, .archer: .guardKing] }
                locals[mc.code] = lv
            }
        }
        layoutLocals(m)
        overview.applyMatch(m)
        overview.resetFog()
        overview.exploreCountry(m.viewer)
        eliminatedCodes = Set(f.eliminated)
        for c in f.eliminated {
            if let owner = f.colonyOf[c] {
                overview.colonize(c, by: owner)
                if let team = m.country(owner)?.color { locals[c]?.becomeColony(team, owner: countryName(owner)) }
            } else {
                overview.eliminate(c)
                locals[c]?.eliminate()
            }
        }
        armyPath = []
        pick = nil
        flow = f
        director = CameraDirector()
        space = ""
        snap = true
        if let lv = locals[m.viewer] { enter(CamFrame(space: m.viewer, center: localCenter(lv), scale: localScale)) }
        if let b = f.battle { spawnArmy(b) }
        pushHUD()
    }

    // MARK: - Lưu ván

    /// File lưu ván đang chơi (trong Application Support của app).
    private static var saveURL: URL? {
        try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("tiny-swords-aoe-save.json")
    }

    /// Lưu ván đang chạy. Gọi khi app vào nền (thoát ra ngoài). Trận đã kết thúc thì xoá file lưu.
    func saveGame() {
        guard let url = Self.saveURL else { return }
        guard let flow, flow.phase != .over else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        if let data = try? JSONEncoder().encode(flow.snapshot()) {
            try? data.write(to: url, options: .atomic)
        }
    }

    /// Mở lại ván đã lưu, chạy tiếp đúng chỗ đang dừng. Trả về false nếu không có ván nào để mở.
    private func restoreGame() -> Bool {
        guard let url = Self.saveURL, let data = try? Data(contentsOf: url),
              let snap = try? JSONDecoder().decode(MatchSnapshot.self, from: data) else { return false }
        let f = MatchFlow(restoring: snap, travelTiles: { [unowned self] a, b in self.pathBetween(a, b).count })
        startMatch(snap.setup, flow: f)
        return true
    }

    private func countryName(_ code: String) -> String {
        if code == match?.goblin { return "Goblin" }
        return europe.info(code)?.name ?? code
    }

    /// Ghép bản đồ riêng của các nước thành một bản đồ lớn theo đúng biên giới: nước nào giáp nước nào thì ô của
    /// hai nước sát cạnh nhau, nên quân đi qua biên là đi qua đúng chỗ giáp. Nước không giáp nước nào đã đặt thì
    /// đặt ô trống gần hướng thủ đô.
    private func layoutLocals(_ m: MatchSetup) {
        localOrigin = [:]
        cellOf = [:]
        guard let me = europe.info(m.viewer)?.capital else { return }
        let cw = locals.values.map(\.width).max() ?? 1, ch = locals.values.map(\.height).max() ?? 1
        func key(_ x: Int, _ y: Int) -> Int { (y + 50) * 100 + (x + 50) }
        func cap(_ c: String) -> (col: Int, row: Int)? { europe.info(c)?.capital }
        let codes = m.countries.map(\.code).filter { $0 != m.viewer && locals[$0] != nil }
        var cells: [String: (Int, Int)] = [m.viewer: (0, 0)]
        var taken: Set<Int> = [key(0, 0)]
        // Lan từ viewer: nước giáp nước đã đặt thì đặt vào ô sát cạnh đó, ưu tiên ô đúng hướng thủ đô.
        var placed = [m.viewer]
        var qi = 0
        while qi < placed.count {
            let c = placed[qi]
            qi += 1
            guard let cc = cells[c], let capC = cap(c) else { continue }
            for n in codes where cells[n] == nil && geo.adjacent(c, n) {
                guard let capN = cap(n) else { continue }
                let vx = Double(capN.col - capC.col), vy = Double(capN.row - capC.row)
                let vl = max(0.001, hypot(vx, vy))
                var best: (cell: (Int, Int), score: Double)?
                for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                    let x = cc.0 + dx, y = cc.1 + dy
                    if taken.contains(key(x, y)) { continue }
                    let score = -(Double(dx) * vx + Double(dy) * vy) / vl
                    if best == nil || score < best!.score { best = ((x, y), score) }
                }
                if let b = best {
                    cells[n] = b.cell
                    taken.insert(key(b.cell.0, b.cell.1))
                    placed.append(n)
                }
            }
        }
        // Nước không giáp nước nào đã đặt: ô trống gần hướng thủ đô (như trước).
        for code in codes where cells[code] == nil {
            guard let c = cap(code) else { continue }
            let dx = Double(c.col - me.col), dy = Double(c.row - me.row)
            let d = max(0.001, hypot(dx, dy))
            var best: (cell: (Int, Int), score: Double)?
            for cy in -3...3 {
                for cx in -3...3 where !taken.contains(key(cx, cy)) && (cx, cy) != (0, 0) {
                    let len = hypot(Double(cx), Double(cy))
                    let cos = (Double(cx) * dx + Double(cy) * dy) / (len * d)
                    let touching = cells.values.contains { abs($0.0 - cx) + abs($0.1 - cy) == 1 }
                    let score = (1 - cos) * 2 + (len - 1) * 0.6 + (touching ? 0 : 1)
                    if best == nil || score < best!.score { best = ((cx, cy), score) }
                }
            }
            if let b = best {
                cells[code] = b.cell
                taken.insert(key(b.cell.0, b.cell.1))
            }
        }
        cellOf = cells
        var bounds: CGRect?
        for (code, cell) in cells {
            guard let lv = locals[code] else { continue }
            let o = CGPoint(x: CGFloat(cell.0) * cw + (cw - lv.width) / 2, y: CGFloat(cell.1) * ch + (ch - lv.height) / 2)
            localOrigin[code] = o
            lv.root.position = CGPoint(x: o.x, y: -o.y)
            let r = CGRect(x: o.x, y: o.y, width: lv.width, height: lv.height)
            bounds = bounds.map { $0.union(r) } ?? r
        }
        localBounds = bounds ?? .zero
    }

    /// Khung một nước trong bản đồ lớn (toạ độ cảnh SpriteKit).
    private func localRect(_ code: String) -> CGRect? {
        guard let lv = locals[code], let o = localOrigin[code] else { return nil }
        return CGRect(x: o.x, y: -o.y - lv.height, width: lv.width, height: lv.height)
    }

    private func pathBetween(_ a: String, _ b: String) -> [(col: Int, row: Int)] {
        let key = "\(a)>\(b)"
        if let p = pathCache[key] { return p }
        guard let ia = europe.info(a), let ib = europe.info(b) else { return [] }
        // Quân chỉ đi trên đất của hai nước đang đánh nhau (không xuyên nước thứ ba).
        let both: (Int, Int) -> Bool = { [europe] c, r in europe.countryAt(c, r) == ia.index || europe.countryAt(c, r) == ib.index }
        let p = europe.findPath(from: ia.capital, to: ib.capital, within: both) ?? europe.findPath(from: ia.capital, to: ib.capital) ?? [ia.capital, ib.capital]
        pathCache[key] = p
        return p
    }

    /// Vua đi xa: hình 👑 chạy trên bản đồ thế giới theo đường giữa hai thủ đô.
    private func updateKingMarker() {
        guard let flow, let me = match?.viewer, let t = flow.kingTrip else { overview.hideKing(); return }
        switch t.phase {
        case .out: overview.showKing(path: pathBetween(t.from, t.dest), progress: t.progress)
        case .back: overview.showKing(path: pathBetween(t.dest, me), progress: t.progress)
        case .there: overview.showKing(path: pathBetween(t.dest, t.dest), progress: 1)
        }
    }

    private func kingMessage(_ msg: String, _ code: String) -> String {
        msg.replacingOccurrences(of: code, with: countryName(code))
    }

    /// Không chọn gì: chạm bản đồ là cắm cờ cho Vua. Trả về true nếu đã xử lý.
    private func kingFlagTap(_ sp: CGPoint) -> Bool {
        guard let m = match, let flow, flow.alive.contains(m.viewer), flow.phase != .over else { return false }
        let sent = { (msg: String) in msg.contains("hành quân") || msg.contains("đổi hướng") }
        if space == "europe" {
            let p = overview.root.convert(sp, from: self)
            let c = Int(floor(p.x / OverviewView.px)), r = Int(floor(-p.y / OverviewView.px))
            guard let code = overview.map.code(at: c, r) else { onFlash?("👑 Chạm vào một nước để cắm cờ cho Vua"); return true }
            let msg = flow.sendKing(to: code)
            if sent(msg) { overview.plantFlag(at: p) }
            onFlash?(kingMessage(msg, code))
            pushHUD()
            return true
        }
        if space == m.viewer {
            guard let lv = locals[m.viewer] else { return false }
            if flow.kingTrip != nil {
                onFlash?(flow.recallKing())
                pushHUD()
                return true
            }
            if flow.kingAway(m.viewer) { onFlash?("👑 Vua đang dẫn quân đi đánh"); return true }
            if lv.commandKing(at: lv.root.convert(sp, from: self)) {
                director.takeManual(.country(m.viewer))
            } else {
                onFlash?("Vua không tới được chỗ đó")
            }
            return true
        }
        guard locals[space] != nil else { return false }
        let msg = flow.sendKing(to: space)
        if sent(msg) { dropFlag(in: space, at: sp) }
        onFlash?(kingMessage(msg, space))
        pushHUD()
        return true
    }

    // MARK: - Vòng lặp

    override func update(_ currentTime: TimeInterval) {
        let dt = min(0.1, lastUpdate.map { currentTime - $0 } ?? 0)
        lastUpdate = currentTime
        now += dt
        if let at = nextMatchAt, now >= at { newMatch() }
        guard let flow else { return }
        // Đang có trận: đúng tốc độ bạn chọn (tối đa x1), không bị nhân với tốc độ cuối ván.
        let battling = flow.battle != nil
        let speed = battling ? min(fast, 1.0) : fast
        for e in flow.advance(dt * speed, unscaled: battling) { handle(e) }
        if let me = match?.viewer { flow.ringOn = locals[me]?.sim.ringEnabled ?? false }
        updateArmy()
        updateReturn(dt)
        updateKingMarker()
        overview.tickFog(dt)
        // Quái Goblin đang cướp phá: số quái trên bản đồ theo số quái còn lại.
        for band in flow.bands { locals[band.target]?.sim.trimRaiders(to: Int(band.count.rounded(.up))) }
        checkHold()
        let simDt = min(0.5, dt * speed * (battling ? 1 : flow.timeScale))
        let viewRect = CGRect(x: cam.position.x - size.width * cam.xScale / 2, y: cam.position.y - size.height * cam.yScale / 2,
                              width: size.width * cam.xScale, height: size.height * cam.yScale)
        for (code, lv) in locals {
            // Lính đi đánh (100%) hay đi bảo vệ nước khác (1/3) thì không ở nhà.
            // Lính đang đi đánh (bên tấn công) hay 1/3 đi bảo vệ nước khác thì không ở nhà.
            var home = stationedEconomy(code)
            if flow.colonyOf[code] == nil {
                let army = flow.homeArmy(code)
                for t in SoldierType.allCases { home.add(t, min(home.count(t), army[t] ?? 0) - home.count(t)) }
            }
            lv.setSoldiers(home, town: flow.towns[code])
            lv.kingAway = flow.kingAway(code)
            if let t = flow.kingTrip, t.phase == .there, t.dest == code, let me = match?.viewer, code != me, let mine = locals[me]?.sim,
               let color = match?.country(me)?.color {
                lv.guest = (color, mine.king?.type ?? .warrior, flow.towns[me]?.kingStars ?? 1, mine.ringEnabled)
            } else if lv.guest != nil {
                lv.guest = nil
            }
            lv.sim.defend = flow.colonyOf[code] != nil ? flow.colonyDefend.contains(code) : flow.posture(code) == .defend
            lv.sim.ringForced = code != match?.viewer || (flow.battle.map { ($0.attacker == code || $0.defender == code) && $0.fighting } ?? false)
            // Bị đánh: mọi lính và Vua kéo tới chỗ đang bị đánh, đánh tới cùng.
            if let b = flow.battle, b.defender == code, b.fighting, flow.alive.contains(code) {
                lv.sim.rally = lv.battleFocus(b)
            } else if lv.sim.rally != nil {
                lv.sim.rally = nil
            }
            // Quân nước bạn sang bảo vệ: đứng canh cạnh thành nước được bảo vệ.
            var allies: [(TeamColor, Int)] = []
            for (helper, target) in flow.guards where target == code && flow.alive.contains(helper) {
                if let c = match?.countries.first(where: { $0.code == helper }) {
                    allies.append((c.color, min(9, max(1, (flow.economy[helper]?.soldiers ?? 0) / 3))))
                }
            }
            lv.setAllies(allies.sorted { $0.0.rawValue < $1.0.rawValue })
            if let t = flow.towns[code] { lv.syncTown(t) }
            lv.setStrength(flow.strength[code] ?? 0)
            let war = flow.battle.map { ($0.attacker == code || $0.defender == code) && $0.fighting } ?? false
            var sel: ((SoldierType) -> Bool)?
            if lv.viewer || flow.colonyOf[code] == match?.viewer, let p = pick { sel = { t in p == .all || p == .type(t) } }
            lv.kingPicked = lv.viewer && (pick == .king || pick == .all)
            lv.villagersPicked = (lv.viewer || flow.colonyOf[code] == match?.viewer) && pick == .villagers
            if flow.colonyOf[code] != nil {
                var ce = Economy()
                ce.workers = flow.colonyWorkers(code)
                lv.setVillagers(ce.jobs())
            } else {
                lv.setVillagers(flow.economy[code]?.jobs() ?? [:])
            }
            // Thịt lính mang về từ quái.
            let meat = lv.sim.takeMeat()
            if meat > 0 { flow.grant(code, meat: Double(meat)) }
            lv.update(simDt, war: war, visible: locals[space] != nil && (localRect(code)?.intersects(viewRect.insetBy(dx: -200, dy: -200)) ?? false), now: now, selected: sel)
        }
        // Bản đồ lớn liền mạch: nước đang xem là nước có tâm màn hình.
        if locals[space] != nil {
            if let code = locals.keys.first(where: { localRect($0)?.contains(cam.position) ?? false }), code != space {
                space = code
                focusCode = code
            }
        }
        if let target = director.update(dt, flow) { steer(target, dt) }
        if space == "europe" {
            overview.fit(camScale: cam.xScale)
            let w = size.width * cam.xScale, h = size.height * cam.yScale
            overview.updateDetail(view: CGRect(x: cam.position.x - w / 2, y: cam.position.y - h / 2, width: w, height: h),
                                  camScale: cam.xScale, screenScale: screenScale)
        }
        patrolRound(dt * speed)
        hudTimer += dt
        if hudTimer >= 0.25 {
            hudTimer = 0
            pushHUD()
        }
    }

    private func handle(_ e: FlowEvent) {
        switch e {
        case let .mindControl(by, at, count):
            locals[at]?.mindWave(count: count, ours: by == at)
            onFlash?("🔮 Tiên Tri \(countryName(by)) thôi miên \(count) lính địch")
        case .war:
            onFlash?("Hết giờ chuẩn bị · Chiến tranh bắt đầu!")
            Sound.shared.play("horn")
        case let .battle(b):
            // Nước máy đánh nhau: báo tin để bạn thấy các nước đang đánh nhau.
            if b.attacker != match?.viewer, b.defender != match?.viewer {
                onFlash?("⚔️ \(countryName(b.attacker)) đánh \(countryName(b.defender))")
            }
            if let me = match?.viewer, b.defender != me, flow?.colonyOf[b.defender] == me {
                alarmUntil = now + 30
                onFlash?("⚠️ \(countryName(b.attacker)) đang tấn công thuộc địa \(countryName(b.defender)) của bạn!")
            }
            if b.defender == match?.viewer {
                alarmUntil = now + 60
                let away = flow?.colonies.filter { flow?.colonyOf[$0] == b.defender }.reduce(0) { $0 + (flow?.stationed($1).values.reduce(0, +) ?? 0) } ?? 0
                onFlash?("⚠️ \(countryName(b.attacker)) đang tấn công nước bạn!" + (away > 0 ? " Còn \(away) lính ở thuộc địa: bấm 🛡️ Cứu viện" : ""))
            }
            spawnArmy(b)
            director.onBattle()
            if b.attacker == match?.viewer || b.defender == match?.viewer {
                Sound.shared.play("horn", volume: 0.8)
            }
        case let .battleEnd(b, result):
            overview.endMarch()
            locals[b.defender]?.endBattle(result)
            locals[b.defender]?.clearDamage()
            let route = armyPath
            let adjacent = linked(b.attacker, b.defender)
            // Lính đi đánh còn sống quay về nhà; trên bản đồ thế giới đoàn quân hành quân về theo đường cũ.
            if let home = flow?.homeArmy(b.attacker) {
                locals[b.attacker]?.recallArmy(home: home, toward: adjacent ? marchDir(b) : nil)
            }
            let back = survivors(b)
            if let att = match?.country(b.attacker), route.count > 1, back.values.reduce(0, +) > 0 {
                overview.beginMarch(att.color, Array(route.reversed()), force: back)
                returnElapsed = 0
            }
            armyPath = []
            switch result {
            case .conquered where b.defender == match?.goblin:
                // Nước Goblin không bị loại: tin báo ở sự kiện goblinFell.
                break
            case .conquered where eliminatedCodes.contains(b.defender):
                // Thuộc địa bị chiếm qua tay chủ khác.
                syncColonies()
                onFlash?("🏴 \(countryName(b.attacker)) chiếm thuộc địa \(countryName(b.defender))")
            case .conquered:
                eliminatedCodes.insert(b.defender)
                syncColonies()
                onFlash?("\(countryName(b.attacker)) giết Vua, đánh sập hết nhà · \(countryName(b.defender)) thành thuộc địa của \(countryName(b.attacker))")
            case .repelled:
                onFlash?("\(countryName(b.defender)) đánh lui quân \(countryName(b.attacker))")
            case let .raided(loot):
                onFlash?("\(countryName(b.attacker)) cướp của \(countryName(b.defender)) \(Int(loot.total)) tài nguyên")
            case let .struck(kind):
                onFlash?("\(countryName(b.attacker)) đánh sập \(kind.title) của \(countryName(b.defender)) · kéo quân về")
            }
        case let .goblinFell(by, reward):
            if let g = match?.goblin { locals[g]?.resetTown() }
            onFlash?("\(countryName(by)) đánh bại Goblin · nhận \(Int(reward.wood)) gỗ, \(Int(reward.meat)) thịt, \(Int(reward.gold)) vàng, \(Int(reward.stone)) đá · Goblin xây lại từ đầu")
        case let .goblinBand(band):
            locals[band.target]?.goblinRaid(min(Config.goblinBandMax, band.start))
            if band.target == match?.viewer { onFlash?("👹 \(band.start) quái Goblin kéo tới cướp phá nước bạn!") }
        case let .diplomacy(msg):
            onFlash?(msg)
        case let .frenzyStart(f):
            for (_, lv) in locals { lv.sim.addFrenzy(mult: f.mult, cap: Config.frenzyVisualMax) }
            onFlash?("🔥 GOBLIN CUỒNG NỘ ×\(f.mult)! Quái và sức mạnh nhân \(f.mult) lần ở mọi nước · hạ 1 quái nhận 10–100 tài nguyên")
        case let .frenzyEnd(f):
            for (_, lv) in locals { lv.sim.clearFrenzy() }
            if let me = match?.viewer {
                onFlash?("Goblin cuồng nộ lắng xuống · nước bạn mất \(f.lost[me] ?? 0) lính, hạ \(f.slain[me] ?? 0) quái, nhận \(Int(f.loot[me] ?? 0)) tài nguyên")
            }
        case let .goblinBandEnd(band):
            locals[band.target]?.sim.trimRaiders(to: nil)
            if band.target == match?.viewer { onFlash?("Quái Goblin rút đi · nước bạn mất \(band.kills) lính") }
        case let .speedup(f, reason):
            onFlash?(reason == .overtime ? "Hết giờ · tua nhanh x\(Int(f)) tới khi còn 1 nước" : "Nước của bạn đã thua · tua nhanh x\(Int(f))")
        case let .over(winner, viewerWon):
            Sound.shared.play(viewerWon ? "victory" : "defeat")
            overview.endMarch()
            for lv in locals.values { lv.clearBattle() }
            var summary = ""
            if let m = match, let flow {
                let st = flow.nationStats(m.viewer)
                summary = "\n📊 Hạ \(Int(st.kills)) lính · mất \(Int(st.losses)) · thắng \(st.battlesWon)/thua \(st.battlesLost) trận · khai thác \(Amount.short(Int(st.gathered)))"
            }
            onBanner?((viewerWon ? "🏆 BẠN THẮNG!\n\(countryName(winner)) là nước cuối cùng" : "\(countryName(winner)) thắng trận\nBạn thua") + summary, viewerWon)
            nextMatchAt = now + 8
        }
        pushHUD()
    }

    /// Hướng từ thủ đô nước đánh tới thủ đô nước bị đánh (trên bản đồ châu Âu).
    private func marchDir(_ b: Battle) -> (Double, Double)? {
        guard let a = europe.info(b.attacker)?.capital, let d = europe.info(b.defender)?.capital else { return nil }
        return (Double(d.col - a.col), Double(d.row - a.row))
    }

    private func spawnArmy(_ b: Battle) {
        guard let m = match, let att = m.country(b.attacker) else { return }
        armyPath = pathBetween(b.attacker, b.defender)
        returnElapsed = nil
        let force = b.force.mapValues { Int($0.rounded()) }
        sentCount = Dictionary(uniqueKeysWithValues: SoldierType.allCases.map { ($0, flow?.economy[b.attacker]?.count($0) ?? 0) })
        overview.beginMarch(att.color, armyPath, force: force, king: b.kingLeads ? (locals[b.attacker]?.sim.king?.type ?? .warrior) : nil,
                            caption: "⚔️ \(countryName(b.attacker)) → \(countryName(b.defender))")
        // Hai nước sát nhau: lính đi bộ ra mép bản đồ phía nước địch. Không sát: đi bộ về thành mình rồi biến.
        locals[b.attacker]?.dispatch(force: force, toward: linked(b.attacker, b.defender) ? marchDir(b) : nil)
        if let a = europe.info(b.attacker)?.capital, let d = europe.info(b.defender)?.capital {
            let defense = flow?.homeArmy(b.defender).values.reduce(0, +) ?? 0
            locals[b.defender]?.beginBattle(attacker: att.color, from: (Double(a.col - d.col), Double(a.row - d.row)), force: force,
                                            kingType: b.kingLeads ? (locals[b.attacker]?.sim.king?.type ?? .warrior) : nil, defense: defense)
        }
    }

    /// Hai nước đặt sát ô trên bản đồ ghép (cạnh chung): quân đi qua được giữa hai bản đồ.
    private func linked(_ a: String, _ b: String) -> Bool {
        guard let p = cellOf[a], let q = cellOf[b] else { return false }
        return abs(p.0 - q.0) + abs(p.1 - q.1) == 1
    }

    /// Lính sống sót của nước đánh: số đem đi trừ số đã mất (kinh tế nước đó giảm đúng bằng lính chết).
    private func survivors(_ b: Battle) -> [SoldierType: Int] {
        guard let e = flow?.economy[b.attacker] else { return [:] }
        var out: [SoldierType: Int] = [:]
        for t in SoldierType.allCases {
            let lost = max(0, (sentCount[t] ?? 0) - e.count(t))
            out[t] = max(0, Int((b.force[t] ?? 0).rounded()) - lost)
        }
        return out
    }

    /// Đoàn quân hành quân về trên bản đồ thế giới sau trận, đi ngược đường đã đi.
    private func updateReturn(_ dt: Double) {
        guard let t0 = returnElapsed else { return }
        let t = t0 + dt
        let p = min(1, t / Self.returnSeconds)
        overview.updateMarch(lead: p * Double(max(0, overview.marchLength - 1)), marching: p < 1)
        if p >= 1 {
            overview.endMarch()
            returnElapsed = nil
        } else {
            returnElapsed = t
        }
    }

    /// Vị trí quân theo tiến độ lượt đánh trong MatchFlow (tự nhanh lên khi game tăng tốc).
    private func updateArmy() {
        guard let b = flow?.battle, !armyPath.isEmpty else { return }
        let marching = b.elapsed < b.landing
        let lead = min(1, b.elapsed / max(b.landing, 0.001)) * Double(armyPath.count - 1)
        overview.updateMarch(lead: lead, marching: marching)
        locals[b.defender]?.updateBattle(b, defenseLeft: flow?.homeArmy(b.defender).values.reduce(0, +) ?? 0, now: now)
    }

    // MARK: - Camera

    private struct CamFrame {
        let space: String
        let center: CGPoint
        /// nil = bản đồ riêng, giữ đúng tỉ lệ điểm ảnh (sắc nét).
        let scale: CGFloat?
    }

    private func localCenter(_ lv: LocalView) -> CGPoint {
        let o = localOrigin[lv.code] ?? .zero
        return CGPoint(x: o.x + lv.castlePos.x, y: -(o.y + lv.castlePos.y + 64))
    }

    private func fitScale(_ w: CGFloat, _ h: CGFloat) -> CGFloat {
        max(w / max(1, size.width), h / max(1, size.height))
    }

    private func camFrame(for target: CameraTarget) -> CamFrame? {
        switch target {
        case .overview:
            // Vùng đất của 5 nước trong trận.
            guard let m = match else { return nil }
            var c0 = Int.max, r0 = Int.max, c1 = Int.min, r1 = Int.min
            for mc in m.countries {
                guard let b = europe.info(mc.code)?.bounds else { continue }
                c0 = min(c0, b.col0); r0 = min(r0, b.row0); c1 = max(c1, b.col1); r1 = max(r1, b.row1)
            }
            guard c0 <= c1 else { return nil }
            return mapFrame(c0 - 3, r0 - 3, c1 + 3, r1 + 3)
        case .world:
            return CamFrame(space: "europe", center: CGPoint(x: overview.width / 2, y: -overview.height / 2),
                            scale: fitScale(overview.width, overview.height))
        case let .continent(code):
            let cap = playableCapitals[code]
                ?? europe.info(code).map { europe.lonLat(x: Double($0.capital.col), y: Double($0.capital.row)) }
                ?? (lon: 10, lat: 50)
            let k = Continent.of(lon: cap.lon, lat: cap.lat)
            let a = europe.point(lon: k.lon0, lat: k.lat1), b = europe.point(lon: k.lon1, lat: k.lat0)
            return mapFrame(Int(a.x), Int(a.y), Int(b.x), Int(b.y))
        case let .nation(code):
            guard let b = europe.info(code)?.bounds else { return nil }
            return mapFrame(b.col0 - 2, b.row0 - 2, b.col1 + 2, b.row1 + 2)
        case .battle:
            guard let b = flow?.battle else { return nil }
            // Luôn nhìn bản đồ riêng của nước bị đánh: quân thủ tập hợp trước thành rồi giao chiến.
            if let lv = locals[b.defender] { return CamFrame(space: b.defender, center: localCenter(lv), scale: localScale) }
            return nil
        case let .country(code):
            if let lv = locals[code] { return CamFrame(space: code, center: localCenter(lv), scale: localScale) }
            return camFrame(for: .nation(code))
        }
    }

    private func steer(_ target: CameraTarget, _ dt: Double) {
        guard !switching, let f = camFrame(for: target) else { return }
        switch target {
        case let .country(code): focusCode = code
        case .battle: focusCode = flow?.battle?.defender
        case .overview, .world: focusCode = nil
        case let .nation(code), let .continent(code): focusCode = code
        }
        if f.space != space && locals[f.space] != nil && locals[space] != nil {
            // Cùng bản đồ lớn: camera lướt sang, không cần màn mờ.
        } else if f.space != space {
            if snap {
                snap = false
                enter(f)
                return
            }
            switching = true
            curtain.run(.sequence([
                .fadeIn(withDuration: 0.22),
                .run { [weak self] in self?.enter(f) },
                .fadeOut(withDuration: 0.26),
                .run { [weak self] in self?.switching = false },
            ]))
            return
        }
        let k = snap ? 1 : CGFloat(1 - exp(-dt * 2.2))
        snap = false
        let p = cam.position
        cam.position = CGPoint(x: p.x + (f.center.x - p.x) * k, y: p.y + (f.center.y - p.y) * k)
        if let s = f.scale {
            let z = exp(log(cam.xScale) + (log(s) - log(cam.xScale)) * k)
            cam.setScale(z)
        }
        clampCamera()
    }

    private func enter(_ f: CamFrame) {
        setSpace(f.space)
        cam.setScale(f.scale ?? localScale)
        cam.position = f.center
        clampCamera()
    }

    /// Chỉ hiện một không gian (toàn cảnh hoặc một bản đồ riêng) cho nhẹ máy.
    private func setSpace(_ s: String) {
        guard s != space else { return }
        let wasLocal = locals[space] != nil
        space = s
        if locals[s] != nil && wasLocal { return }
        world.removeAllChildren()
        backgroundColor = SKColor(rgb: 0x47ABA9)
        if locals[s] != nil {
            // Cả 5 nước cùng nằm trên một bản đồ lớn (SpriteKit tự bỏ qua phần ngoài màn hình).
            for lv in locals.values { world.addChild(lv.root) }
        } else {
            backgroundColor = SKColor(rgb: 0x2C6F86)
            world.addChild(overview.root)
            overview.fit(camScale: cam.xScale)
        }
    }

    private var spaceSize: CGSize {
        if let lv = locals[space] { return CGSize(width: lv.width, height: lv.height) }
        return CGSize(width: overview.width, height: overview.height)
    }

    private func clampCamera() {
        let w = size.width * cam.xScale / 2, h = size.height * cam.yScale / 2
        // Bản đồ riêng: khung cả bản đồ lớn ghép 5 nước. Toàn cảnh: cả bản đồ thế giới.
        let r = locals[space] != nil ? CGRect(x: localBounds.minX, y: -localBounds.maxY, width: localBounds.width, height: localBounds.height)
                                     : CGRect(x: 0, y: -spaceSize.height, width: spaceSize.width, height: spaceSize.height)
        var p = cam.position
        p.x = r.width > 2 * w ? min(max(p.x, r.minX + w), r.maxX - w) : r.midX
        p.y = r.height > 2 * h ? min(max(p.y, r.minY + h), r.maxY - h) : r.midY
        if locals[space] != nil {
            // Làm tròn theo điểm ảnh màn hình để hình không rung khi kéo.
            let step = cam.xScale / screenScale
            p = CGPoint(x: (p.x / step).rounded() * step, y: (p.y / step).rounded() * step)
        }
        cam.position = p
    }

    override func didChangeSize(_ oldSize: CGSize) {
        guard cam.parent != nil else { return }
        if locals[space] != nil { cam.setScale(localScale) }
        clampCamera()
    }

    // MARK: - Nút trên HUD

    func showOverview() { director.takeManual(.overview) }

    func focus(_ code: String) { director.takeManual(.country(code)) }
    /// Các nước còn sống (bài thử `-demo monkey`).
    var aliveCodes: [String] { flow?.alive.sorted() ?? [] }

    // MARK: - Xây dựng, ra lệnh cho lính

    /// Lính đang đứng ở chỗ `code` (thuộc địa: lính đóng ở đó; thủ đô: kho trừ lính đóng ở thuộc địa).
    private func stationedEconomy(_ code: String) -> Economy {
        var e = Economy()
        guard let flow else { return e }
        let st = flow.stationed(code)
        for t in SoldierType.allCases { e.add(t, st[t] ?? 0) }
        return e
    }

    /// Nước nhận lệnh xây / luyện: nước đang xem nếu là thuộc địa của mình, không thì chính mình.
    /// Thuộc địa dùng kho nước chính nên tiền và lính vẫn là của mình.
    /// Bản đồ `code` do bạn điều khiển: nước bạn hoặc thuộc địa của bạn.
    private func controlCode(_ code: String) -> String? {
        guard let m = match, let flow else { return nil }
        return code == m.viewer || flow.colonyOf[code] == m.viewer ? code : nil
    }

    private var buildTarget: String? {
        guard let m = match, let flow else { return nil }
        if let f = focusCode, f != m.viewer, flow.colonyOf[f] == m.viewer { return f }
        return m.viewer
    }

    /// Người chơi bấm xây / nâng cấp. Trả về câu báo kết quả.
    func perform(_ action: BuildAction) -> String? {
        guard let target = buildTarget, let flow, let b = flow.perform(target, action) else { return nil }
        pushHUD()
        return b.level == 1 ? "Đã xây \(b.kind.title)" : "\(b.kind.title) lên cấp \(b.level)"
    }

    /// Mua `count` lính loại `type` ở nhà luyện. Trả về câu báo.
    func train(_ type: SoldierType, _ count: Int) -> String? {
        guard let target = buildTarget, let flow else { return nil }
        let n = flow.train(target, type, count: count)
        pushHUD()
        guard n > 0 else { return "Chưa mua được \(type.title)" }
        let sec = Int((flow.towns[target]?.queueSeconds(type) ?? 0).rounded(.up))
        return "Đã mua \(n) \(type.title) · xong sau \(sec) giây"
    }

    /// Nâng cấp cả loại lính (mọi lính loại đó, cả lính luyện sau).
    func research(_ type: SoldierType) -> String? {
        guard let m = match, let flow, let l = flow.research(m.viewer, type) else { return nil }
        if let lv = locals[m.viewer] { lv.setSoldiers(stationedEconomy(m.viewer), town: flow.towns[m.viewer]) }
        pushHUD()
        return "Mọi \(type.title) lên \(l) sao"
    }

    /// Chọn lính (chạm lại đúng loại đang chọn thì bỏ chọn). Chọn thì camera về bản đồ nước bạn.
    func select(_ p: ArmyPick?) {
        pick = p == pick ? nil : p
        // Chọn lính: ở lại bản đồ đang xem nếu là của bạn (nước chính hay thuộc địa), không kéo về thủ đô.
        if pick != nil, let m = match { director.takeManual(.country(controlCode(space) ?? m.viewer)) }
        pushHUD()
    }

    /// Chụp ảnh kiểm tra trên CI: mã thành chính của nước bạn (mở bảng thăng cấp).
    var viewerCastleId: Int? {
        guard let m = match else { return nil }
        return flow?.towns[m.viewer]?.buildings.first { $0.kind == .castle }?.id
    }

    /// Chụp ảnh kiểm tra trên CI: chọn tất cả lính và cho đi tới một chỗ cạnh thành.
    func demoCommand() {
        guard let m = match, let lv = locals[m.viewer] else { return }
        pick = .all
        let cap = lv.map.capital
        for (dc, dr) in [(4, 4), (-4, 4), (3, 6), (-3, 6), (0, 6)] where lv.map.walkable(cap.col + dc, cap.row + dr) {
            if lv.command(nil, at: CGPoint(x: CGFloat(cap.col + dc) * 64 + 32, y: -(CGFloat(cap.row + dr) * 64 + 32))) > 0 { break }
        }
        pushHUD()
    }

    /// Ảnh kiểm tra: nước bạn có quân, bật thế Tấn công (hoặc Cướp, Phòng thủ).
    func demoArmy(_ st: Stance) {
        guard let m = match, let flow else { return }
        _ = gift()
        flow.addSoldiers(m.viewer, .warrior, 14)
        flow.addSoldiers(m.viewer, .archer, 8)
        flow.addSoldiers(m.viewer, .lancer, 4)
        flow.addSoldiers(m.viewer, .mage, 3)
        flow.addSoldiers(m.viewer, .monk, 2)
        flow.perform(m.viewer, .build(.storage))
        _ = setStance(st)
    }

    /// Ảnh kiểm tra: Tu sĩ, Pháp sư nước bạn đánh toán quái Goblin sang cướp phá (lửa trời, vòng hồi máu).
    func demoSpells() {
        guard let m = match, let flow else { return }
        flow.addSoldiers(m.viewer, .warrior, 4)
        flow.addSoldiers(m.viewer, .monk, 3)
        flow.addSoldiers(m.viewer, .mage, 4)
        locals[m.viewer]?.sim.modes[.mage] = .fight
        locals[m.viewer]?.sim.modes[.warrior] = .fight
        if let g = m.goblin {
            flow.addSoldiers(g, .warrior, 16)
            for e in flow.sendGoblinBand(to: m.viewer) { handle(e) }
        }
        director.takeManual(.country(m.viewer))
        pushHUD()
    }

    /// Ảnh kiểm tra: nước Goblin đã xây nhà, có quái; `raid` thì gửi một toán quái sang nước bạn.
    func demoGoblin(raid: Bool) {
        guard let m = match, let flow, let g = m.goblin else { return }
        flow.grant(g, wood: 5000, meat: 5000, gold: 2000, stone: 2000)
        for k in [BuildingKind.barracks, .archery, .house, .storage, .tower, .monastery] { flow.perform(g, .build(k)) }
        flow.addSoldiers(g, .warrior, 12)
        flow.addSoldiers(g, .archer, 4)
        flow.addSoldiers(g, .lancer, 4)
        if raid {
            flow.addSoldiers(m.viewer, .warrior, 4)
            flow.addSoldiers(m.viewer, .archer, 2)
            for e in flow.sendGoblinBand(to: m.viewer) { handle(e) }
            director.takeManual(.country(m.viewer))
        } else {
            director.takeManual(.country(g))
        }
        pushHUD()
    }

    /// Đang có trận thì đưa camera tới nước bị đánh (để chụp ảnh trận).
    func demoWatchBattle() -> Bool {
        guard let b = flow?.battle, b.fighting else { return false }
        director.takeManual(.country(b.defender))
        return true
    }

    /// Ảnh kiểm tra: nhấc một nhà dân lên để thấy lưới chỗ đặt.
    func demoMove() {
        guard let m = match, let lv = locals[m.viewer], let t = flow?.towns[m.viewer],
              let h = t.buildings.first(where: { $0.kind == .house }), lv.beginMove(h.id) else { return }
        movingId = h.id
        let c = lv.castlePos
        lv.dragMove(h.id, to: CGPoint(x: c.x + 260, y: -(c.y + 120)))
    }

    /// Lính đang chọn thôi theo lệnh, về tuần tra.
    func releasePick() {
        guard let m = match, let lv = locals[m.viewer] else { return }
        switch pick {
        case .king?: lv.sim.releaseKing()
        case .villagers?: lv.freeVillagers()
        case .all?:
            lv.sim.release(nil)
            lv.sim.releaseKing()
        default: lv.sim.release(pick?.soldierType)
        }
        lv.clearMarker()
        pick = nil
        pushHUD()
    }

    /// Quà thử nghiệm: +1000 gỗ, +1000 thịt, +500 vàng, +500 đá cho nước bạn.
    /// Hướng từ thủ đô nước `a` tới thủ đô nước `b` trên bản đồ châu Âu.
    private func capitalDir(_ a: String, _ b: String) -> (Double, Double)? {
        guard let p = europe.info(a)?.capital, let q = europe.info(b)?.capital else { return nil }
        return (Double(q.col - p.col), Double(q.row - p.row))
    }

    /// Lính đi giữa thủ đô và thuộc địa như kéo quân: đi bộ ra mép bản đồ nước đi, đoàn quân hành quân trên bản đồ
    /// thế giới (nếu đang rảnh), rồi vào từ mép bản đồ nước đến và đi vào thành.
    private func moveTroops(_ force: [SoldierType: Int], from: String, to: String) {
        let link = linked(from, to)
        locals[from]?.sendHome(force, toward: link ? capitalDir(from, to) : nil)
        locals[to]?.arrive(force, from: link ? capitalDir(to, from) : nil)
        // Đoàn quân trên bản đồ thế giới (một đoàn một lúc: đang có trận hoặc đoàn khác thì bỏ qua hình).
        guard flow?.battle == nil, returnElapsed == nil, armyPath.isEmpty,
              let color = match?.country(colonyOwnerForColor(from, to))?.color else { return }
        let path = pathBetween(from, to)
        guard path.count > 1 else { return }
        overview.beginMarch(color, path, force: force)
        returnElapsed = 0
    }

    /// Màu đoàn quân: màu nước chủ (thủ đô) của cặp thủ đô - thuộc địa.
    private func colonyOwnerForColor(_ a: String, _ b: String) -> String {
        flow?.colonyOf[a] ?? flow?.colonyOf[b] ?? a
    }

    /// Gọi lính đóng ở thuộc địa đang xem về thủ đô: lính đi bộ ra mép bản đồ thuộc địa phía thủ đô,
    /// rồi vào từ mép bản đồ thủ đô phía thuộc địa và đi về thành.
    func squadTap(_ i: Int) -> String? {
        guard squads.indices.contains(i) else { return nil }
        if let saved = squads[i] {
            if pick == saved {
                squads[i] = nil
                pushHUD()
                return "Đã xóa đội \(i + 1)"
            }
            select(saved)
            return "Chọn đội \(i + 1)"
        }
        guard let p = pick else { return "Chọn lính trước rồi chạm ô để lưu đội" }
        squads[i] = p
        pushHUD()
        return "Đã lưu đội \(i + 1)"
    }

    private func squadName(_ p: ArmyPick?) -> String {
        switch p {
        case nil: return ""
        case .all?: return "Tất cả"
        case .king?: return "Vua"
        case .villagers?: return "Dân"
        case let .type(t)?: return t.title
        }
    }

    func buildWonder() -> String? {
        guard let m = match, let flow else { return nil }
        guard (flow.towns[m.viewer]?.castleLevel ?? 1) >= Config.wonderCastle else { return "Cần thành chính cấp \(Config.wonderCastle) để xây Kỳ quan" }
        guard flow.startWonder(m.viewer) else { return "Không đủ tài nguyên hoặc đã xây rồi" }
        pushHUD()
        return "🏛️ Bắt đầu xây Kỳ quan: giữ thủ đô \(Int(Config.wonderSeconds / 60)) phút để thắng!"
    }

    func researchTech(_ t: Tech) -> String? {
        guard let m = match, let flow else { return nil }
        let next = flow.techLevel(m.viewer, t) + 1
        guard next <= Tech.maxLevel else { return "\(t.title) đã tối đa" }
        guard (flow.towns[m.viewer]?.castleLevel ?? 1) >= Tech.needsCastle(level: next) else { return "Cần thành chính cấp \(Tech.needsCastle(level: next))" }
        guard flow.researchTech(m.viewer, t) != nil else { return "Không đủ tài nguyên" }
        pushHUD()
        return "\(t.icon) \(t.title) lên cấp \(next)"
    }

    /// Nước đang xem (khác nước mình, còn sống, không phải Goblin / thuộc địa): đối tượng của ngoại giao và do thám.
    private var foeCode: String? {
        guard let m = match, let flow, let f = focusCode, f != m.viewer, flow.alive.contains(f), f != flow.setup.goblin else { return nil }
        return f
    }

    /// Do thám nước đang xem: tốn vàng, hiện quân số, nhà, Vua, thành, tài nguyên.
    func scoutFoe() -> String? {
        guard let m = match, let flow, let f = foeCode else { return "Chọn một nước khác để do thám (chạm vào nước đó)" }
        guard let i = flow.scout(by: m.viewer, target: f) else { return "Cần \(Int(Config.scoutGold)) vàng để do thám" }
        pushHUD()
        let army = SoldierType.allCases.compactMap { t -> String? in
            let n = i.army[t] ?? 0
            return n > 0 ? "\(n) \(t.title)" : nil
        }.joined(separator: ", ")
        return "🔍 \(countryName(f)): \(i.total) lính (\(army.isEmpty ? "không có" : army)) · \(i.houses) nhà (\(i.ruined) sập) · Vua \(i.kingStars)★ · thành cấp \(i.castleLevel) · kho \(i.wood) gỗ, \(i.meat) thịt, \(i.gold) vàng, \(i.stone) đá"
    }

    func proposeTreaty(_ kind: TreatyKind) -> String? {
        guard let m = match, let flow, let f = foeCode else { return "Chọn một nước khác (chạm vào nước đó)" }
        switch flow.propose(from: m.viewer, to: f, kind: kind) {
        case .accepted:
            pushHUD()
            return kind == .truce ? "🕊️ \(countryName(f)) đồng ý hòa hoãn 5 phút" : "🤝 \(countryName(f)) trở thành đồng minh"
        case let .refused(why): return "❌ " + why
        }
    }

    func demandTribute() -> String? {
        guard let m = match, let flow, let f = foeCode else { return "Chọn một nước khác (chạm vào nước đó)" }
        switch flow.demandTribute(from: m.viewer, to: f) {
        case .accepted: pushHUD(); return "💰 \(countryName(f)) chịu nộp cống 5 phút"
        case let .refused(why): return "❌ " + why
        }
    }

    func breakTreatyFoe() -> String? {
        guard let m = match, let flow, let f = foeCode else { return nil }
        guard flow.breakTreaty(m.viewer, f) else { return "Không có hiệp ước nào" }
        pushHUD()
        return "💢 Đã hủy hiệp ước với \(countryName(f))"
    }

    /// Cứu viện: gọi toàn bộ lính đóng ở mọi thuộc địa về thủ đô.
    func rescueAll() -> String? {
        guard let m = match, let flow else { return nil }
        let moved = flow.recallAllGarrisons(m.viewer)
        guard !moved.isEmpty else { return "Không có lính đóng ở thuộc địa" }
        var n = 0
        for (c, force) in moved { moveTroops(force, from: c, to: m.viewer); n += force.values.reduce(0, +) }
        pushHUD()
        return "🛡️ Cứu viện: \(n) lính từ \(moved.count) thuộc địa về thủ đô"
    }

    func recallColonyTroops() -> String? {
        guard let m = match, let flow, let c = buildTarget, c != m.viewer, let owner = flow.colonyOf[c] else { return nil }
        let moved = flow.recallGarrison(c)
        let n = moved.values.reduce(0, +)
        guard n > 0 else { return "\(countryName(c)) không có lính đóng" }
        moveTroops(moved, from: c, to: owner)
        pushHUD()
        return "🏃 \(n) lính từ \(countryName(c)) đi bộ về thủ đô \(countryName(owner))"
    }

    /// Bật / tắt chế độ Bảo vệ của thuộc địa đang xem.
    func toggleColonyDefend() -> String? {
        guard let m = match, let flow, let c = buildTarget, c != m.viewer, flow.colonyOf[c] == m.viewer else { return nil }
        let on = !flow.colonyDefend.contains(c)
        flow.setColonyDefend(c, on)
        pushHUD()
        return on ? "🛡 \(countryName(c)): lính đóng đứng thủ quanh thành, thủ mạnh hơn" : "\(countryName(c)): lính đi tuần như thường"
    }

    func gift() -> String? {
        guard let m = match, let flow, flow.alive.contains(m.viewer) else { return nil }
        flow.grant(m.viewer, wood: 1000, meat: 1000, gold: 500, stone: 500)
        pushHUD()
        return "🎁 +1000 gỗ, +1000 thịt, +500 vàng, +500 đá"
    }

    /// Đổi chế độ cho cả một loại lính của nước bạn.
    func setMode(_ type: SoldierType, _ mode: UnitMode) -> String? {
        guard let m = match, let lv = locals[m.viewer] else { return nil }
        lv.sim.modes[type] = mode
        pushHUD()
        return "\(type.title): \(mode.title)"
    }

    /// Chia việc cho dân làng nước bạn.
    func setJobs(_ plan: [Job: Int]?) {
        guard let m = match, let flow else { return }
        flow.setJobs(m.viewer, plan)
        pushHUD()
    }

    /// Đổi thế trận nước bạn (nút ⚔️). `target`: nước bị chọn để tấn công.
    /// `useSelected`: chỉ mang các loại lính đang chọn (không chọn thì kéo 100% lính).
    func setStance(_ st: Stance, target: String? = nil, useSelected: Bool = false, building: Int? = nil) -> String? {
        guard let m = match, let flow, flow.alive.contains(m.viewer), flow.phase != .over else { return nil }
        let types = useSelected ? pickedTypes : nil
        flow.setStance(m.viewer, st, target: target, types: types, building: building)
        pushHUD()
        let who = types.map { t in t.count == 3 ? "toàn bộ lính" : t.map(\.title).sorted().joined(separator: ", ") } ?? "toàn bộ lính"
        if st == .attack, let building, let target, let k = flow.towns[target]?.buildings.first(where: { $0.id == building })?.kind {
            return "⚔️ Vua dẫn \(who) đánh sập \(k.title) của \(countryName(target)) rồi kéo quân về"
        }
        switch st {
        case .auto: return "🤖 Chiến tranh · khi bật chiến tranh thì đánh phá nước khác, từ ngoài vào trong"
        case .attack: return "⚔️ Vua dẫn \(who) đánh \(target.map(countryName) ?? "nước gần nhất") · giết Vua, phá nhà chính"
        case .raid: return "💰 Vua dẫn \(who) đi cướp \(target.map(countryName) ?? "nước gần nhất") · phá nhà kho, mang tài nguyên về"
        case .patrol: return "🚩 Tuần tra · lính đi khắp đất nước"
        case .defend: return "🛡 Phòng thủ · lính đứng nhiều vòng quanh nhà chính, thủ mạnh hơn"
        }
    }

    /// Các loại lính đang chọn (nil = chưa chọn lính nào, hoặc chỉ chọn Vua / dân).
    var pickedTypes: Set<SoldierType>? {
        switch pick {
        case .all?: return Set(SoldierType.allCases)
        case let .type(t)?: return [t]
        default: return nil
        }
    }

    /// Tuần tra: khi bật, cứ mỗi 40 giây một nửa lính thủ đô đi sang một thuộc địa, lượt sau lính thuộc địa đó về thủ đô;
    /// lần lượt qua từng thuộc địa nên lính đi khắp cả nước (thủ đô và thuộc địa).
    private func patrolRound(_ dt: Double) {
        guard let m = match, let flow, flow.phase != .over, flow.battle == nil, flow.alive.contains(m.viewer),
              flow.stance(m.viewer) == .patrol else { patrolTimer = 0; return }
        let mine = flow.colonies.filter { flow.colonyOf[$0] == m.viewer }
        guard !mine.isEmpty else { return }
        patrolTimer += dt
        guard patrolTimer >= 40 else { return }
        patrolTimer = 0
        let c = mine[(patrolStep / 2) % mine.count]
        if patrolStep % 2 == 0 {
            let moved = flow.stationGarrison(c, types: Set(SoldierType.allCases.filter { $0 != .prophet }), share: 0.5)
            if moved.values.reduce(0, +) > 0 { moveTroops(moved, from: m.viewer, to: c) }
        } else {
            let moved = flow.recallGarrison(c)
            if moved.values.reduce(0, +) > 0 { moveTroops(moved, from: c, to: m.viewer) }
        }
        patrolStep += 1
        pushHUD()
    }

    /// Cờ cắm tại chỗ chạm trên bản đồ riêng của một nước (một cờ một lúc, tự tắt sau 30 giây).
    private func dropFlag(in code: String, at sp: CGPoint) {
        guard let lv = locals[code] else { return }
        localFlag?.removeFromParent()
        let l = SKLabelNode(text: "🚩")
        l.fontSize = 44
        l.position = lv.root.convert(sp, from: self)
        l.zPosition = 9000
        lv.root.addChild(l)
        l.setScale(0.2)
        l.run(.sequence([.scale(to: 1.2, duration: 0.15), .scale(to: 1, duration: 0.1), .wait(forDuration: 30), .fadeOut(withDuration: 0.5), .removeFromParent()]))
        localFlag = l
    }

    /// Cắm cờ trên bản đồ thế giới: lính đang chọn đi tới nước `code`.
    /// Nước địch: đánh nước đó (giết Vua, phá nhà chính). Thuộc địa của mình: lính ở thủ đô sang đứng bảo vệ.
    func plantFlag(_ code: String, at p: CGPoint?) -> String? {
        guard let m = match, let flow, let types = pickedTypes, flow.alive.contains(m.viewer) else { return nil }
        if code == m.viewer { return "🚩 Đây là nước của bạn, chạm nước khác hoặc thuộc địa" }
        if flow.colonyOf[code] == m.viewer {
            let moved = flow.stationGarrison(code, types: types)
            let n = moved.values.reduce(0, +)
            guard n > 0 else { return "🚩 Thủ đô không còn lính loại này để đưa sang \(countryName(code))" }
            if let p { overview.plantFlag(at: p) }
            moveTroops(moved, from: m.viewer, to: code)
            pushHUD()
            return "🚩 \(n) lính sang đứng bảo vệ thuộc địa \(countryName(code))"
        }
        // Thuộc địa của nước khác đánh chiếm lại được như nước thường.
        guard flow.alive.contains(code) || flow.colonyOf[code] != nil else { return "🚩 Nước này không có trong ván hoặc đã bị diệt" }
        if let p { overview.plantFlag(at: p) }
        return setStance(.attack, target: code, useSelected: true)
    }

    /// Gửi 1/3 lính sang bảo vệ nước `code` (nil = gọi về).
    func protect(_ code: String?) -> String? {
        guard let m = match, let flow, flow.alive.contains(m.viewer) else { return nil }
        flow.setGuard(m.viewer, code)
        pushHUD()
        return code.map { "🛡 Gửi 1/3 lính sang bảo vệ \(countryName($0))" } ?? "Gọi lính bảo vệ về nước"
    }

    /// Bật / tắt chế độ chiến tranh của nước bạn.
    func toggleWar() -> String? {
        guard let m = match, let flow, flow.alive.contains(m.viewer), flow.phase != .over else { return nil }
        let on = !flow.warOn
        flow.setWar(on)
        pushHUD()
        return on ? "⚔️ Chiến tranh bật: các nước Chiến tranh đánh phá nhau, từ ngoài vào trong" : "Tắt chiến tranh: không đánh nhau mới nữa"
    }

    /// Bật / tắt Tự động của nước bạn: nước bạn tự chơi như máy, bạn vẫn can thiệp được.
    func toggleAuto() -> String? {
        guard let m = match, let flow, flow.alive.contains(m.viewer), flow.phase != .over else { return nil }
        let on = !flow.viewerAuto
        flow.setViewerAuto(on)
        pushHUD()
        return on ? "🤖 Tự động bật: nước bạn tự xây, luyện lính và đánh như máy; bạn vẫn can thiệp được" : "🤖 Tự động tắt: bạn tự điều khiển nước mình"
    }

    /// Về nước mình (camera về bản đồ nước bạn).
    func goHome() {
        guard let m = match else { return }
        director.takeManual(.country(m.viewer))
    }

    /// Phá dỡ công trình của nước bạn, hoàn lại tài nguyên.
    func demolish(_ id: Int) -> String? {
        guard let m = match, let flow else { return nil }
        let kind = flow.towns[m.viewer]?.buildings.first { $0.id == id }?.kind
        guard let c = flow.demolish(m.viewer, id) else { return nil }
        if let t = flow.towns[m.viewer] { locals[m.viewer]?.syncTown(t, demolished: true) }
        pushHUD()
        return "Đã phá \(kind?.title ?? "công trình") · hoàn lại \(c.wood) gỗ, \(c.meat) thịt"
    }

    // MARK: - Zoom 4 cấp: Lính, Nước (bản đồ riêng), Vùng (châu Âu), Thế giới

    private var localScale: CGFloat { screenScale / localZoom }
    private var worldMaxScale: CGFloat { fitScale(overview.width, overview.height) }

    /// Khung camera vừa một vùng ô trên bản đồ thế giới.
    private func mapFrame(_ c0: Int, _ r0: Int, _ c1: Int, _ r1: Int) -> CamFrame {
        let px = OverviewView.px
        let w = CGFloat(c1 - c0 + 1) * px, h = CGFloat(r1 - r0 + 1) * px
        return CamFrame(space: "europe", center: CGPoint(x: CGFloat(c0 + c1 + 1) / 2 * px, y: -CGFloat(r0 + r1 + 1) / 2 * px),
                        scale: min(worldMaxScale, max(0.6, fitScale(w, h))))
    }

    /// Khoảng zoom được trong không gian đang xem.
    private func zoomRange() -> (lo: CGFloat, hi: CGFloat) {
        if locals[space] != nil { return (screenScale / 4, screenScale / 1) }
        return (0.6, worldMaxScale)
    }

    /// Nước đang xem để zoom quanh nó.
    private var zoomCode: String {
        if let c = focusCode, europe.info(c) != nil { return c }
        return match?.viewer ?? "FRA"
    }

    static let zoomNames = ["Bản đồ vùng game", "Quốc gia", "Vùng đất 5 nước", "Châu lục", "Toàn thế giới"]

    private func zoomTarget(_ level: Int) -> CameraTarget {
        switch level {
        case 0: return .country(zoomCode)
        case 1: return .nation(zoomCode)
        case 2: return .overview
        case 3: return .continent(zoomCode)
        default: return .world
        }
    }

    /// Mức zoom hiện tại: bản đồ riêng = 0; trên bản đồ thế giới lấy mức có tỉ lệ gần nhất.
    var zoomLevel: Int {
        if locals[space] != nil { return 0 }
        var best = (level: 4, d: CGFloat.infinity)
        for level in 1...4 {
            guard let f = camFrame(for: zoomTarget(level)), let sc = f.scale else { continue }
            let d = abs(log(cam.xScale) - log(sc))
            if d < best.d { best = (level, d) }
        }
        return best.level
    }

    @objc private func pinched(_ g: UIPinchGestureRecognizer) {
        guard let view else { return }
        switch g.state {
        case .began:
            pinchOver = 1
            dragging = true
            director.takeManual(nil, hold: GameScene.zoomHold)
        case .changed:
            break
        default:
            return
        }
        let f = g.scale
        g.scale = 1
        guard !switching, f > 0 else { return }
        director.takeManual(nil, hold: GameScene.zoomHold)
        let (lo, hi) = zoomRange()
        var s = cam.xScale / f
        if s > hi {
            pinchOver *= s / hi
            s = hi
        } else if s < lo {
            pinchOver *= s / lo
            s = lo
        } else {
            pinchOver = 1
        }
        zoomCamera(to: s, anchor: g.location(in: view))
        if pinchOver > 1.3 {
            pinchOver = 1
            zoomOutSpace()
        } else if pinchOver < 1 / 1.3 {
            pinchOver = 1
            zoomInSpace()
        }
    }

    /// Đổi tỉ lệ camera, giữ nguyên điểm dưới hai ngón tay.
    private func zoomCamera(to s: CGFloat, anchor: CGPoint) {
        let before = convertPoint(fromView: anchor)
        cam.setScale(s)
        if locals[space] != nil { localZoom = screenScale / s }
        let after = convertPoint(fromView: anchor)
        cam.position.x += before.x - after.x
        cam.position.y += before.y - after.y
        clampCamera()
        if space == "europe" { overview.fit(camScale: s) }
    }

    /// Zoom ra quá giới hạn ở bản đồ riêng: sang bản đồ thế giới, khung quốc gia.
    private func zoomOutSpace() {
        guard locals[space] != nil, let f = camFrame(for: .nation(space)) else { return }
        fade(f)
    }

    /// Zoom vào quá giới hạn trên bản đồ thế giới: vào bản đồ riêng của nước trong trận gần giữa màn hình nhất.
    private func zoomInSpace() {
        guard space == "europe", let m = match else { return }
        let c = Double(cam.position.x / OverviewView.px), r = Double(-cam.position.y / OverviewView.px)
        var best: (code: String, d: Double)?
        for mc in m.countries where locals[mc.code] != nil {
            guard let info = europe.info(mc.code) else { continue }
            let b = info.bounds
            let inside = Double(b.col0) <= c && c <= Double(b.col1 + 1) && Double(b.row0) <= r && r <= Double(b.row1 + 1)
            let d = inside ? 0 : hypot(Double(info.capital.col) - c, Double(info.capital.row) - r)
            if d < 14 && (best == nil || d < best!.d) { best = (mc.code, d) }
        }
        guard let code = best?.code, let lv = locals[code] else { return }
        localZoom = 1.2
        focusCode = code
        fade(CamFrame(space: code, center: localCenter(lv), scale: localScale))
    }

    /// Chuyển không gian có màn mờ.
    private func fade(_ f: CamFrame) {
        guard !switching else { return }
        switching = true
        curtain.run(.sequence([
            .fadeIn(withDuration: 0.18),
            .run { [weak self] in self?.enter(f) },
            .fadeOut(withDuration: 0.22),
            .run { [weak self] in self?.switching = false },
        ]))
    }

    /// Nhảy tới một mức zoom (kính lúp trên bản đồ nhỏ).
    func zoomTo(_ level: Int) {
        let level = max(0, min(4, level))
        if level == 0 {
            localZoom = GameScene.pixelScale
            if locals[space] != nil {
                cam.setScale(localScale)
                clampCamera()
            }
        }
        director.takeManual(zoomTarget(level), hold: GameScene.zoomHold)
        pushHUD()
    }

    /// Kính lúp: +1 = zoom ra một mức, -1 = zoom vào một mức.
    func zoomStep(_ d: Int) { zoomTo(zoomLevel + d) }

    // MARK: - Kéo một ngón

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchStart = touches.first?.location(in: view)
        lastTouch = touchStart
        dragging = false
        pressId = nil
        if (event?.allTouches?.count ?? 1) == 1, pick == nil, let t = touches.first, let m = match, space == m.viewer,
           flow?.alive.contains(m.viewer) == true, let lv = locals[m.viewer],
           let id = lv.buildingId(at: t.location(in: lv.root)) {
            pressId = id
            pressAt = now
        }
    }

    /// Gọi mỗi khung: giữ đủ lâu trên một nhà thì nhấc nhà lên.
    private func checkHold() {
        guard movingId == nil, let id = pressId, !dragging, now - pressAt >= GameScene.holdToMove,
              let m = match, let lv = locals[m.viewer], lv.beginMove(id) else { return }
        movingId = id
        pressId = nil
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let id = movingId, let t = touches.first, let m = match, let lv = locals[m.viewer] {
            lv.dragMove(id, to: t.location(in: lv.root))
            return
        }
        guard let t = touches.first, let last = lastTouch, let start = touchStart, !switching else { return }
        let p = t.location(in: view)
        // Chỉ tính là kéo khi ngón tay đi đủ xa, tránh camera giật khi chỉ chạm.
        if !dragging && abs(p.x - start.x) + abs(p.y - start.y) < 10 { return }
        if !dragging {
            dragging = true
            pressId = nil
            director.takeManual(nil, hold: space == "europe" ? GameScene.zoomHold : CameraDirector.manualHold)
        }
        cam.position.x -= (p.x - last.x) * cam.xScale
        cam.position.y += (p.y - last.y) * cam.yScale
        lastTouch = p
        clampCamera()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        pressId = nil
        if let id = movingId {
            movingId = nil
            if let t = touches.first, let m = match, let lv = locals[m.viewer], !lv.endMove(id, at: t.location(in: lv.root)) {
                onFlash?("Không đặt nhà ở đó được")
            }
            touchStart = nil
            lastTouch = nil
            dragging = false
            return
        }
        if !dragging, !switching, touches.count == 1, (event?.allTouches?.count ?? 1) == 1, let t = touches.first, let v = view {
            tap(at: t.location(in: v))
        }
        touchStart = nil
        lastTouch = nil
        dragging = false
    }

    /// Một lần chạm (không kéo) tại điểm `vp` trên màn hình. Tách riêng để bài thử `-demo monkey` gọi được.
    func tap(at vp: CGPoint) {
        let sp = convertPoint(fromView: vp)
        // Bản đồ thế giới, không chọn gì: cắm cờ cho Vua hành quân.
        if space == "europe", pick == nil { _ = kingFlagTap(sp); return }
        // Bản đồ thế giới, đang chọn lính: chạm một nước để cắm cờ.
        if space == "europe", pickedTypes != nil, let m = match, flow?.alive.contains(m.viewer) == true {
            let p = overview.root.convert(sp, from: self)
            let c = Int(floor(p.x / OverviewView.px)), r = Int(floor(-p.y / OverviewView.px))
            guard let code = overview.map.code(at: c, r) else { onFlash?("🚩 Chạm vào một nước để cắm cờ"); return }
            if let msg = plantFlag(code, at: p) { onFlash?(msg) }
            return
        }
        // Đang chọn lính và xem bản đồ riêng của thuộc địa / nước khác: chạm vào đó cũng là cắm cờ (đóng quân / đánh).
        if pickedTypes != nil, let m = match, space != m.viewer, locals[space] != nil, flow?.alive.contains(m.viewer) == true {
            if let msg = plantFlag(space, at: nil) { onFlash?(msg); if msg.contains("sang đứng bảo vệ") || msg.hasPrefix("⚔️") { dropFlag(in: space, at: sp) } }
            return
        }
        // Chạm (không kéo) khi đang chọn lính, trên bản đồ nước bạn: lính đi tới chỗ chạm.
        if let p = pick, let m = match, let ctl = controlCode(space),
           flow?.alive.contains(m.viewer) == true, let lv = locals[ctl] {
            let at = lv.root.convert(sp, from: self)
            let ok: Bool
            switch p {
            case .king: ok = flow?.kingAway(m.viewer) != true && lv.commandKing(at: at)
            case .villagers: ok = lv.sendVillagers(at: at)
            default: ok = lv.command(p.soldierType, at: at) > 0
            }
            if ok {
                director.takeManual(.country(ctl))
            } else {
                onFlash?(p == .villagers ? "Dân không tới được chỗ đó" : "Không tới được chỗ đó")
            }
        } else if pick == nil, let m = match, let ctl = controlCode(space),
                  flow?.alive.contains(m.viewer) == true, let lv = locals[ctl], let id = lv.buildingId(at: lv.root.convert(sp, from: self)) {
            // Chạm vào công trình của mình: mở bảng thăng cấp.
            onBuildingTap?(id)
        } else if pick == nil, let m = match, let ctl = controlCode(space),
                  flow?.alive.contains(m.viewer) == true, let lv = locals[ctl], let type = lv.soldierType(at: lv.root.convert(sp, from: self)) {
            // Chạm vào lính của mình: mở bảng nâng cấp loại lính đó.
            onUnitTap?(type)
        } else if pick == nil || pickedTypes != nil, let m = match, controlCode(space) == nil,
                  flow?.alive.contains(space) == true || flow?.colonyOf[space] != nil, flow?.alive.contains(m.viewer) == true, let lv = locals[space],
                  lv.buildingId(at: lv.root.convert(sp, from: self)) != nil {
            // Chạm công trình nước khác (có hoặc không chọn lính): Tấn công, Cướp hoặc Bảo vệ nước đó.
            onForeignCastle?(space, countryName(space), lv.buildingId(at: lv.root.convert(sp, from: self)))
        } else if pick == nil {
            // Không chọn gì: chạm chỗ trống là cắm cờ cho Vua.
            _ = kingFlagTap(sp)
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        pressId = nil
        if let id = movingId, let m = match { locals[m.viewer]?.cancelMove(id) }
        movingId = nil
        touchStart = nil
        lastTouch = nil
        dragging = false
    }

    // MARK: - HUD

    private func buildRow(_ o: BuildOffer, _ t: Town, _ color: TeamColor) -> BuildRow {
        let next = o.level + 1
        var detail = o.kind.role
        if o.kind.trains {
            let now = "Luyện 1 lính mất \(String(format: "%g", Town.spawnInterval(max(1, o.level)))) giây"
            detail = o.kind == .barracks ? "\(now) · từ cấp 2 luyện thêm Kỵ thương" : now
            if o.level > 0 && next <= o.kind.maxLevel { detail += " · cấp \(next): \(String(format: "%g", Town.spawnInterval(next))) giây" }
        } else if o.kind == .castle {
            detail = "Mua lính không giới hạn · mỗi cấp mở loại nhà mới, mỗi loại xây được số nhà bằng cấp Thành"
        }
        // Mọi loại nhà (trừ thành chính) ghi số đã xây / tối đa, ví dụ "Doanh trại 1/3".
        let built = o.kind == .castle ? "" : " \(t.count(o.kind))/\(max(t.count(o.kind), t.maxCount(o.kind)))"
        if o.level > 0 && o.kind != .castle { detail += " · đã xây\(built)" }
        var status: String?
        switch o.block {
        case .maxed: status = "Cấp tối đa"
        case let .needCastle(n): status = "Cần Thành chính cấp \(n)"
        case .limit: status = "Đủ nhà · lên cấp Thành để xây thêm"
        case .closed: status = "Không xây được nữa"
        case .resources, .none: status = nil
        }
        var title = o.level == 0 ? "\(o.kind.title)\(built)" : "\(o.kind.title) · Cấp \(o.level)/\(o.kind.maxLevel)"
        if o.ruined {
            title = "\(o.kind.title) · SẬP"
            detail = "Nhà đã bị đánh sập: mất chức năng cho tới khi sửa (tốn một nửa giá xây, giữ nguyên cấp \(o.level))"
            status = nil
        }
        let id: String
        switch o.action {
        case let .build(k): id = "new-\(k.rawValue)-\(o.block == .limit ? "limit" : "ok")"
        case let .upgrade(i): id = "b\(i)"
        }
        var row = BuildRow(id: id, action: o.action, image: LocalView.buildingImage(o.kind, max(1, o.level), color), title: title, detail: detail,
                           cost: o.block == .maxed ? nil : o.cost, status: status, enabled: o.block == nil, isNew: o.level == 0)
        row.kind = o.kind
        row.name = o.level == 0 ? title : o.kind.title
        if o.ruined {
            row.ruined = true
        }
        row.level = o.level
        row.maxLevel = o.kind.maxLevel
        if case let .needCastle(n) = o.block { row.needCastle = n }
        if o.kind != .castle, o.level > 0, !o.ruined {
            let spent = (1...o.level).compactMap { o.kind.cost(level: $0) }
            row.refund = Cost(spent.reduce(0) { $0 + $1.wood }, spent.reduce(0) { $0 + $1.meat })
        }
        if o.kind == .castle, next <= o.kind.maxLevel {
            row.unlock = BuildingKind.unlocked(at: next).map(\.title).joined(separator: ", ")
        }
        return row
    }

    private func clock(_ sec: Double) -> String {
        let s = Int(sec)
        return "\(s / 60):\(String(format: "%02d", s % 60))"
    }

    private func pushHUD() {
        guard let m = match, let flow else { return }
        var h = HUDSnapshot()
        let focus = focusCode.flatMap { m.country($0) != nil ? $0 : nil } ?? m.viewer
        h.chips = m.countries.map { mc in
            HUDChip(id: mc.code, name: countryName(mc.code), color: mc.color.rgb, viewer: mc.code == m.viewer,
                    alive: flow.alive.contains(mc.code), strength: Int((flow.strength[mc.code] ?? 0).rounded()), focused: mc.code == focus)
        }
        let fc = m.country(focus)
        h.focusColor = fc?.color.rgb ?? 0xFFFFFF
        h.focusAlive = flow.alive.contains(focus)
        let e = flow.economy[focus] ?? Economy()
        h.res = [Int(e.wood), Int(e.meat), Int(e.gold), e.workers, e.houses, e.soldiers]
        let boost = flow.timeScale > 1 ? " ⏩x\(Int(flow.timeScale))" : ""
        switch flow.phase {
        case .prep:
            h.timer = "⏳\(clock(flow.time))\(boost)"
            h.barFrac = 1 - flow.prepRemaining / Config.prepSeconds
            h.barLabel = "CHUẨN BỊ: gom tài nguyên, xây dựng"
        case .war:
            h.timer = "⚔\(clock(flow.time))\(boost)"
            h.barFrac = 1 - flow.remaining / Config.matchSeconds
            h.barWar = true
            h.barLabel = "CHIẾN TRANH · còn \(flow.rivals.count) nước"
        case .over:
            h.timer = "Hết trận"
            h.barFrac = 1
            h.barWar = true
            h.barLabel = "HẾT TRẬN"
        }
        if let b = flow.battle {
            h.status = "\(countryName(b.attacker)) ⚔ \(countryName(b.defender))"
        }
        let me = m.viewer
        // Bảng xây theo nước đang chọn (thuộc địa của mình thì theo thuộc địa, kho vẫn của nước chính).
        let target = buildTarget ?? me
        if let t = flow.towns[target], let e = flow.economy[me] {
            let color = m.country(me)?.color ?? .blue
            h.build = flow.offers(target).map { o in buildRow(o, t, color) }
            h.castleLevel = t.castleLevel
            h.myTeam = m.country(me)?.color ?? .blue
            h.myWood = Int(e.wood)
            h.myMeat = Int(e.meat)
            h.myGold = Int(e.gold)
            h.myStone = Int(e.stone)
            h.squadLabels = squads.map { squadName($0) }
            h.squadActive = squads.firstIndex { $0 != nil && $0 == pick } ?? -1
            h.techLevels = Tech.allCases.map { flow.techLevel(me, $0) }
            let st = flow.nationStats(me)
            h.statKills = Int(st.kills); h.statLosses = Int(st.losses); h.statGathered = Int(st.gathered)
            h.statWon = st.battlesWon; h.statLost = st.battlesLost
            h.missionTitles = MatchFlow.missions.map { flow.missionsDone.contains($0.id) ? "✅ \($0.title)" : $0.title }
            h.missionProgress = MatchFlow.missions.map { min($0.goal, flow.missionProgress(me, $0)) }
            h.missionGoals = MatchFlow.missions.map(\.goal)
            if let w = flow.wonder[me] { h.wonderPct = min(100, Int(w / Config.wonderSeconds * 100)) } else { h.wonderPct = -1 }
            h.wonderFoe = flow.wonderBuilder.flatMap { $0 == me ? nil : countryName($0) } ?? ""
            h.myCastle = flow.towns[me]?.castleLevel ?? 1
            let jobs = e.jobs()
            h.jobs = Job.allCases.map { jobs[$0] ?? 0 }
            h.jobsAuto = e.jobPlan == nil
            h.warOn = flow.warOn
            h.autoOn = flow.viewerAuto
            h.stance = flow.stance(me)
            h.guarding = flow.guards[me]
            h.guardingName = flow.guards[me].map(countryName) ?? ""
            h.attackName = flow.attackTarget[me].map(countryName) ?? ""
            h.soldierCap = t.soldierCap
            h.army = SoldierType.allCases.map { e.count($0) }
            h.room = max(0, t.soldierCap - e.soldiers - t.queued)
            h.units = SoldierType.allCases.map { type in
                var u = UnitInfo(type: type)
                u.count = e.count(type)
                u.queued = t.queued(type)
                u.level = t.unitLevel(type)
                u.maxTrain = flow.canBuild(me) ? t.maxTrain(type, e) : 0
                u.cost = type.cost
                u.upgrade = type.upgradeCost(level: u.level + 1)
                let homes = t.trainers(type)
                u.canTrain = !homes.isEmpty
                u.hasHome = t.count(type.trainedAt) > 0
                u.seconds = Int(Town.spawnInterval(homes.map(\.level).max() ?? 1).rounded(.up))
                u.queueSeconds = Int(t.queueSeconds(type).rounded(.up))
                u.mode = locals[me]?.sim.mode(type) ?? .patrol
                if !u.hasHome {
                    u.needs = "Cần \(type.trainedAt.title)"
                } else if !u.canTrain {
                    u.needs = "Cần \(type.trainedAt.title) cấp \(type.needsBuildingLevel)"
                }
                return u
            }
        }
        h.ordered = locals[me]?.sim.soldiers.filter { $0.order != nil }.count ?? 0
        h.villagers = flow.economy[me]?.workers ?? 0
        h.kingAlive = locals[me]?.sim.king.map { $0.state != .dead } ?? false
        h.kingOrdered = locals[me]?.sim.king?.order != nil
        h.villagersSent = locals[me]?.villagerSite != nil
        h.pick = pick
        h.canCommand = flow.alive.contains(me) && flow.phase != .over
        h.onOwnMap = space == me
        h.buildingCount = flow.towns[me]?.buildings.count ?? 0
        h.colonyCount = flow.colonies.filter { flow.colonyOf[$0] == me }.count
        if let f = foeCode {
            h.foeName = countryName(f)
            if let t = flow.treaty(me, f) { h.relation = t.kind == .alliance ? "🤝 Đồng minh" : "🕊️ Hòa hoãn \(max(0, Int(t.until - flow.time)))s" } else { h.relation = "" }
        } else { h.foeName = ""; h.relation = "" }
        h.rescue = (flow.battle?.defender == me) ? flow.colonies.filter { flow.colonyOf[$0] == me }.reduce(0) { $0 + flow.stationed($1).values.reduce(0, +) } : 0
        h.garrisonHere = buildTarget.map { $0 == me ? 0 : flow.stationed($0).values.reduce(0, +) } ?? 0
        h.zoom = zoomLevel
        // Đang ở thuộc địa của mình: thanh điều khiển chuyển sang thuộc địa (lính đóng, dân, chế độ bảo vệ), như nước chính.
        if let c = buildTarget, c != me {
            let g = flow.stationed(c)
            h.onColony = true
            h.colonyDefend = flow.colonyDefend.contains(c)
            h.army = SoldierType.allCases.map { g[$0] ?? 0 }
            h.villagers = flow.colonyWorkers(c)
            h.kingAlive = false
            h.onOwnMap = true
        }
        h.dots = m.countries.compactMap { mc in
            europe.info(mc.code).map { MiniDot(code: mc.code, col: Double($0.capital.col), row: Double($0.capital.row), color: mc.color.rgb,
                                       viewer: mc.code == m.viewer, alive: flow.alive.contains(mc.code)) }
        }
        if locals[space] != nil, let b = europe.info(space)?.bounds {
            h.view = CGRect(x: b.col0, y: b.row0, width: b.col1 - b.col0 + 1, height: b.row1 - b.row0 + 1)
        } else {
            let px = OverviewView.px
            let w = size.width * cam.xScale, hh = size.height * cam.yScale
            h.view = CGRect(x: (cam.position.x - w / 2) / px, y: (-cam.position.y - hh / 2) / px, width: w / px, height: hh / px)
        }
        onHUD?(h)
    }
}
