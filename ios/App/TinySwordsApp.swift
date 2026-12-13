import GameCore
import SpriteKit
import SwiftUI

@main
struct TinySwordsApp: App {
    var body: some Scene {
        WindowGroup {
            GameView()
                .preferredColorScheme(.dark)
                .statusBarHidden()
        }
    }
}

struct Flash: Identifiable, Equatable {
    let id = UUID()
    let text: String
}

struct Banner: Equatable {
    let text: String
    let won: Bool
}

/// Cầu nối giữa cảnh SpriteKit và HUD SwiftUI.
struct ForeignTarget: Equatable, Identifiable {
    let code: String
    let name: String
    /// Nhà được chạm (nil hoặc nhà chính = đánh cả nước).
    var building: Int? = nil
    var buildingKind: BuildingKind? = nil
    /// Chạm một nhà không phải nhà chính: Tấn công chỉ đánh sập nhà đó.
    var strike: Bool { buildingKind.map { $0 != .castle } ?? false }
    var id: String { code }
}

final class GameModel: ObservableObject {
    @Published var hud = HUDSnapshot()
    @Published var flashes: [Flash] = []
    @Published var banner: Banner?
    @Published var fast = 1
    /// Công trình người chơi vừa chạm vào (mở bảng thăng cấp).
    @Published var upgrade: UpgradeTarget?
    /// Danh sách nhà đã xây (mở khi chạm nhà chính).
    @Published var houseList = false
    /// Loại lính người chơi vừa chạm vào (mở bảng nâng cấp lính).
    @Published var unitPanel: SoldierType?
    /// Bảng chia việc cho dân làng.
    @Published var jobsOpen = false
    /// Nước khác vừa chạm vào nhà chính (mã, tên): bảng Tấn công / Bảo vệ.
    @Published var foreign: ForeignTarget?
    /// Bảng chọn thế trận (nút ⚔️).
    @Published var stanceOpen = false
    let scene = GameScene(viewSize: CGSize(width: 390, height: 844))

    init() {
        Sound.shared.startAmbient()
        scene.onHUD = { [weak self] h in
            guard let self, self.hud != h else { return }
            self.hud = h
        }
        scene.onFlash = { [weak self] text in self?.flash(text) }
        scene.onBuildingTap = { [weak self] id in
            guard let self else { return }
            self.unitPanel = nil
            // Chạm nhà chính: bảng nâng cấp và thống kê quốc gia (có nút mở danh sách nhà đã xây).
            self.houseList = false
            self.upgrade = UpgradeTarget(id: id)
        }
        scene.onUnitTap = { [weak self] t in
            self?.upgrade = nil
            self?.unitPanel = t
        }
        scene.onForeignCastle = { [weak self] code, name, id in
            self?.upgrade = nil
            self?.unitPanel = nil
            let b = self?.scene.foreignBuilding(code, id)
            self?.foreign = ForeignTarget(code: code, name: name, building: b?.id, buildingKind: b?.kind)
        }
        scene.onBanner = { [weak self] text, won in self?.banner = text.map { Banner(text: $0, won: won) } }
    }

    func flash(_ text: String) {
        let f = Flash(text: text)
        flashes.append(f)
        if flashes.count > 3 { flashes.removeFirst() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.2) { [weak self] in
            self?.flashes.removeAll { $0.id == f.id }
        }
    }

    func newMatch() { scene.newMatch() }

    func perform(_ a: BuildAction) {
        if let msg = scene.perform(a) { flash(msg) }
    }

    func select(_ p: ArmyPick?) { scene.select(p) }
    func gift() { if let msg = scene.gift() { flash(msg) } }
    func scout() { if let msg = scene.scoutFoe() { flash(msg) } }
    func treaty(_ k: TreatyKind) { if let msg = scene.proposeTreaty(k) { flash(msg) } }
    func tribute() { if let msg = scene.demandTribute() { flash(msg) } }
    func breakTreaty() { if let msg = scene.breakTreatyFoe() { flash(msg) } }
    func tech(_ t: Tech) { if let msg = scene.researchTech(t) { flash(msg) } }
    func wonder() { if let msg = scene.buildWonder() { flash(msg) } }
    func squad(_ i: Int) { if let msg = scene.squadTap(i) { flash(msg) } }
    func rescue() { if let msg = scene.rescueAll() { flash(msg) } }
    func colonyDefend() { if let msg = scene.toggleColonyDefend() { flash(msg) } }
    func recallColony() { if let msg = scene.recallColonyTroops() { flash(msg) } }
    func demolish(_ id: Int) {
        if let msg = scene.demolish(id) { flash(msg) }
        upgrade = nil
    }
    func releasePick() { scene.releasePick() }
    func setJobs(_ plan: [Job: Int]?) { scene.setJobs(plan) }
    func toggleWar() { if let msg = scene.toggleWar() { flash(msg) } }
    func toggleAuto() { if let msg = scene.toggleAuto() { flash(msg) } }
    func setStance(_ st: Stance, target: String? = nil, useSelected: Bool = false, building: Int? = nil) {
        stanceOpen = false
        if let msg = scene.setStance(st, target: target, useSelected: useSelected, building: building) { flash(msg) }
        if useSelected { scene.releasePick() }
    }
    func protect(_ code: String?) { if let msg = scene.protect(code) { flash(msg) } }
    func goHome() { scene.goHome() }
    func train(_ t: SoldierType, _ n: Int) { if let msg = scene.train(t, n) { flash(msg) } }
    func research(_ t: SoldierType) { if let msg = scene.research(t) { flash(msg) } }
    func setMode(_ t: SoldierType, _ m: UnitMode) { if let msg = scene.setMode(t, m) { flash(msg) } }
    func overview() { scene.showOverview() }
    func focus(_ code: String) { scene.focus(code) }

    func toggleFast() {
        let steps = [1, 10, 30]
        fast = steps[((steps.firstIndex(of: fast) ?? 0) + 1) % steps.count]
        scene.fast = Double(fast)
    }
}

struct UpgradeTarget: Identifiable, Equatable {
    let id: Int
}

extension Color {
    init(rgb: UInt32, opacity: Double = 1) {
        self.init(red: Double((rgb >> 16) & 0xFF) / 255, green: Double((rgb >> 8) & 0xFF) / 255, blue: Double(rgb & 0xFF) / 255, opacity: opacity)
    }
}

/// Màn hình chính: bản đồ toàn màn hình. Góc trên trái một dải giấy nhỏ (gỗ, thịt, lính, đồng hồ); góc trên phải bản đồ nhỏ
/// có điểm đánh dấu 5 nước (chạm để tới nước đó). Dưới cùng: nút xây dựng, tua, cài đặt. Bảng xây dựng, thăng cấp là bảng gỗ
/// kiểu game hiện ngay trên bản đồ.
struct GameView: View {
    @StateObject private var model = GameModel()
    @StateObject private var updater = Updater()
    @State private var showSettings = false
    @State private var showBuild = false
    @State private var showArmy = false
    /// Nút 🏠: danh sách nhà đã xây để luyện lính (và về nhà chính).
    @State private var mapOpen = false
    /// Bề rộng màn hình (đo từ HUD): mọi bảng gỗ bị chặn không rộng hơn, để không đẩy cả giao diện lệch ra hai mép.
    @State private var screenW: CGFloat = 390

    private var panelOpen: Bool { showBuild || model.upgrade != nil || model.unitPanel != nil || model.jobsOpen || model.foreign != nil }

    var body: some View {
        ZStack(alignment: .bottom) {
            SpriteView(scene: model.scene, preferredFramesPerSecond: 60, options: [.ignoresSiblingOrder])
                .ignoresSafeArea()
            // Khung cố định đúng bề rộng màn hình: HUD, bản đồ nhỏ, thanh nút không bao giờ đẩy nhau tràn ra hai mép
            // (lỗi lệch icon sau khi ra bản đồ lớn rồi về).
            GeometryReader { g in
            let mapW = min(190, max(120, g.size.width * 0.46))
            VStack(spacing: 6) {
                // Menu trên: một dòng liền hết bề ngang.
                VStack(alignment: .leading, spacing: 4) {
                    TopHUD(hud: model.hud)
                        .frame(maxWidth: .infinity)
                    if !model.hud.status.isEmpty {
                        Text(model.hud.status)
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                            .lineLimit(1)
                            .outlined()
                            .padding(.horizontal, 26)
                            .padding(.bottom, 4)
                            .frame(height: 30)
                            .background(SkinView(skin: .ribbon(1), px: 0.23))
                            .allowsHitTesting(false)
                    }
                }
                .padding(.horizontal, 8)
                Spacer(minLength: 0)
                HStack(alignment: .bottom, spacing: 6) {
                    if model.hud.canCommand && !panelOpen && model.stanceOpen {
                        StancePicker(model: model)
                            .transition(.move(edge: .leading).combined(with: .opacity))
                    } else if model.hud.canCommand && !panelOpen && (showArmy || model.hud.pick != nil) { ArmyBar(model: model) }
                    else if model.houseList && !panelOpen { HouseBar(model: model) { model.houseList = false } }
                    Spacer(minLength: 0)
                    // Bản đồ nhỏ mở từ nút bản đồ ở thanh dưới (cạnh cài đặt).
                    if mapOpen && !panelOpen {
                        MiniMapView(hud: model.hud, width: mapW, onTap: { model.overview() }, onFocus: { model.focus($0) }, onZoom: { model.scene.zoomStep($0) })
                            .transition(.scale(scale: 0.2, anchor: .bottomTrailing).combined(with: .opacity))
                    }
                }
                .padding(.horizontal, 8)
                bottomBar
            }
            .frame(width: g.size.width, height: g.size.height)
            .onAppear { screenW = g.size.width }
            .onChange(of: g.size.width) { _, w in screenW = w }
            }
            flashLayer
            if showBuild {
                BuildPanel(model: model) { showBuild = false }
                    .frame(maxWidth: max(200, screenW - 12))
                    .padding(.horizontal, 6)
                    .padding(.bottom, 4)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if let t = model.upgrade {
                UpgradePanel(model: model, buildingId: t.id) { model.upgrade = nil }
                    .frame(maxWidth: max(200, screenW - 12))
                    .padding(.horizontal, 6)
                    .padding(.bottom, 4)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if model.jobsOpen {
                JobsPanel(model: model) { model.jobsOpen = false }
                    .frame(maxWidth: max(200, screenW - 12))
                    .padding(.horizontal, 6)
                    .padding(.bottom, 4)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if let f = model.foreign {
                ForeignPanel(model: model, target: f) { model.foreign = nil }
                    .frame(maxWidth: max(200, screenW - 12))
                    .padding(.horizontal, 6)
                    .padding(.bottom, 4)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if let t = model.unitPanel {
                UnitPanel(model: model, type: t) { model.unitPanel = nil }
                    .frame(maxWidth: max(200, screenW - 12))
                    .padding(.horizontal, 6)
                    .padding(.bottom, 4)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if let b = model.banner {
                GamePanel(title: b.won ? "Chiến thắng" : "Hết trận", team: model.hud.myTeam) {
                    Text(b.text)
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                        .multilineTextAlignment(.center)
                        .outlined(b.won ? Ink.gold : .white)
                    Text("Ván mới sau vài giây…")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .outlined()
                        .padding(.top, 8)
                }
                .frame(maxWidth: 320)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .allowsHitTesting(false)
            }
        }
        .animation(.easeOut(duration: 0.2), value: showBuild)
        .animation(.easeOut(duration: 0.2), value: mapOpen)
        .animation(.easeOut(duration: 0.15), value: showArmy)
        .animation(.easeOut(duration: 0.2), value: model.upgrade)
        .animation(.easeOut(duration: 0.2), value: model.unitPanel)
        .animation(.easeOut(duration: 0.2), value: model.jobsOpen)
        .animation(.easeOut(duration: 0.2), value: model.foreign)
        .animation(.easeOut(duration: 0.15), value: model.stanceOpen)
        .onChange(of: model.upgrade) { _, new in
            if new != nil { showBuild = false }
        }
        .onChange(of: model.unitPanel) { _, new in
            if new != nil { showBuild = false }
        }
        .sheet(isPresented: $showSettings) { SettingsView(updater: updater, onNewMatch: { model.newMatch() }) }
        .task { if !updater.manifestURL.isEmpty { await updater.check() } }
        .task { await demo() }
    }

    /// Ảnh kiểm tra trên CI: `-demo build` mở bảng xây dựng, `-demo army` chọn lính và ra lệnh.
    private func demo() async {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-demo"), i + 1 < args.count else { return }
        try? await Task.sleep(nanoseconds: 4_000_000_000)
        switch args[i + 1] {
        case "build": showBuild = true
        case "army":
            showArmy = true
            model.scene.demoCommand()
        case "world": model.scene.zoomTo(4)
        case "continent": model.scene.zoomTo(3)
        case "region": model.scene.zoomTo(2)
        case "nation": model.scene.zoomTo(1)
        case "upgrade": model.upgrade = model.scene.viewerCastleId.map(UpgradeTarget.init)
        case "train":
            // Ảnh kiểm tra: có doanh trại, mở bảng doanh trại (thanh trượt mua lính).
            model.gift()
            model.perform(.build(.barracks))
            model.train(.warrior, 3)
            try? await Task.sleep(nanoseconds: 500_000_000)
            if let row = model.hud.build.first(where: { $0.kind == .barracks && !$0.isNew }), case let .upgrade(id) = row.action {
                model.upgrade = UpgradeTarget(id: id)
            }
        case "unit": model.unitPanel = .warrior
        case "jobs": model.jobsOpen = true
        case "zoomback":
            // Ra bản đồ lớn rồi về lại: HUD, nút không được lệch.
            model.scene.zoomTo(2)
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            model.scene.zoomTo(0)
        case "move": model.scene.demoMove()
        case "monkey": await monkey()
        case "defend": model.scene.demoArmy(.defend)
        case "goblin": model.scene.demoGoblin(raid: false)
        case "goblinraid": model.scene.demoGoblin(raid: true)
        case "spells": model.scene.demoSpells()
        case "siege", "raid":
            // Vua dẫn quân sang đánh (hoặc cướp) nước gần nhất; vào trận thì đưa camera tới nước bị đánh.
            model.scene.demoArmy(args[i + 1] == "raid" ? .raid : .attack)
            for _ in 0..<120 {
                try? await Task.sleep(nanoseconds: 250_000_000)
                if model.scene.demoWatchBattle() { break }
            }
        default: break
        }
    }

    /// Bộ nhớ app đang dùng (MB), giống số iOS dùng để quyết định tắt app khi thiếu RAM.
    static func footprintMB() -> Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return kr == KERN_SUCCESS ? Int(info.phys_footprint / 1_048_576) : -1
    }

    /// Bài thử chống văng (CI, iPad/iPhone giả lập): mở từng bảng, chọn từng nhóm lính,
    /// chạm khắp màn hình ở mọi mức zoom và ở từng nước. Ghi "MONKEY ..." ra log để biết bước cuối trước khi văng.
    private func monkey() async {
        func log(_ s: String) { NSLog("MONKEY %@ mem=%dMB", s, Self.footprintMB()) }
        func pause(_ ms: UInt64 = 120) async { try? await Task.sleep(nanoseconds: ms * 1_000_000) }
        func tapGrid(_ tag: String) async {
            guard let b = model.scene.view?.bounds, b.width > 0 else { log("no view"); return }
            for fy in stride(from: 0.06, through: 0.95, by: 0.11) {
                for fx in stride(from: 0.06, through: 0.95, by: 0.14) {
                    log("\(tag) tap \(String(format: "%.2f,%.2f", fx, fy))")
                    model.scene.tap(at: CGPoint(x: b.width * fx, y: b.height * fy))
                    await pause(60)
                }
            }
        }
        func closeAll() { showBuild = false; showArmy = false; model.houseList = false; mapOpen = false; model.upgrade = nil; model.unitPanel = nil
            model.jobsOpen = false; model.foreign = nil; model.stanceOpen = false; model.scene.select(nil) }
        model.gift()
        log("start \(model.scene.view?.bounds.debugDescription ?? "-")")
        await tapGrid("home")
        let panels: [(String, () -> Void)] = [
            ("build", { showBuild = true }), ("army", { showArmy = true }), ("jobs", { model.jobsOpen = true }),
            ("stance", { model.stanceOpen = true }), ("map", { mapOpen = true }), ("unit", { model.unitPanel = .warrior }),
            ("upgrade", { model.upgrade = model.scene.viewerCastleId.map(UpgradeTarget.init) }),
        ]
        for (name, open) in panels {
            closeAll(); log("panel \(name)"); open(); await pause(600)
            await tapGrid(name)
        }
        closeAll()
        for p in [ArmyPick.all, .king, .villagers, .type(.warrior), .type(.archer), .type(.lancer)] {
            log("pick \(p)"); model.scene.select(p); await pause(300)
            await tapGrid("pick")
        }
        closeAll()
        for st in [Stance.attack, .raid, .patrol, .defend] { log("stance \(st)"); model.setStance(st); await pause(300) }
        for z in [1, 2, 3, 4, 2, 0] {
            log("zoom \(z)"); model.scene.zoomTo(z); await pause(1500)
            await tapGrid("zoom\(z)")
        }
        for code in model.scene.aliveCodes {
            log("country \(code)"); model.focus(code); await pause(1800)
            await tapGrid("c-\(code)")
            if let f = model.foreign { log("foreign \(f.code)"); model.protect(f.code); await pause(300); model.foreign = nil }
        }
        log("done")
    }

    private var bottomBar: some View {
        // Mọi nút cùng cỡ, chia đều một hàng; máy nhỏ thì nút nhỏ lại để vẫn vừa (tối đa 44 điểm).
        let b = min(44, max(28, (screenW - 16 - 9 * 3) / 10))
        let ic = b * 0.6
        let em = b * 0.5
        return HStack(alignment: .bottom, spacing: 3) {
            // 🏡 Về nước mình: camera về bản đồ nước bạn.
            IconButton(size: b, action: {
                mapOpen = false
                model.goHome()
            }) {
                Text("🏡").font(.system(size: em))
            }
            .accessibilityLabel("Về nước mình")
            IconButton(size: b, action: {
                model.upgrade = nil
                model.unitPanel = nil
                model.jobsOpen = false
                model.houseList = false
                showBuild.toggle()
            }) {
                PixelIcon(image: Art.icon(1), size: ic)
            }
            .overlay(alignment: .topTrailing) {
                if model.hud.build.contains(where: { $0.isNew && $0.enabled }) {
                    Circle().fill(Color(rgb: 0x4CD964)).frame(width: 10, height: 10)
                        .overlay(Circle().stroke(.white, lineWidth: 1.5))
                        .offset(x: 5, y: -5)
                }
            }
            .accessibilityLabel("Xây dựng")
            if model.hud.canCommand {
                IconButton(size: b, red: showArmy || model.hud.pick != nil, action: {
                    if showArmy || model.hud.pick != nil {
                        showArmy = false
                        model.select(nil)
                    } else {
                        model.stanceOpen = false
                        model.houseList = false
                        showArmy = true
                    }
                }) {
                    PixelIcon(image: Art.icon(5), size: ic)
                }
                .accessibilityLabel("Quân")
                // Thế trận: Tấn công / Tuần tra / Phòng thủ.
                IconButton(size: b, red: model.stanceOpen || (model.hud.stance == .attack || model.hud.stance == .raid), action: {
                    showArmy = false
                    model.select(nil)
                    model.stanceOpen.toggle()
                }) {
                    Text("⚔️").font(.system(size: em))
                }
                .overlay(alignment: .top) {
                    Text(model.hud.stance.title.uppercased()).font(.system(size: 7, weight: .black, design: .rounded))
                        .outlined((model.hud.stance == .attack || model.hud.stance == .raid) ? Color(rgb: 0xFF8A7A) : .white)
                        .fixedSize()
                        .offset(y: -10)
                }
                .accessibilityLabel("Chế độ chiến tranh")
                // Công tắc Chiến tranh toàn ván: bật thì các nước máy đánh nhau.
                IconButton(size: b, red: model.hud.warOn, action: { model.toggleWar() }) {
                    Text("💥").font(.system(size: em))
                }
                .accessibilityLabel("Chiến tranh toàn ván")
                // Tự động: nước bạn tự chơi như máy, bạn vẫn can thiệp được.
                IconButton(size: b, red: model.hud.autoOn, action: { model.toggleAuto() }) {
                    Text("🤖").font(.system(size: em))
                }
                .accessibilityLabel("Tự động")
            }
            IconButton(size: b, action: { model.gift() }) {
                Image(systemName: "gift.fill").font(.system(size: em, weight: .bold)).outlined(Color(rgb: 0xFFD23F))
            }
            .accessibilityLabel("Quà thử nghiệm")
            IconButton(size: b, action: { model.toggleFast() }) {
                Text("x\(model.fast)").font(.system(size: b * 0.36, weight: .heavy, design: .rounded)).outlined()
            }
            .accessibilityLabel("Tua nhanh")
            IconButton(size: b, red: mapOpen, action: { mapOpen.toggle() }) {
                Image(systemName: "map.fill").font(.system(size: b * 0.36, weight: .bold)).outlined()
            }
            .accessibilityLabel("Bản đồ")
            IconButton(size: b, action: { showSettings = true }) {
                PixelIcon(image: Art.icon(10), size: ic)
            }
            .overlay(alignment: .topTrailing) {
                if case .available = updater.state {
                    Circle().fill(.red).frame(width: 9, height: 9).offset(x: 4, y: -4)
                }
            }
            .accessibilityLabel("Cài đặt")
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 6)
    }

    private var flashLayer: some View {
        GeometryReader { g in
            VStack(spacing: 8) {
                ForEach(model.flashes) { f in
                    Text(f.text)
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Ink.dark)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(SkinView(skin: .paper, px: 0.2))
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
            .padding(.top, g.size.height * 0.28)
            .animation(.easeOut(duration: 0.3), value: model.flashes)
        }
        .allowsHitTesting(false)
    }
}

/// Dải giấy nhỏ: gỗ, thịt, lính/chỗ, đồng hồ. Chỉ số của nước bạn.
struct TopHUD: View {
    let hud: HUDSnapshot

    var body: some View {
        // Một dòng duy nhất: gỗ, thịt, vàng, đá, dân, lính (mỗi ô chia đều), rồi trạng thái (💥 🤖) và đồng hồ.
        HStack(spacing: 2) {
            ResCell(icon: 2, value: hud.myWood)
            ResCell(icon: 4, value: hud.myMeat)
            ResCell(icon: 3, value: hud.myGold)
            ResCell(icon: 13, value: hud.myStone)
            HStack(spacing: 2) {
                Image(uiImage: Art.portrait(hud.myTeam, "Pawn")).interpolation(.none).resizable().frame(width: 14, height: 14)
                Text(Amount.short(hud.villagers)).statNumber()
            }
            .frame(maxWidth: .infinity)
            HStack(spacing: 2) {
                PixelIcon(image: Art.icon(5), size: 13)
                Text(Amount.short(hud.army.reduce(0, +))).statNumber()
            }
            .frame(maxWidth: .infinity)
            if hud.warOn { Text("💥").font(.system(size: 11)).fixedSize() }
            if hud.autoOn { Text("🤖").font(.system(size: 11)).fixedSize() }
            Text(hud.timer).statNumber()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(SkinView(skin: .paper, px: 0.2))
        .allowsHitTesting(false)
    }
}

/// Một tài nguyên trên menu trên: icon và số, co chữ khi số dài.
private struct ResCell: View {
    let icon: Int
    let value: Int

    var body: some View {
        HStack(spacing: 3) {
            PixelIcon(image: Art.icon(icon), size: 14)
            Text(Amount.short(value))
                .font(.system(size: 11, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(Ink.dark)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
    }
}

/// Nhãn trạng thái nhỏ có nền màu (Chiến tranh đỏ, Tự động xanh).
private struct StatusTag: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .heavy, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(Capsule().fill(color))
            .fixedSize()
    }
}

private extension Text {
    func statNumber() -> some View {
        self.font(.system(size: 11, weight: .heavy, design: .rounded).monospacedDigit())
            .foregroundStyle(Ink.dark)
            .lineLimit(1)
            .fixedSize()
    }
}

/// Bản đồ nhỏ trong khung gỗ: điểm đánh dấu 5 nước (vòng vàng là nước bạn, xám gạch chéo là nước đã bị loại),
/// khung trắng là chỗ đang xem. Chạm vào điểm đánh dấu để tới nước đó, chạm chỗ khác để xem toàn vùng.
/// Hai kính lúp ở góc dưới để thu nhỏ, phóng to qua 5 mức.
struct MiniMapView: View {
    let hud: HUDSnapshot
    var width: CGFloat = 150
    let onTap: () -> Void
    let onFocus: (String) -> Void
    let onZoom: (Int) -> Void

    var body: some View {
        let map = EuropeMap.world ?? EuropeMap.shared
        let cols = CGFloat(map?.cols ?? 888), rows = CGFloat(map?.rows ?? 569)
        // Chỉ vẽ vùng quanh 5 nước trong trận để các điểm đánh dấu tách nhau, dễ chạm.
        let reg = MiniMapView.region(hud.dots, cols: cols, rows: rows)
        let w: CGFloat = width, h = w * reg.height / reg.width
        let s = w / reg.width
        Image(uiImage: MiniMapView.crop(reg, cols: cols))
            .interpolation(.none)
            .resizable()
            .frame(width: w, height: h)
            .overlay {
                Canvas { ctx, _ in
                    let v = hud.view
                    let r = CGRect(x: (v.minX - reg.minX) * s, y: (v.minY - reg.minY) * s, width: max(3, v.width * s), height: max(3, v.height * s))
                    ctx.stroke(Path(r), with: .color(.white.opacity(0.9)), lineWidth: 1.5)
                    for d in hud.dots {
                        let p = CGPoint(x: (CGFloat(d.col + 0.5) - reg.minX) * s, y: (CGFloat(d.row + 0.5) - reg.minY) * s)
                        let dot = CGRect(x: p.x - 6, y: p.y - 6, width: 12, height: 12)
                        if d.viewer {
                            ctx.fill(Path(ellipseIn: dot.insetBy(dx: -4, dy: -4)), with: .color(Ink.gold))
                        }
                        ctx.fill(Path(ellipseIn: dot), with: .color(d.alive ? Color(rgb: d.color) : Color(rgb: 0x7A7A7A)))
                        ctx.stroke(Path(ellipseIn: dot), with: .color(Color(rgb: 0x1B1410)), lineWidth: 1.5)
                        if !d.alive {
                            var x = Path()
                            x.move(to: CGPoint(x: p.x - 4, y: p.y - 4))
                            x.addLine(to: CGPoint(x: p.x + 4, y: p.y + 4))
                            x.move(to: CGPoint(x: p.x + 4, y: p.y - 4))
                            x.addLine(to: CGPoint(x: p.x - 4, y: p.y + 4))
                            ctx.stroke(x, with: .color(Color(rgb: 0x1B1410)), lineWidth: 2)
                        }
                    }
                }
                .allowsHitTesting(false)
            }
            .clipped()
            .contentShape(Rectangle())
            .onTapGesture { p in tap(p, s, reg.origin) }
            .overlay(alignment: .bottomLeading) { lens("minus.magnifyingglass", "Thu nhỏ") { onZoom(1) } }
            .overlay(alignment: .bottomTrailing) { lens("plus.magnifyingglass", "Phóng to") { onZoom(-1) } }
            .padding(9)
            .background(SkinView(skin: .wood, px: 0.12))
            .accessibilityLabel("Bản đồ thế giới")
    }

    /// Vùng (đơn vị ô) bao 5 thủ đô, chừa lề, theo tỉ lệ khung bản đồ nhỏ.
    static func region(_ dots: [MiniDot], cols: CGFloat, rows: CGFloat) -> CGRect {
        guard !dots.isEmpty else { return CGRect(x: 0, y: 0, width: cols, height: rows) }
        let pad: CGFloat = 28, aspect: CGFloat = 1.5
        let xs = dots.map { CGFloat($0.col) }, ys = dots.map { CGFloat($0.row) }
        let x0 = xs.min()! - pad, x1 = xs.max()! + pad, y0 = ys.min()! - pad, y1 = ys.max()! + pad
        var w = x1 - x0, h = y1 - y0
        if w / h < aspect { w = h * aspect } else { h = w / aspect }
        w = min(w, cols).rounded()
        h = min(h, rows).rounded()
        let ox = max(0, min(cols - w, (x0 + x1 - w) / 2)).rounded(.down)
        let oy = max(0, min(rows - h, (y0 + y1 - h) / 2)).rounded(.down)
        return CGRect(x: ox, y: oy, width: w, height: h)
    }

    private static var crops: [String: UIImage] = [:]

    static func crop(_ r: CGRect, cols: CGFloat) -> UIImage {
        let key = "\(r.minX),\(r.minY),\(r.width),\(r.height)"
        if let i = crops[key] { return i }
        let full = PixelImage.minimap
        guard let cg = full.cgImage else { return full }
        let k = CGFloat(cg.width) / cols
        let out = cg.cropping(to: CGRect(x: r.minX * k, y: r.minY * k, width: r.width * k, height: r.height * k))
            .map { UIImage(cgImage: $0) } ?? full
        crops[key] = out
        return out
    }

    private func tap(_ p: CGPoint, _ s: CGFloat, _ o: CGPoint) {
        func dist(_ d: MiniDot) -> CGFloat { hypot((CGFloat(d.col + 0.5) - o.x) * s - p.x, (CGFloat(d.row + 0.5) - o.y) * s - p.y) }
        if let d = hud.dots.min(by: { dist($0) < dist($1) }), dist(d) < 20 {
            onFocus(d.code)
        } else {
            onTap()
        }
    }

    private func lens(_ icon: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        IconButton(size: 24, action: action) {
            Image(systemName: icon).font(.system(size: 12, weight: .heavy)).outlined()
        }
        .padding(5)
        .accessibilityLabel(label)
    }
}

/// Hàng chọn quân gọn (mở bằng nút kiếm ở thanh dưới): Vua, Dân làng, Kiếm sĩ, Cung thủ, Kỵ thương, Tất cả lính.
/// Mỗi ô vuông nhỏ có số ở góc. Đang chọn thì chạm bản đồ để cắm cờ, quân đi tới đó.
/// Bảng thế trận (nút ⚔️), xếp dọc: Tấn công kéo 100% lính đi đánh, Tuần tra canh lãnh thổ, Phòng thủ giữ quanh thành.
struct StancePicker: View {
    @ObservedObject var model: GameModel

    var body: some View {
        let h = model.hud
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Stance.allCases, id: \.self) { st in
                Button { model.setStance(st) } label: {
                    HStack(spacing: 8) {
                        Text(icon(st)).font(.system(size: 18))
                        VStack(alignment: .leading, spacing: 0) {
                            Text(st.title).font(.system(size: 14, weight: .heavy, design: .rounded)).outlined()
                            Text(note(st, h)).font(.system(size: 10, weight: .bold, design: .rounded)).outlined(Color(rgb: 0xFFF3B0))
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(width: 200, alignment: .leading)
                }
                .buttonStyle(GameButtonStyle(red: h.stance == st))
                .accessibilityLabel(st.title)
            }
            if !h.guardingName.isEmpty {
                Button { model.protect(nil) } label: {
                    Text("Gọi lính bảo vệ \(h.guardingName) về").font(.system(size: 12, weight: .heavy, design: .rounded)).outlined()
                        .frame(width: 200, alignment: .leading)
                }
                .buttonStyle(GameButtonStyle())
            }
        }
        .padding(.leading, 8)
    }

    private func icon(_ s: Stance) -> String {
        switch s {
        case .attack: return "⚔️"
        case .raid: return "💰"
        case .patrol: return "🚩"
        case .defend: return "🛡"
        case .auto: return "🤖"
        }
    }

    private func note(_ s: Stance, _ h: HUDSnapshot) -> String {
        switch s {
        case .attack: return "Vua dẫn toàn bộ lính đánh \(h.attackName.isEmpty ? "nước gần nhất" : h.attackName): giết Vua, phá nhà chính"
        case .raid: return "Vua dẫn toàn bộ lính phá nhà kho \(h.attackName.isEmpty ? "nước gần nhất" : h.attackName), mang tài nguyên về"
        case .patrol: return "Lính đi khắp đất nước"
        case .defend: return "Lính đứng nhiều vòng quanh nhà chính, thủ mạnh hơn 25%"
        case .auto: return "Khi bật Chiến tranh (nút ⚔️ trên thanh), nước này đánh phá nước khác từ ngoài vào trong"
        }
    }
}

/// Bảng khi chạm nhà chính nước khác: Tấn công (kéo toàn bộ lính sang đánh) hoặc Bảo vệ (gửi 1/3 lính sang giữ).
struct ForeignPanel: View {
    @ObservedObject var model: GameModel
    let target: ForeignTarget
    let onClose: () -> Void

    var body: some View {
        let h = model.hud
        GamePanel(title: target.name, team: h.myTeam, onClose: onClose) {
            VStack(spacing: 8) {
                let picked = h.pick != nil && h.pick != .king && h.pick != .villagers
                let who = picked ? "lính đang chọn" : "toàn bộ lính"
                HStack(spacing: 8) {
                    Button {
                        model.setStance(.attack, target: target.code, useSelected: picked, building: target.strike ? target.building : nil)
                        onClose()
                    } label: {
                        VStack(spacing: 2) {
                            Text(target.strike ? "⚔️ Đánh nhà này" : "⚔️ Tấn công").font(.system(size: 15, weight: .heavy, design: .rounded)).outlined()
                            Text(target.strike ? "Sập \(target.buildingKind?.title ?? "nhà") rồi về" : "Vua dẫn \(who) chiếm cả nước").font(.system(size: 10, weight: .bold, design: .rounded)).outlined(Color(rgb: 0xFFF3B0))
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GameButtonStyle(red: true))
                    Button {
                        model.setStance(.raid, target: target.code, useSelected: picked)
                        onClose()
                    } label: {
                        VStack(spacing: 2) {
                            Text("💰 Cướp").font(.system(size: 15, weight: .heavy, design: .rounded)).outlined()
                            Text("Phá nhà kho, lấy của").font(.system(size: 10, weight: .bold, design: .rounded)).outlined(Color(rgb: 0xFFF3B0))
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GameButtonStyle(red: true))
                }
                Button {
                    model.protect(h.guarding == target.code ? nil : target.code)
                    onClose()
                } label: {
                    VStack(spacing: 2) {
                        Text(h.guarding == target.code ? "🛡 Gọi về" : "🛡 Bảo vệ").font(.system(size: 15, weight: .heavy, design: .rounded)).outlined()
                        Text(h.guarding == target.code ? "Lính bảo vệ trở về nước bạn" : "Gửi 1/3 lính sang giữ").font(.system(size: 10, weight: .bold, design: .rounded)).outlined(Color(rgb: 0xFFF3B0))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(GameButtonStyle())
                Text(target.strike ? "Chỉ đánh sập \(target.buildingKind?.title ?? "nhà này") rồi kéo quân về. Muốn chiếm cả nước thì chạm nhà chính." : "Chiếm cả nước: giết Vua, đánh sập mọi nhà từ ngoài vào trong. Cướp: phá nhà kho, lấy hết tài nguyên trong kho.")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .outlined()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Chọn chế độ cho cả một loại lính: Chiến đấu, Bảo vệ Vua, Tuần tra (nút gỗ, nút đang chọn màu đỏ).
struct ModePicker: View {
    @ObservedObject var model: GameModel
    let type: SoldierType
    let mode: UnitMode
    var vertical = false

    var body: some View {
        let layout = vertical ? AnyLayout(VStackLayout(alignment: .leading, spacing: 5)) : AnyLayout(HStackLayout(spacing: 6))
        layout {
            ForEach(UnitMode.allCases, id: \.self) { m in
                Button { model.setMode(type, m) } label: {
                    HStack(spacing: 3) {
                        Text(icon(m)).font(.system(size: 12))
                        Text(m.title).font(.system(size: 11, weight: .heavy, design: .rounded)).lineLimit(1).outlined()
                    }
                }
                .buttonStyle(GameButtonStyle(red: m == mode))
                .accessibilityLabel("\(type.title): \(m.title)")
            }
        }
    }

    private func icon(_ m: UnitMode) -> String {
        switch m {
        case .fight: return "⚔️"
        case .guardKing: return "👑"
        case .patrol: return "🚩"
        }
    }
}

struct ArmyBar: View {
    @ObservedObject var model: GameModel

    var body: some View {
        let h = model.hud
        // Xếp dọc: cột chọn quân sát mép trái (ngay trên nút thanh kiếm), bên cạnh là lệnh của quân đang chọn.
        HStack(alignment: .bottom, spacing: 8) {
            VStack(spacing: 5) {
                // Đang xem một nước khác: do thám và ngoại giao.
                if !h.foeName.isEmpty {
                    Text(h.relation.isEmpty ? h.foeName : "\(h.foeName) · \(h.relation)").font(.system(size: 10, weight: .heavy, design: .rounded)).outlined()
                    Button { model.scout() } label: { Text("🔍 Do thám").font(.system(size: 11, weight: .heavy, design: .rounded)).outlined() }.buttonStyle(GameButtonStyle())
                    if h.relation.isEmpty {
                        Button { model.treaty(.truce) } label: { Text("🕊️ Hòa hoãn").font(.system(size: 11, weight: .heavy, design: .rounded)).outlined() }.buttonStyle(GameButtonStyle())
                        Button { model.tribute() } label: { Text("💰 Đòi cống").font(.system(size: 11, weight: .heavy, design: .rounded)).outlined() }.buttonStyle(GameButtonStyle())
                    } else {
                        if !h.relation.hasPrefix("🤝") {
                            Button { model.treaty(.alliance) } label: { Text("🤝 Liên minh").font(.system(size: 11, weight: .heavy, design: .rounded)).outlined() }.buttonStyle(GameButtonStyle())
                        }
                        Button { model.breakTreaty() } label: { Text("💢 Hủy hiệp ước").font(.system(size: 11, weight: .heavy, design: .rounded)).outlined() }.buttonStyle(GameButtonStyle())
                    }
                }
                // Đội hình lưu nhanh 1-2-3.
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { i in
                        let label = i < h.squadLabels.count ? h.squadLabels[i] : ""
                        Button { model.squad(i) } label: {
                            Text(label.isEmpty ? "\(i + 1)" : "\(i + 1)·\(label)").font(.system(size: 10, weight: .heavy, design: .rounded)).outlined().lineLimit(1).fixedSize()
                        }
                        .buttonStyle(GameButtonStyle())
                        .opacity(h.squadActive == i ? 1 : 0.85)
                    }
                }
                // Nước bạn đang bị đánh mà còn lính ở thuộc địa: cứu viện một chạm.
                if h.rescue > 0 {
                    Button { model.rescue() } label: {
                        Text("🛡️ Cứu viện (\(h.rescue))").font(.system(size: 11, weight: .heavy, design: .rounded)).outlined()
                    }
                    .buttonStyle(GameButtonStyle())
                }
                // Đang xem thuộc địa của mình có lính đóng: gọi hết về thủ đô.
                if h.onColony {
                    Button { model.colonyDefend() } label: {
                        Text(h.colonyDefend ? "🛡 Bảo vệ: BẬT" : "🛡 Bảo vệ").font(.system(size: 11, weight: .heavy, design: .rounded)).outlined()
                    }
                    .buttonStyle(GameButtonStyle(red: h.colonyDefend))
                }
                if h.garrisonHere > 0 {
                    Button { model.recallColony() } label: {
                        Text("🏠 Về thủ đô (\(h.garrisonHere))").font(.system(size: 11, weight: .heavy, design: .rounded)).outlined()
                    }
                    .buttonStyle(GameButtonStyle())
                }
                chip(.all, count: h.army.reduce(0, +), enabled: h.army.reduce(0, +) > 0 || h.kingAlive) {
                    VStack(spacing: 0) {
                        PixelIcon(image: Art.icon(5), size: 22)
                        Text("Tất cả").font(.system(size: 9, weight: .black, design: .rounded)).foregroundStyle(Ink.dark)
                    }
                }
                // Tu sĩ, Pháp sư chỉ hiện khi đã có (giữ thanh chọn quân gọn).
                if h.army[4] > 0 { chip(.type(.mage), count: h.army[4], enabled: true) { portrait("Mage") } }
                if h.army[3] > 0 { chip(.type(.monk), count: h.army[3], enabled: true) { portrait("Monk") } }
                if h.army[5] > 0 { chip(.type(.witch), count: h.army[5], enabled: true) { portrait("Witch") } }
                if h.army[6] > 0 { chip(.type(.prophet), count: h.army[6], enabled: true) { portrait("Monk") } }
                chip(.type(.lancer), count: h.army[2], enabled: h.army[2] > 0) { portrait("Lancer") }
                chip(.type(.archer), count: h.army[1], enabled: h.army[1] > 0) { portrait("Archer") }
                chip(.type(.warrior), count: h.army[0], enabled: h.army[0] > 0) { portrait("Warrior") }
                chip(.villagers, count: h.villagers, enabled: h.villagers > 0) { portrait("Pawn") }
                chip(.king, count: nil, enabled: h.kingAlive) {
                    Image(uiImage: Art.crownImage).interpolation(.none).resizable().scaledToFit().frame(width: 28, height: 20)
                }
            }
            if let p = h.pick {
                VStack(alignment: .leading, spacing: 6) {
                    if let t = p.soldierType, let u = h.units.first(where: { $0.type == t }) {
                        ModePicker(model: model, type: t, mode: u.mode, vertical: true)
                    }
                    Text(h.onOwnMap ? hint(p) : "Đang về nước bạn…")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(Ink.dark)
                        .frame(maxWidth: 190, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(SkinView(skin: .paper, px: 0.16))
                    HStack(spacing: 6) {
                        if p == .villagers {
                            Button { model.jobsOpen = true } label: {
                                Text("Chia việc").font(.system(size: 12, weight: .heavy, design: .rounded)).outlined()
                            }
                            .buttonStyle(GameButtonStyle())
                        }
                        if let t = p.soldierType {
                            Button { model.unitPanel = t } label: {
                                HStack(spacing: 3) {
                                    Image(uiImage: Art.starImage).interpolation(.none).resizable().frame(width: 14, height: 14)
                                    Text("Nâng cấp").font(.system(size: 12, weight: .heavy, design: .rounded)).outlined()
                                }
                            }
                            .buttonStyle(GameButtonStyle())
                        }
                        if sent(p, h) {
                            Button { model.releasePick() } label: {
                                Text("Thả tự do").font(.system(size: 12, weight: .heavy, design: .rounded)).outlined()
                            }
                            .buttonStyle(GameButtonStyle(red: true))
                        }
                    }
                }
                .transition(.move(edge: .leading).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 8)
    }

    private func hint(_ p: ArmyPick) -> String {
        switch p {
        case .king: return "Chạm bản đồ để Vua đi tới"
        case .villagers: return "Chạm bản đồ để dân tới làm"
        case .all: return "Chạm bản đồ: Vua và lính tới cắm cờ, canh gác quanh cờ"
        default: return "Chạm bản đồ để lính đi tới"
        }
    }

    private func sent(_ p: ArmyPick, _ h: HUDSnapshot) -> Bool {
        switch p {
        case .king: return h.kingOrdered
        case .villagers: return h.villagersSent
        default: return h.ordered > 0
        }
    }

    private func portrait(_ art: String) -> some View {
        Image(uiImage: Art.portrait(model.hud.myTeam, art))
            .interpolation(.none)
            .resizable()
            .frame(width: 32, height: 32)
    }

    private func chip<C: View>(_ p: ArmyPick, count: Int?, enabled: Bool, @ViewBuilder _ content: () -> C) -> some View {
        let selected = model.hud.pick == p
        return Button { model.select(p) } label: {
            content()
                .frame(width: 46, height: 46)
                .background(SkinView(skin: selected ? .blueButton : .paper, px: 0.16))
                .overlay(alignment: .bottomTrailing) {
                    if let count {
                        Text("\(count)")
                            .font(.system(size: 12, weight: .black, design: .rounded).monospacedDigit())
                            .outlined()
                            .padding(.trailing, 4)
                            .padding(.bottom, 2)
                    }
                }
                .saturation(enabled ? 1 : 0)
                .opacity(enabled ? 1 : 0.6)
        }
        .buttonStyle(.plain)
        .disabled(!enabled && !selected)
    }
}

/// Bảng xây dựng (nút búa): chỉ các loại nhà xây mới. Nhà chưa mở thì khóa, ghi cần Thành cấp mấy.
/// Nâng cấp thì chạm thẳng vào từng nhà trên bản đồ.
/// Cột icon các nhà đã xây có luyện lính (🏡), xếp dọc giống cột chọn lính. Chạm một nhà để mở bảng luyện lính của nhà đó.
struct HouseBar: View {
    @ObservedObject var model: GameModel
    let onDone: () -> Void

    var body: some View {
        let rows = model.hud.build.filter { !$0.isNew && $0.kind.trains }
        VStack(spacing: 5) {
            ForEach(rows) { row in
                Button {
                    if case let .upgrade(id) = row.action { model.upgrade = UpgradeTarget(id: id) }
                    onDone()
                } label: {
                    Image(uiImage: Art.image(row.image))
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .padding(5)
                        .frame(width: 46, height: 46)
                        .background(SkinView(skin: .paper, px: 0.16))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(row.name)
            }
            if rows.isEmpty {
                Text("Chưa có nhà luyện lính")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .foregroundStyle(Ink.dark)
                    .multilineTextAlignment(.center)
                    .frame(width: 70)
                    .padding(6)
                    .background(SkinView(skin: .paper, px: 0.16))
            }
        }
        .padding(.leading, 4)
    }
}

struct BuildPanel: View {
    @ObservedObject var model: GameModel
    let onClose: () -> Void

    var body: some View {
        let h = model.hud
        let rows = h.build.filter(\.isNew)
        GamePanel(title: "Xây dựng", team: h.myTeam, onClose: onClose) {
            HStack(spacing: 12) {
                Amount(icon: 2, value: h.myWood, size: 20, onPaper: false)
                Amount(icon: 4, value: h.myMeat, size: 20, onPaper: false)
                Spacer(minLength: 0)
                Text("Chạm vào nhà để nâng cấp")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .outlined()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.bottom, 8)
            if rows.isEmpty {
                PaperCard {
                    Text("Đã xây đủ. Lên cấp Thành chính để mở thêm.")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(Ink.dark)
                }
            } else {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(rows) { row in
                            BuildCard(row: row, wood: h.myWood, meat: h.myMeat) { model.perform(row.action) }
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxHeight: 290)
            }
        }
    }
}

/// Giá: biểu tượng + số, đỏ khi chưa đủ.
struct CostTag: View {
    let icon: Int
    let cost: Int
    let have: Int

    var body: some View {
        HStack(spacing: 2) {
            PixelIcon(image: Art.icon(icon), size: 15)
            Text("\(cost)")
                .font(.system(size: 11, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(have >= cost ? Ink.dark : Ink.bad)
                .fixedSize()
        }
    }
}

struct BuildCard: View {
    let row: BuildRow
    let wood: Int
    let meat: Int
    let action: () -> Void

    var body: some View {
        PaperCard {
            HStack(spacing: 10) {
                Image(uiImage: Art.image(row.image))
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 50, height: 50)
                    .saturation(row.needCastle == nil ? 1 : 0)
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.name.isEmpty ? row.title : row.name)
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(Ink.dark)
                    Text(row.detail)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(Ink.soft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                if let n = row.needCastle {
                    VStack(spacing: 2) {
                        Image(systemName: "lock.fill").font(.system(size: 15, weight: .bold))
                        Text("Thành cấp \(n)").font(.system(size: 11, weight: .heavy, design: .rounded))
                    }
                    .foregroundStyle(Ink.soft)
                    .frame(width: 84)
                } else if let st = row.status {
                    Text(st)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(Ink.soft)
                        .multilineTextAlignment(.center)
                        .frame(width: 92)
                } else if let c = row.cost {
                    VStack(spacing: 4) {
                        Button(action: action) {
                            Text("Xây").font(.system(size: 14, weight: .heavy, design: .rounded)).outlined()
                        }
                        .buttonStyle(GameButtonStyle(enabled: row.enabled))
                        .disabled(!row.enabled)
                        HStack(spacing: 5) {
                            CostTag(icon: 2, cost: c.wood, have: wood)
                            CostTag(icon: 4, cost: c.meat, have: meat)
                        }
                    }
                    .frame(width: 92)
                }
            }
        }
        .opacity(row.needCastle == nil ? 1 : 0.8)
    }
}

/// Bảng thăng cấp khi chạm vào một nhà: hình, sao cấp, tác dụng, giá lên cấp kế tiếp, nút Thăng cấp.
struct UpgradePanel: View {
    @ObservedObject var model: GameModel
    let buildingId: Int
    let onClose: () -> Void
    @State private var confirmDemolish = false

    var body: some View {
        let h = model.hud
        let row = h.build.first { $0.action == .upgrade(buildingId) }
        GamePanel(title: row?.name ?? "Công trình", team: h.myTeam, onClose: onClose) {
            if let row {
                content(row, h)
            } else {
                Text("Công trình không còn").font(.system(size: 14, weight: .bold, design: .rounded)).outlined()
            }
        }
    }

    @ViewBuilder
    private func content(_ row: BuildRow, _ h: HUDSnapshot) -> some View {
        VStack(spacing: 10) {
            PaperCard {
                HStack(spacing: 12) {
                    Image(uiImage: Art.image(row.image))
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 78, height: 78)
                    VStack(alignment: .leading, spacing: 4) {
                        if row.ruined {
                            Text("🏚️ Nhà đã sập").font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundStyle(Ink.bad)
                        }
                        HStack(spacing: 6) {
                            Text("Cấp \(row.level)/\(row.maxLevel)")
                                .font(.system(size: 15, weight: .heavy, design: .rounded))
                                .foregroundStyle(Ink.dark)
                            StarRow(count: row.level, size: 15)
                        }
                        Text(row.detail)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(Ink.soft)
                            .fixedSize(horizontal: false, vertical: true)
                        if let u = row.unlock, !u.isEmpty, !row.ruined {
                            Text("Lên cấp \(row.level + 1) mở: \(u)")
                                .font(.system(size: 12, weight: .heavy, design: .rounded))
                                .foregroundStyle(Ink.good)
                        }
                    }
                }
            }
            if row.kind == .castle { nationStats(h) }
            // Giá, Thăng cấp và Phá dỡ cùng một dòng.
            HStack(spacing: 8) {
                if let c = row.cost {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 8) {
                            Amount(icon: 2, value: h.myWood, need: c.wood, size: 18, onPaper: false)
                            Amount(icon: 4, value: h.myMeat, need: c.meat, size: 18, onPaper: false)
                        }
                        if c.gold > 0 || c.stone > 0 {
                            HStack(spacing: 8) {
                                Amount(icon: 3, value: h.myGold, need: c.gold, size: 18, onPaper: false)
                                Amount(icon: 13, value: h.myStone, need: c.stone, size: 18, onPaper: false)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                    Button { model.perform(row.action) } label: {
                        Text(row.ruined ? "🔨 Sửa nhà" : "Thăng cấp \(row.level + 1)").font(.system(size: 14, weight: .heavy, design: .rounded)).outlined()
                            .lineLimit(1).fixedSize()
                    }
                    .buttonStyle(GameButtonStyle(enabled: row.enabled))
                    .disabled(!row.enabled)
                } else {
                    Text("Cấp tối đa")
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .outlined(Ink.gold)
                    Spacer(minLength: 0)
                }
                if row.refund != nil {
                    Button {
                        if confirmDemolish { model.demolish(buildingId) } else { confirmDemolish = true }
                    } label: {
                        Text(confirmDemolish ? "Chắc chưa?" : "Phá dỡ").font(.system(size: 14, weight: .heavy, design: .rounded)).outlined()
                            .lineLimit(1).fixedSize()
                    }
                    .buttonStyle(GameButtonStyle(red: true))
                }
            }
            Text(row.refund.map { "Giữ và kéo nhà để dời chỗ · phá dỡ hoàn \($0.wood) gỗ, \($0.meat) thịt" } ?? "Giữ và kéo nhà để dời chỗ")
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .outlined(confirmDemolish ? Color(rgb: 0xFF8A7A) : .white)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            // Nhà luyện lính: mua lính bằng thanh trượt, nâng cấp loại lính.
            if row.kind.trains && !row.ruined {
                let units = h.units.filter { $0.type.trainedAt == row.kind }
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(units) { u in TrainCard(model: model, unit: u, team: h.myTeam, room: h.room) }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxHeight: 250)
            }
        }
    }
}

extension UpgradePanel {
    /// Nhà chính: thống kê tài nguyên quốc gia, và nút mở danh sách nhà đã xây (luyện lính, nâng cấp từng nhà).
    @ViewBuilder
    func nationStats(_ h: HUDSnapshot) -> some View {
        PaperCard {
            VStack(alignment: .leading, spacing: 6) {
                Text("Quốc gia").font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundStyle(Ink.dark)
                HStack(spacing: 10) {
                    statItem(PixelIcon(image: Art.icon(2), size: 16), h.myWood)
                    statItem(PixelIcon(image: Art.icon(4), size: 16), h.myMeat)
                    statItem(PixelIcon(image: Art.icon(3), size: 16), h.myGold)
                    statItem(PixelIcon(image: Art.icon(13), size: 16), h.myStone)
                }
                HStack(spacing: 10) {
                    statItem(Image(uiImage: Art.portrait(h.myTeam, "Pawn")).interpolation(.none).resizable().frame(width: 16, height: 16), h.villagers, "dân")
                    statItem(PixelIcon(image: Art.icon(5), size: 15), h.army.reduce(0, +), "lính")
                    statItem(Text("🏠").font(.system(size: 13)), h.buildingCount, "nhà")
                    if h.colonyCount > 0 { statItem(Text("🚩").font(.system(size: 13)), h.colonyCount, "thuộc địa") }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        PaperCard {
            VStack(alignment: .leading, spacing: 5) {
                Text("🏛️ Kỳ quan").font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundStyle(Ink.dark)
                if h.wonderPct >= 0 {
                    Text("Đang xây: \(h.wonderPct)% · giữ thủ đô để thắng ván").font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundStyle(Ink.dark)
                } else {
                    Text("Thành cấp \(Config.wonderCastle), tốn \(Config.wonderCost.wood) gỗ, \(Config.wonderCost.meat) thịt, \(Config.wonderCost.gold) vàng, \(Config.wonderCost.stone) đá. Xây \(Int(Config.wonderSeconds / 60)) phút mà thủ đô còn đứng là thắng ván.")
                        .font(.system(size: 9, weight: .semibold, design: .rounded)).foregroundStyle(Ink.dark.opacity(0.7))
                    Button { model.wonder() } label: { Text("🏛️ Xây Kỳ quan").font(.system(size: 11, weight: .heavy, design: .rounded)).outlined().lineLimit(1).fixedSize() }
                        .buttonStyle(GameButtonStyle())
                }
                if !h.wonderFoe.isEmpty {
                    Text("⚠️ \(h.wonderFoe) đang xây Kỳ quan!").font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundStyle(.red)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        PaperCard {
            VStack(alignment: .leading, spacing: 4) {
                Text("🎯 Nhiệm vụ").font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundStyle(Ink.dark)
                ForEach(Array(h.missionTitles.enumerated()), id: \.offset) { i, title in
                    let p = i < h.missionProgress.count ? h.missionProgress[i] : 0
                    let g = i < h.missionGoals.count ? h.missionGoals[i] : 1
                    Text(title.hasPrefix("✅") ? title : "\(title) (\(p)/\(g))").font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(Ink.dark)
                }
                Text("📊 Hạ \(h.statKills) lính · mất \(h.statLosses) · thắng \(h.statWon) / thua \(h.statLost) trận · khai thác \(Amount.short(h.statGathered))")
                    .font(.system(size: 10, weight: .heavy, design: .rounded)).foregroundStyle(Ink.dark.opacity(0.8))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        PaperCard {
            VStack(alignment: .leading, spacing: 5) {
                Text("🔬 Công nghệ").font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundStyle(Ink.dark)
                ForEach(Array(Tech.allCases.enumerated()), id: \.offset) { i, t in
                    let lv = i < h.techLevels.count ? h.techLevels[i] : 0
                    let next = lv + 1
                    let cost = t.cost(level: next)
                    HStack(spacing: 6) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text("\(t.icon) \(t.title) \(lv)/\(Tech.maxLevel)").font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundStyle(Ink.dark)
                            Text(t.effect).font(.system(size: 9, weight: .semibold, design: .rounded)).foregroundStyle(Ink.dark.opacity(0.7))
                        }
                        Spacer(minLength: 4)
                        if let c = cost {
                            let ok = h.myCastle >= Tech.needsCastle(level: next)
                            Button { model.tech(t) } label: {
                                Text(ok ? "\(c.wood)🪵 \(c.meat)🍖 \(c.gold)🪙 \(c.stone)🪨" : "Thành cấp \(Tech.needsCastle(level: next))")
                                    .font(.system(size: 10, weight: .heavy, design: .rounded)).outlined().lineLimit(1).fixedSize()
                            }
                            .buttonStyle(GameButtonStyle())
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        Button {
            onClose()
            model.houseList = true
        } label: {
            Text("🏘️ Nhà đã xây").font(.system(size: 14, weight: .heavy, design: .rounded)).outlined()
                .lineLimit(1).fixedSize()
        }
        .buttonStyle(GameButtonStyle())
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func statItem<V: View>(_ icon: V, _ value: Int, _ label: String = "") -> some View {
        HStack(spacing: 3) {
            icon
            Text(label.isEmpty ? Amount.short(value) : "\(Amount.short(value)) \(label)")
                .font(.system(size: 13, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(Ink.dark)
                .lineLimit(1)
                .fixedSize()
        }
    }
}

/// Bản đồ nhỏ đã thu gọn: một tấm gỗ nhỏ có hình thu nhỏ của bản đồ, chạm để mở lại.
struct MiniMapTab: View {
    let hud: HUDSnapshot
    let onOpen: () -> Void

    var body: some View {
        let map = EuropeMap.world ?? EuropeMap.shared
        let reg = MiniMapView.region(hud.dots, cols: CGFloat(map?.cols ?? 888), rows: CGFloat(map?.rows ?? 569))
        Button(action: onOpen) {
            Image(uiImage: MiniMapView.crop(reg, cols: CGFloat(map?.cols ?? 888)))
                .interpolation(.none)
                .resizable()
                .frame(width: 48, height: 32)
                .overlay {
                    Canvas { ctx, size in
                        let s = size.width / reg.width
                        for d in hud.dots {
                            let p = CGPoint(x: (CGFloat(d.col + 0.5) - reg.minX) * s, y: (CGFloat(d.row + 0.5) - reg.minY) * s)
                            let r = CGRect(x: p.x - 2.5, y: p.y - 2.5, width: 5, height: 5)
                            ctx.fill(Path(ellipseIn: r), with: .color(d.alive ? Color(rgb: d.color) : Color(rgb: 0x7A7A7A)))
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .padding(6)
                .background(SkinView(skin: .wood, px: 0.1))
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "plus.magnifyingglass").font(.system(size: 10, weight: .black)).outlined()
                        .padding(3)
                        .background(Circle().fill(Color(rgb: 0x3C6FD1)))
                        .offset(x: 4, y: 4)
                }
        }
        .buttonStyle(.plain)
        .padding(.top, 2)
        .accessibilityLabel("Mở bản đồ")
    }
}

/// Một loại lính trong nhà luyện: số có, đang luyện; thanh trượt chọn số lính mua, giá, thời gian; nút Mua và Nâng cấp.
struct TrainCard: View {
    @ObservedObject var model: GameModel
    let unit: UnitInfo
    let team: TeamColor
    let room: Int
    @State private var n = 1.0

    var body: some View {
        let u = unit
        let k = max(1, min(Int(n), u.maxTrain))
        PaperCard {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Image(uiImage: Art.portrait(team, u.type.artName)).interpolation(.none).resizable().frame(width: 34, height: 34)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 4) {
                            Text(u.type.title).font(.system(size: 14, weight: .heavy, design: .rounded)).foregroundStyle(Ink.dark)
                            StarRow(count: u.level, size: 12)
                        }
                        Text(u.queued > 0 ? "Có \(u.count) · đang luyện \(u.queued) · xong sau \(u.queueSeconds) giây" : "Có \(u.count) · \(u.seconds) giây mỗi lính")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(Ink.soft)
                    }
                    Spacer(minLength: 0)
                    if u.hasHome {
                        Button {
                            model.upgrade = nil
                            model.unitPanel = u.type
                        } label: {
                            Image(uiImage: Art.starImage).interpolation(.none).resizable().frame(width: 16, height: 16)
                        }
                        .buttonStyle(GameButtonStyle())
                        .accessibilityLabel("Nâng cấp \(u.type.title)")
                    }
                }
                if let needs = u.needs {
                    Text(needs).font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(Ink.soft)
                } else if u.maxTrain == 0 {
                    Text("Chưa đủ tài nguyên để mua")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(Ink.bad)
                } else {
                    HStack(spacing: 8) {
                        if u.maxTrain > 1 {
                            Slider(value: $n, in: 1...Double(u.maxTrain), step: 1)
                                .tint(Color(rgb: 0x3E8E2F))
                        } else {
                            Spacer(minLength: 0)
                        }
                        Text("x\(k)/\(u.maxTrain)").font(.system(size: 13, weight: .black, design: .rounded).monospacedDigit()).foregroundStyle(Ink.dark)
                            .lineLimit(1).fixedSize()
                    }
                    HStack(spacing: 6) {
                        CostTag(icon: 2, cost: u.cost.wood * k, have: model.hud.myWood)
                        CostTag(icon: 4, cost: u.cost.meat * k, have: model.hud.myMeat)
                        Text("· \(u.seconds * k) giây").font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(Ink.soft)
                        Spacer(minLength: 0)
                        Button {
                            model.train(u.type, k)
                            n = 1
                        } label: {
                            Text("Mua \(k)").font(.system(size: 14, weight: .heavy, design: .rounded)).outlined().fixedSize()
                        }
                        .buttonStyle(GameButtonStyle())
                    }
                }
            }
        }
        // Tài nguyên giảm thì thanh trượt cũng co lại, không bao giờ vượt số lính đủ tiền mua.
        .onChange(of: u.maxTrain) { _, m in if n > Double(m) { n = Double(max(1, m)) } }
    }
}

/// Bảng nâng cấp một loại lính (chạm vào lính trên bản đồ, nút sao ở nhà luyện, hoặc Nâng cấp ở hàng chọn quân).
/// Nâng cấp theo loại: mọi lính loại đó, cả lính luyện sau, cùng lên sao. Không phải chọn từng người.
struct UnitPanel: View {
    @ObservedObject var model: GameModel
    let type: SoldierType
    let onClose: () -> Void

    var body: some View {
        let h = model.hud
        let u = h.units.first { $0.type == type } ?? UnitInfo(type: type)
        GamePanel(title: type.title, team: h.myTeam, onClose: onClose) {
            VStack(spacing: 10) {
                PaperCard {
                    HStack(spacing: 12) {
                        Image(uiImage: Art.portrait(h.myTeam, type.artName)).interpolation(.none).resizable().frame(width: 64, height: 64)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text("Cấp \(u.level)/3").font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundStyle(Ink.dark)
                                StarRow(count: u.level, size: 15)
                            }
                            Text("Có \(u.count) lính\(u.queued > 0 ? " · đang luyện \(u.queued)" : "") · máu và sức đánh +\(Int(Kingdom.starBonus * 100 * Double(u.level - 1)))%")
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundStyle(Ink.soft)
                            Text("Nâng cấp cần vàng và đá, áp dụng cho mọi \(type.title), cả lính luyện sau.")
                                .font(.system(size: 12, weight: .heavy, design: .rounded))
                                .foregroundStyle(Ink.good)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                ModePicker(model: model, type: type, mode: u.mode)
                HStack(spacing: 8) {
                    if let c = u.upgrade {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 8) {
                                Amount(icon: 3, value: h.myGold, need: c.gold, size: 19, onPaper: false)
                                Amount(icon: 13, value: h.myStone, need: c.stone, size: 19, onPaper: false)
                            }
                            HStack(spacing: 8) {
                                Amount(icon: 2, value: h.myWood, need: c.wood, size: 16, onPaper: false)
                                Amount(icon: 4, value: h.myMeat, need: c.meat, size: 16, onPaper: false)
                            }
                        }
                        Spacer(minLength: 0)
                        let ok = u.hasHome && h.myWood >= c.wood && h.myMeat >= c.meat && h.myGold >= c.gold && h.myStone >= c.stone
                        Button { model.research(type) } label: {
                            Text("Lên \(u.level + 1) sao").font(.system(size: 14, weight: .heavy, design: .rounded)).outlined().fixedSize()
                        }
                        .buttonStyle(GameButtonStyle(enabled: ok))
                        .disabled(!ok)
                    } else {
                        Text("Đã đạt 3 sao").font(.system(size: 15, weight: .heavy, design: .rounded)).outlined(Ink.gold)
                        Spacer(minLength: 0)
                    }
                }
                if !u.hasHome {
                    Text("Cần \(type.trainedAt.title) để luyện và nâng cấp \(type.title)")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .outlined()
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    TrainCard(model: model, unit: u, team: h.myTeam, room: h.room)
                }
            }
        }
    }
}

/// Bảng chia việc cho dân làng: mỗi việc một dòng, nút bớt / thêm (thêm thì lấy người từ việc đông nhất).
struct JobsPanel: View {
    @ObservedObject var model: GameModel
    let onClose: () -> Void

    var body: some View {
        let h = model.hud
        GamePanel(title: "Chia việc · \(h.villagers) dân", team: h.myTeam, onClose: onClose) {
            VStack(spacing: 6) {
                ForEach(Array(Job.allCases.enumerated()), id: \.offset) { i, job in
                    PaperCard {
                        HStack(spacing: 10) {
                            PixelIcon(image: Art.icon(icon(job)), size: 26)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(job.title).font(.system(size: 14, weight: .heavy, design: .rounded)).foregroundStyle(Ink.dark)
                                Text(note(job)).font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(Ink.soft)
                            }
                            Spacer(minLength: 0)
                            IconButton(size: 28, red: true, action: { move(job, -1) }) {
                                Image(systemName: "minus").font(.system(size: 12, weight: .black)).outlined()
                            }
                            .disabled(h.jobs[i] == 0)
                            Text("\(h.jobs[i])").font(.system(size: 18, weight: .black, design: .rounded).monospacedDigit()).foregroundStyle(Ink.dark)
                                .frame(width: 30)
                            IconButton(size: 28, action: { move(job, 1) }) {
                                Image(systemName: "plus").font(.system(size: 12, weight: .black)).outlined()
                            }
                        }
                    }
                }
                HStack(spacing: 8) {
                    Button { model.setJobs(nil) } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "wand.and.stars").font(.system(size: 12, weight: .black)).outlined()
                            Text("Tự động").font(.system(size: 13, weight: .heavy, design: .rounded)).outlined()
                        }
                    }
                    .buttonStyle(GameButtonStyle(red: h.jobsAuto))
                    .accessibilityLabel("Chia việc tự động")
                    Text(h.jobsAuto ? "Đang tự động: tài nguyên nào ít thì nhiều dân làm cái đó" : "Đang chia tay · bấm Tự động để dân tự ưu tiên tài nguyên ít")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .outlined()
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                Text("Dân bị quái đánh sẽ đánh lại, yếu thì về nhà dân hồi máu. Dân mới tự chia việc.")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .outlined()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func icon(_ j: Job) -> Int {
        switch j {
        case .wood: return 2
        case .farm, .hunt: return 4
        case .gold: return 3
        case .stone: return 13
        }
    }

    private func note(_ j: Job) -> String {
        switch j {
        case .wood: return "Chặt cây ở rừng, vác gỗ về thành"
        case .farm: return "Làm ruộng bí, ra thịt đều"
        case .hunt: return "Đuổi bắt cừu, ra thịt nhanh hơn"
        case .gold: return "Đào mỏ vàng (nâng cấp lính)"
        case .stone: return "Đục mỏ đá (nâng cấp lính)"
        }
    }

    /// Thêm: lấy một người từ việc đông nhất. Bớt: chuyển một người sang đốn củi (hoặc trồng trọt).
    private func move(_ job: Job, _ d: Int) {
        var plan: [Job: Int] = [:]
        for (i, j) in Job.allCases.enumerated() { plan[j] = model.hud.jobs[i] }
        if d > 0 {
            guard let from = Job.allCases.filter({ $0 != job && (plan[$0] ?? 0) > 0 }).max(by: { (plan[$0] ?? 0) < (plan[$1] ?? 0) }) else { return }
            plan[from]! -= 1
            plan[job, default: 0] += 1
        } else {
            guard (plan[job] ?? 0) > 0 else { return }
            plan[job]! -= 1
            plan[job == .wood ? .farm : .wood, default: 0] += 1
        }
        model.setJobs(plan)
    }
}

/// Hàng sao pixel (cấp công trình).
struct StarRow: View {
    let count: Int
    var size: CGFloat = 14

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<max(0, min(count, 5)), id: \.self) { i in
                Image(uiImage: Art.isRuby(i, of: count) ? Art.rubyStarImage : Art.starImage).interpolation(.none).resizable().frame(width: size, height: size)
            }
        }
    }
}
