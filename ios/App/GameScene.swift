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
    let col: Double
    let row: Double
    let color: UInt32
    let viewer: Bool
}

/// Chọn lính để ra lệnh: một loại, hoặc tất cả.
enum ArmyPick: Equatable {
    case type(SoldierType)
    case all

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
}

struct HUDSnapshot: Equatable {
    /// Bảng xây dựng của nước bạn.
    var build: [BuildRow] = []
    var castleLevel = 1
    var myWood = 0
    var myMeat = 0
    var soldierCap = 0
    /// Kiếm sĩ, cung thủ, kỵ thương của nước bạn.
    var army = [0, 0, 0]
    var ordered = 0
    var pick: ArmyPick?
    var canCommand = false
    var myTeam = TeamColor.blue
    var onOwnMap = false
    /// Cấp zoom đang xem: 0 Lính, 1 Nước, 2 Vùng, 3 Thế giới.
    var zoom = 1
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
    var onBanner: ((String?, Bool) -> Void)?
    /// Tua nhanh do người chơi chọn (1, 10, 30).
    var fast = 1.0

    let europe: EuropeMap
    private let geo: EuropeGeo
    private let overview: OverviewView
    private let worldView: WorldView?
    /// Số điểm ảnh màn hình cho mỗi điểm ảnh tranh ở bản đồ riêng (1 = xa nhất, 4 = cận cảnh lính).
    private var localZoom: CGFloat = GameScene.pixelScale
    private var eliminatedCodes: Set<String> = []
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
    private var hudTimer = 0.0
    private var nextMatchAt: Double?
    private var touchStart: CGPoint?
    private var lastTouch: CGPoint?
    private var dragging = false
    private var focusCode: String?
    /// Lính đang chọn để ra lệnh (chạm bản đồ để đi tới).
    private(set) var pick: ArmyPick?

    init(viewSize: CGSize) {
        europe = EuropeMap.shared!
        geo = EuropeGeo(europe)
        overview = OverviewView(map: europe)
        worldView = WorldMap.shared.map { WorldView(map: $0) }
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
        newMatch()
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
        let m = createMatch(seed: seed, playable: playableCountries.map(\.code), previousViewer: match?.viewer, geo: geo)
        match = m
        nextMatchAt = nil
        onBanner?(nil, false)
        for lv in locals.values { lv.root.removeFromParent() }
        locals = [:]
        for mc in m.countries {
            let title = europe.info(mc.code)?.name ?? mc.code
            if let lv = LocalView(code: mc.code, name: title, color: mc.color, viewer: mc.code == m.viewer) { locals[mc.code] = lv }
        }
        overview.applyMatch(m)
        eliminatedCodes = []
        worldView?.applyMatch(m, names: { [unowned self] in self.countryName($0) })
        armyPath = []
        pick = nil
        flow = MatchFlow(setup: m, travelTiles: { [unowned self] a, b in self.pathBetween(a, b).count }, rand: Mulberry32(seed: seed ^ 0x5EED))
        director = CameraDirector()
        space = ""
        snap = true
        if let lv = locals[m.viewer] { enter(CamFrame(space: m.viewer, center: localCenter(lv), scale: localScale)) }
        pushHUD()
    }

    private func countryName(_ code: String) -> String { europe.info(code)?.name ?? code }

    private func pathBetween(_ a: String, _ b: String) -> [(col: Int, row: Int)] {
        let key = "\(a)>\(b)"
        if let p = pathCache[key] { return p }
        guard let ia = europe.info(a), let ib = europe.info(b) else { return [] }
        let p = europe.findPath(from: ia.capital, to: ib.capital) ?? [ia.capital, ib.capital]
        pathCache[key] = p
        return p
    }

    // MARK: - Vòng lặp

    override func update(_ currentTime: TimeInterval) {
        let dt = min(0.1, lastUpdate.map { currentTime - $0 } ?? 0)
        lastUpdate = currentTime
        now += dt
        if let at = nextMatchAt, now >= at { newMatch() }
        guard let flow else { return }
        for e in flow.advance(dt * fast) { handle(e) }
        updateArmy()
        let simDt = min(0.5, dt * fast * flow.timeScale)
        for (code, lv) in locals {
            lv.setSoldiers(flow.economy[code] ?? Economy())
            if let t = flow.towns[code] { lv.syncTown(t) }
            lv.setStrength(flow.strength[code] ?? 0)
            let war = flow.battle.map { $0.attacker == code || $0.defender == code } ?? false
            var sel: ((SoldierType) -> Bool)?
            if lv.viewer, let p = pick { sel = { t in p == .all || p == .type(t) } }
            lv.update(simDt, war: war, visible: space == code, now: now, selected: sel)
        }
        if let target = director.update(dt, flow) { steer(target, dt) }
        if space == "world" { worldView?.fit(camScale: cam.xScale) }
        hudTimer += dt
        if hudTimer >= 0.25 {
            hudTimer = 0
            pushHUD()
        }
    }

    private func handle(_ e: FlowEvent) {
        switch e {
        case .war:
            onFlash?("Hết giờ chuẩn bị · Chiến tranh bắt đầu!")
        case let .battle(b):
            spawnArmy(b)
            director.onBattle()
        case let .battleEnd(b, winner, loser):
            overview.endMarch()
            locals[b.defender]?.endBattle(attackerLost: loser == b.attacker)
            armyPath = []
            overview.eliminate(loser)
            eliminatedCodes.insert(loser)
            if let m = match { worldView?.applyMatch(m, out: eliminatedCodes, names: { [unowned self] in self.countryName($0) }) }
            locals[loser]?.eliminate()
            onFlash?("\(countryName(winner)) thắng · \(countryName(loser)) bị loại")
        case let .speedup(f, reason):
            onFlash?(reason == .overtime ? "Hết giờ · tua nhanh x\(Int(f)) tới khi còn 1 nước" : "Nước của bạn đã thua · tua nhanh x\(Int(f))")
        case let .over(winner, viewerWon):
            overview.endMarch()
            for lv in locals.values { lv.clearBattle() }
            onBanner?(viewerWon ? "🏆 BẠN THẮNG!\n\(countryName(winner)) là nước cuối cùng" : "\(countryName(winner)) thắng trận\nBạn thua", viewerWon)
            nextMatchAt = now + 8
        }
        pushHUD()
    }

    private func spawnArmy(_ b: Battle) {
        guard let m = match, let att = m.country(b.attacker) else { return }
        armyPath = pathBetween(b.attacker, b.defender)
        overview.beginMarch(att.color, armyPath)
        if let a = europe.info(b.attacker)?.capital, let d = europe.info(b.defender)?.capital {
            locals[b.defender]?.beginBattle(attacker: att.color, from: (Double(a.col - d.col), Double(a.row - d.row)))
        }
    }

    /// Vị trí quân theo tiến độ lượt đánh trong MatchFlow (tự nhanh lên khi game tăng tốc).
    private func updateArmy() {
        guard let b = flow?.battle, !armyPath.isEmpty else { return }
        let marching = b.elapsed < b.marchSeconds
        let lead = min(1, b.elapsed / max(b.marchSeconds, 0.001)) * Double(armyPath.count - 1)
        overview.updateMarch(lead: lead, marching: marching)
        let fight = max(0, b.elapsed - b.marchSeconds) / max(b.fightSeconds, 0.001)
        locals[b.defender]?.updateBattle(marching: marching, progress: fight, now: now)
    }

    // MARK: - Camera

    private struct CamFrame {
        let space: String
        let center: CGPoint
        /// nil = bản đồ riêng, giữ đúng tỉ lệ điểm ảnh (sắc nét).
        let scale: CGFloat?
    }

    private func localCenter(_ lv: LocalView) -> CGPoint { CGPoint(x: lv.castlePos.x, y: -(lv.castlePos.y + 64)) }

    private func fitScale(_ w: CGFloat, _ h: CGFloat) -> CGFloat {
        max(w / max(1, size.width), h / max(1, size.height))
    }

    private func camFrame(for target: CameraTarget) -> CamFrame? {
        switch target {
        case .overview:
            return CamFrame(space: "europe", center: CGPoint(x: overview.width / 2, y: -overview.height / 2),
                            scale: fitScale(overview.width, overview.height))
        case .world:
            guard let w = worldView else { return nil }
            let code = match?.viewer ?? "FRA"
            let cap = playableCapitals[code] ?? (lon: 10, lat: 50)
            return CamFrame(space: "world", center: w.scenePoint(lon: cap.lon, lat: cap.lat), scale: min(worldMaxScale, 24))
        case .battle:
            guard let b = flow?.battle else { return nil }
            // Luôn nhìn bản đồ riêng của nước bị đánh: quân thủ tập hợp trước thành rồi giao chiến.
            if let lv = locals[b.defender] { return CamFrame(space: b.defender, center: localCenter(lv), scale: localScale) }
            return nil
        case let .country(code):
            if let lv = locals[code] { return CamFrame(space: code, center: localCenter(lv), scale: localScale) }
            guard let info = europe.info(code) else { return nil }
            let px = OverviewView.px
            let b = info.bounds
            let w = CGFloat(b.col1 - b.col0 + 4) * px, h = CGFloat(b.row1 - b.row0 + 4) * px
            return CamFrame(space: "europe", center: CGPoint(x: CGFloat(b.col0 + b.col1 + 1) / 2 * px, y: -CGFloat(b.row0 + b.row1 + 1) / 2 * px),
                            scale: fitScale(w, h))
        }
    }

    private func steer(_ target: CameraTarget, _ dt: Double) {
        guard !switching, let f = camFrame(for: target) else { return }
        switch target {
        case let .country(code): focusCode = code
        case .battle: focusCode = flow?.battle?.defender
        case .overview, .world: focusCode = nil
        }
        if f.space != space {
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
        space = s
        world.removeAllChildren()
        backgroundColor = SKColor(rgb: 0x47ABA9)
        if let lv = locals[s] {
            world.addChild(lv.root)
        } else if s == "world", let w = worldView {
            backgroundColor = SKColor(rgb: 0x2C6F86)
            world.addChild(w.root)
            w.fit(camScale: cam.xScale)
        } else {
            world.addChild(overview.root)
        }
    }

    private var spaceSize: CGSize {
        if let lv = locals[space] { return CGSize(width: lv.width, height: lv.height) }
        if space == "world", let w = worldView { return CGSize(width: w.width, height: w.height) }
        return CGSize(width: overview.width, height: overview.height)
    }

    private func clampCamera() {
        let w = size.width * cam.xScale / 2, h = size.height * cam.yScale / 2
        let maxX = spaceSize.width, minY = -spaceSize.height
        var p = cam.position
        p.x = maxX > 2 * w ? min(max(p.x, w), maxX - w) : maxX / 2
        p.y = -minY > 2 * h ? min(max(p.y, minY + h), -h) : minY / 2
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

    // MARK: - Xây dựng, ra lệnh cho lính

    /// Người chơi bấm xây / nâng cấp. Trả về câu báo kết quả.
    func perform(_ action: BuildAction) -> String? {
        guard let m = match, let flow, let b = flow.perform(m.viewer, action) else { return nil }
        pushHUD()
        return b.level == 1 ? "Đã xây \(b.kind.title)" : "\(b.kind.title) lên cấp \(b.level)"
    }

    /// Chọn lính (chạm lại đúng loại đang chọn thì bỏ chọn). Chọn thì camera về bản đồ nước bạn.
    func select(_ p: ArmyPick?) {
        pick = p == pick ? nil : p
        if pick != nil, let m = match { director.takeManual(.country(m.viewer)) }
        pushHUD()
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

    /// Lính đang chọn thôi theo lệnh, về tuần tra.
    func releasePick() {
        guard let m = match, let lv = locals[m.viewer] else { return }
        lv.sim.release(pick?.soldierType)
        pick = nil
        pushHUD()
    }

    // MARK: - Zoom 4 cấp: Lính, Nước (bản đồ riêng), Vùng (châu Âu), Thế giới

    private var localScale: CGFloat { screenScale / localZoom }
    private var regionMaxScale: CGFloat { fitScale(overview.width, overview.height) }
    private var worldMaxScale: CGFloat { worldView.map { $0.width / max(1, size.width) } ?? 60 }

    /// Khoảng zoom được trong không gian đang xem.
    private func zoomRange() -> (lo: CGFloat, hi: CGFloat) {
        if locals[space] != nil { return (screenScale / 4, screenScale / 1) }
        if space == "world" { return (2.5, worldMaxScale) }
        return (0.6, regionMaxScale)
    }

    /// Cấp zoom hiện tại cho thanh zoom.
    var zoomLevel: Int {
        if locals[space] != nil { return localZoom >= 3 ? 0 : 1 }
        return space == "world" ? 3 : 2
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
        } else if space == "world", let w = worldView, s < regionMaxScale * 0.9, w.europeRect.contains(cam.position) {
            // Thế giới -> Vùng châu Âu khi đã zoom đủ gần vào châu Âu.
            let ll = w.lonLat(cam.position)
            let p = europe.point(lon: ll.lon, lat: ll.lat)
            fade(CamFrame(space: "europe", center: CGPoint(x: CGFloat(p.x) * OverviewView.px, y: -CGFloat(p.y) * OverviewView.px), scale: s))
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
        if space == "world" { worldView?.fit(camScale: s) }
    }

    /// Zoom ra quá giới hạn: bản đồ riêng -> Vùng, Vùng -> Thế giới.
    private func zoomOutSpace() {
        if locals[space] != nil, let info = europe.info(space) {
            let px = OverviewView.px
            let b = info.bounds
            let center = CGPoint(x: CGFloat(b.col0 + b.col1 + 1) / 2 * px, y: -CGFloat(b.row0 + b.row1 + 1) / 2 * px)
            fade(CamFrame(space: "europe", center: center, scale: max(0.6, fitScale(CGFloat(b.col1 - b.col0 + 4) * px, CGFloat(b.row1 - b.row0 + 4) * px))))
        } else if space == "europe", let w = worldView {
            let ll = europe.lonLat(x: Double(cam.position.x / OverviewView.px), y: Double(-cam.position.y / OverviewView.px))
            fade(CamFrame(space: "world", center: w.scenePoint(lon: ll.lon, lat: ll.lat), scale: regionMaxScale * 1.1))
        }
    }

    /// Zoom vào quá giới hạn ở Vùng: vào bản đồ riêng của nước trong trận gần giữa màn hình nhất.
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

    /// Thanh zoom: nhảy thẳng tới một cấp.
    func zoomTo(_ level: Int) {
        guard let m = match else { return }
        let code = focusCode.flatMap { locals[$0] != nil ? $0 : nil } ?? m.viewer
        switch level {
        case 0, 1:
            localZoom = level == 0 ? 4 : GameScene.pixelScale
            if locals[space] != nil { cam.setScale(localScale); clampCamera() }
            director.takeManual(.country(code), hold: GameScene.zoomHold)
        case 2:
            director.takeManual(.overview, hold: GameScene.zoomHold)
        default:
            director.takeManual(.world, hold: GameScene.zoomHold)
        }
        pushHUD()
    }

    // MARK: - Kéo một ngón

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchStart = touches.first?.location(in: view)
        lastTouch = touchStart
        dragging = false
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first, let last = lastTouch, let start = touchStart, !switching else { return }
        let p = t.location(in: view)
        // Chỉ tính là kéo khi ngón tay đi đủ xa, tránh camera giật khi chỉ chạm.
        if !dragging && abs(p.x - start.x) + abs(p.y - start.y) < 10 { return }
        if !dragging {
            dragging = true
            director.takeManual(nil, hold: space == "world" ? GameScene.zoomHold : CameraDirector.manualHold)
        }
        cam.position.x -= (p.x - last.x) * cam.xScale
        cam.position.y += (p.y - last.y) * cam.yScale
        lastTouch = p
        clampCamera()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        // Chạm (không kéo) khi đang chọn lính, trên bản đồ nước bạn: lính đi tới chỗ chạm.
        if !dragging, !switching, touches.count == 1, (event?.allTouches?.count ?? 1) == 1, let p = pick, let t = touches.first, let m = match, space == m.viewer,
           flow?.alive.contains(m.viewer) == true, let lv = locals[m.viewer] {
            let n = lv.command(p.soldierType, at: t.location(in: lv.root))
            if n > 0 {
                director.takeManual(.country(m.viewer))
            } else {
                onFlash?("Lính không tới được chỗ đó")
            }
        }
        touchStart = nil
        lastTouch = nil
        dragging = false
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchStart = nil
        lastTouch = nil
        dragging = false
    }

    // MARK: - HUD

    private func buildRow(_ o: BuildOffer, _ t: Town, _ dir: String) -> BuildRow {
        let img: String
        switch o.kind {
        case .castle: img = "Castle"
        case .house: img = "House\(max(1, min(3, o.level)))"
        case .barracks: img = "Barracks"
        case .archery: img = "Archery"
        case .tower: img = "Tower"
        case .monastery: img = "Monastery"
        }
        let next = o.level + 1
        var detail = o.kind.role
        if o.kind.trains {
            let now = o.level > 0 ? "Ra 1 lính mỗi \(Int(Town.spawnInterval(o.level))) giây" : "Ra 1 lính mỗi \(Int(Town.spawnInterval(1))) giây"
            detail = o.kind == .barracks ? "\(now) · từ cấp 2 thêm Kỵ thương" : now
            if o.level > 0 && next <= o.kind.maxLevel { detail += " · cấp \(next): \(Int(Town.spawnInterval(next))) giây" }
        } else if o.kind == .castle {
            detail = "Lính tối đa \(t.soldierCap) · mở khóa công trình"
        }
        var status: String?
        switch o.block {
        case .maxed: status = "Cấp tối đa"
        case let .needCastle(n): status = "Cần Thành chính cấp \(n)"
        case .limit: status = "Đủ nhà · lên cấp Thành để xây thêm"
        case .closed: status = "Không xây được nữa"
        case .resources, .none: status = nil
        }
        let title = o.level == 0 ? o.kind.title : "\(o.kind.title) · Cấp \(o.level)/\(o.kind.maxLevel)"
        let id: String
        switch o.action {
        case let .build(k): id = "new-\(k.rawValue)-\(o.block == .limit ? "limit" : "ok")"
        case let .upgrade(i): id = "b\(i)"
        }
        return BuildRow(id: id, action: o.action, image: "\(dir)/\(img).png", title: title, detail: detail,
                        cost: o.block == .maxed ? nil : o.cost, status: status, enabled: o.block == nil, isNew: o.level == 0)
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
        let boost = flow.timeScale > 1 ? "  ⏩x\(Int(flow.timeScale))" : ""
        switch flow.phase {
        case .prep:
            h.timer = "Chuẩn bị \(clock(flow.prepRemaining))\(boost)"
            h.barFrac = 1 - flow.prepRemaining / Config.prepSeconds
            h.barLabel = "CHUẨN BỊ: gom tài nguyên, xây dựng"
        case .war:
            h.timer = flow.remaining > 0 ? "⚔ \(clock(flow.remaining))\(boost)" : "Hết giờ\(boost)"
            h.barFrac = 1 - flow.remaining / Config.matchSeconds
            h.barWar = true
            h.barLabel = "CHIẾN TRANH · còn \(flow.alive.count) nước"
        case .over:
            h.timer = "Hết trận"
            h.barFrac = 1
            h.barWar = true
            h.barLabel = "HẾT TRẬN"
        }
        if let b = flow.battle {
            h.status = "\(countryName(b.attacker)) ⚔ \(countryName(b.defender)) · \(b.elapsed < b.marchSeconds ? "hành quân" : "giao chiến")"
        } else if flow.phase == .war {
            h.status = "Còn \(flow.alive.count) nước · chọn lượt đánh tiếp"
        }
        let me = m.viewer
        if let t = flow.towns[me], let e = flow.economy[me] {
            let dir = "free/Buildings/\(m.country(me)?.color.rawValue ?? "Blue")_Buildings"
            h.build = flow.offers(me).map { o in buildRow(o, t, dir) }
            h.castleLevel = t.castleLevel
            h.myTeam = m.country(me)?.color ?? .blue
            h.myWood = Int(e.wood)
            h.myMeat = Int(e.meat)
            h.soldierCap = t.soldierCap
            h.army = SoldierType.allCases.map { e.count($0) }
        }
        h.ordered = locals[me]?.sim.soldiers.filter { $0.order != nil }.count ?? 0
        h.pick = pick
        h.canCommand = flow.alive.contains(me) && flow.phase != .over
        h.onOwnMap = space == me
        h.zoom = zoomLevel
        h.dots = m.countries.compactMap { mc in
            europe.info(mc.code).map { MiniDot(col: Double($0.capital.col), row: Double($0.capital.row), color: mc.color.rgb, viewer: mc.code == m.viewer) }
        }
        if space == "world" {
            h.view = CGRect(x: 0, y: 0, width: europe.cols, height: europe.rows)
        } else if locals[space] != nil, let b = europe.info(space)?.bounds {
            h.view = CGRect(x: b.col0, y: b.row0, width: b.col1 - b.col0 + 1, height: b.row1 - b.row0 + 1)
        } else {
            let px = OverviewView.px
            let w = size.width * cam.xScale, hh = size.height * cam.yScale
            h.view = CGRect(x: (cam.position.x - w / 2) / px, y: (-cam.position.y - hh / 2) / px, width: w / px, height: hh / px)
        }
        onHUD?(h)
    }
}
