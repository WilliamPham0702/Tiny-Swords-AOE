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
final class GameModel: ObservableObject {
    @Published var hud = HUDSnapshot()
    @Published var flashes: [Flash] = []
    @Published var banner: Banner?
    @Published var fast = 1
    /// Công trình người chơi vừa chạm vào (mở bảng thăng cấp).
    @Published var upgrade: UpgradeTarget?
    let scene = GameScene(viewSize: CGSize(width: 390, height: 844))

    init() {
        scene.onHUD = { [weak self] h in
            guard let self, self.hud != h else { return }
            self.hud = h
        }
        scene.onFlash = { [weak self] text in self?.flash(text) }
        scene.onBuildingTap = { [weak self] id in self?.upgrade = UpgradeTarget(id: id) }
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
    func demolish(_ id: Int) {
        if let msg = scene.demolish(id) { flash(msg) }
        upgrade = nil
    }
    func releasePick() { scene.releasePick() }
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
    @State private var mapOpen = true

    private var panelOpen: Bool { showBuild || model.upgrade != nil }

    var body: some View {
        ZStack(alignment: .bottom) {
            SpriteView(scene: model.scene, preferredFramesPerSecond: 60, options: [.ignoresSiblingOrder])
                .ignoresSafeArea()
            VStack(spacing: 6) {
                HStack(alignment: .top, spacing: 6) {
                    VStack(alignment: .leading, spacing: 4) {
                        TopHUD(hud: model.hud)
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
                    Spacer(minLength: 0)
                    if mapOpen {
                        MiniMapView(hud: model.hud, onTap: { model.overview() }, onFocus: { model.focus($0) }, onZoom: { model.scene.zoomStep($0) })
                            .overlay(alignment: .topLeading) {
                                IconButton(size: 22, red: true, action: { mapOpen = false }) {
                                    Image(systemName: "minus").font(.system(size: 11, weight: .black)).outlined()
                                }
                                .offset(x: -4, y: -4)
                                .accessibilityLabel("Thu nhỏ bản đồ")
                            }
                            .transition(.scale(scale: 0.2, anchor: .topTrailing).combined(with: .opacity))
                    } else {
                        IconButton(size: 40, action: { mapOpen = true }) {
                            Image(systemName: "map.fill").font(.system(size: 17, weight: .bold)).outlined()
                        }
                        .padding(6)
                        .accessibilityLabel("Mở bản đồ")
                    }
                }
                .padding(.horizontal, 8)
                Spacer(minLength: 0)
                if model.hud.canCommand && !panelOpen && (showArmy || model.hud.pick != nil) { ArmyBar(model: model) }
                bottomBar
            }
            flashLayer
            if showBuild {
                BuildPanel(model: model) { showBuild = false }
                    .padding(.horizontal, 6)
                    .padding(.bottom, 4)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if let t = model.upgrade {
                UpgradePanel(model: model, buildingId: t.id) { model.upgrade = nil }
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
        .onChange(of: model.upgrade) { _, new in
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
        default: break
        }
    }

    private var bottomBar: some View {
        HStack(alignment: .bottom, spacing: 18) {
            IconButton(size: 46, action: {
                model.upgrade = nil
                showBuild.toggle()
            }) {
                PixelIcon(image: Art.icon(1), size: 28)
            }
            .overlay(alignment: .topTrailing) {
                if model.hud.build.contains(where: { $0.isNew && $0.enabled }) {
                    Circle().fill(Color(rgb: 0x4CD964)).frame(width: 12, height: 12)
                        .overlay(Circle().stroke(.white, lineWidth: 1.5))
                        .offset(x: 6, y: -6)
                }
            }
            .accessibilityLabel("Xây dựng")
            if model.hud.canCommand {
                IconButton(size: 46, red: showArmy || model.hud.pick != nil, action: {
                    if showArmy || model.hud.pick != nil {
                        showArmy = false
                        model.select(nil)
                    } else {
                        showArmy = true
                    }
                }) {
                    PixelIcon(image: Art.icon(5), size: 28)
                }
                .accessibilityLabel("Quân")
            }
            Spacer(minLength: 0)
            IconButton(size: 36, action: { model.gift() }) {
                Image(systemName: "gift.fill").font(.system(size: 17, weight: .bold)).outlined(Color(rgb: 0xFFD23F))
            }
            .accessibilityLabel("Quà thử nghiệm")
            IconButton(size: 36, action: { model.toggleFast() }) {
                Text("x\(model.fast)").font(.system(size: 14, weight: .heavy, design: .rounded)).outlined()
            }
            .accessibilityLabel("Tua nhanh")
            IconButton(size: 36, action: { showSettings = true }) {
                PixelIcon(image: Art.icon(10), size: 24)
            }
            .overlay(alignment: .topTrailing) {
                if case .available = updater.state {
                    Circle().fill(.red).frame(width: 10, height: 10).offset(x: 5, y: -5)
                }
            }
            .accessibilityLabel("Cài đặt")
        }
        .padding(.horizontal, 18)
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
        HStack(spacing: 7) {
            Amount(icon: 2, value: hud.myWood, size: 20)
            Amount(icon: 4, value: hud.myMeat, size: 20)
            HStack(spacing: 1) {
                Image(uiImage: Art.portrait(hud.myTeam, "Pawn")).interpolation(.none).resizable().frame(width: 22, height: 22)
                Text("\(hud.villagers)")
                    .font(.system(size: 14, weight: .heavy, design: .rounded).monospacedDigit())
                    .foregroundStyle(Ink.dark)
                    .fixedSize()
            }
            HStack(spacing: 2) {
                PixelIcon(image: Art.icon(5), size: 20)
                Text("\(hud.army.reduce(0, +))/\(hud.soldierCap)")
                    .font(.system(size: 14, weight: .heavy, design: .rounded).monospacedDigit())
                    .foregroundStyle(Ink.dark)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(SkinView(skin: .paper, px: 0.2))
        .overlay(alignment: .bottomLeading) {
            // Đồng hồ đếm tới (thời gian đã chơi), treo dưới dải tài nguyên.
            Text(hud.timer)
                .font(.system(size: 12, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(Ink.dark)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(SkinView(skin: .paper, px: 0.14))
                .offset(x: 6, y: 24)
        }
        .padding(.bottom, 22)
        .allowsHitTesting(false)
    }
}

/// Bản đồ nhỏ trong khung gỗ: điểm đánh dấu 5 nước (vòng vàng là nước bạn, xám gạch chéo là nước đã bị loại),
/// khung trắng là chỗ đang xem. Chạm vào điểm đánh dấu để tới nước đó, chạm chỗ khác để xem toàn vùng.
/// Hai kính lúp ở góc dưới để thu nhỏ, phóng to qua 5 mức.
struct MiniMapView: View {
    let hud: HUDSnapshot
    let onTap: () -> Void
    let onFocus: (String) -> Void
    let onZoom: (Int) -> Void

    var body: some View {
        let map = EuropeMap.world ?? EuropeMap.shared
        let cols = CGFloat(map?.cols ?? 888), rows = CGFloat(map?.rows ?? 569)
        // Chỉ vẽ vùng quanh 5 nước trong trận để các điểm đánh dấu tách nhau, dễ chạm.
        let reg = MiniMapView.region(hud.dots, cols: cols, rows: rows)
        let w: CGFloat = 150, h = w * reg.height / reg.width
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
struct ArmyBar: View {
    @ObservedObject var model: GameModel

    var body: some View {
        let h = model.hud
        VStack(spacing: 6) {
            if let p = h.pick {
                HStack(spacing: 8) {
                    Text(h.onOwnMap ? hint(p) : "Đang về nước bạn…")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(Ink.dark)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(SkinView(skin: .paper, px: 0.16))
                    if sent(p, h) {
                        Button { model.releasePick() } label: {
                            Text("Thả tự do").font(.system(size: 12, weight: .heavy, design: .rounded)).outlined()
                        }
                        .buttonStyle(GameButtonStyle(red: true))
                    }
                }
            }
            HStack(spacing: 6) {
                chip(.king, count: nil, enabled: h.kingAlive) {
                    Image(uiImage: Art.crownImage).interpolation(.none).resizable().scaledToFit().frame(width: 28, height: 20)
                }
                chip(.villagers, count: h.villagers, enabled: h.villagers > 0) { portrait("Pawn") }
                chip(.type(.warrior), count: h.army[0], enabled: h.army[0] > 0) { portrait("Warrior") }
                chip(.type(.archer), count: h.army[1], enabled: h.army[1] > 0) { portrait("Archer") }
                chip(.type(.lancer), count: h.army[2], enabled: h.army[2] > 0) { portrait("Lancer") }
                chip(.all, count: h.army.reduce(0, +), enabled: h.army.reduce(0, +) > 0) { PixelIcon(image: Art.icon(5), size: 26) }
            }
        }
        .padding(.horizontal, 8)
    }

    private func hint(_ p: ArmyPick) -> String {
        switch p {
        case .king: return "Chạm bản đồ để Vua đi tới"
        case .villagers: return "Chạm bản đồ để dân tới làm"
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
                        if let u = row.unlock, !u.isEmpty {
                            Text("Lên cấp \(row.level + 1) mở: \(u)")
                                .font(.system(size: 12, weight: .heavy, design: .rounded))
                                .foregroundStyle(Ink.good)
                        }
                    }
                }
            }
            if let c = row.cost {
                HStack(spacing: 12) {
                    Amount(icon: 2, value: h.myWood, need: c.wood, size: 22, onPaper: false)
                    Amount(icon: 4, value: h.myMeat, need: c.meat, size: 22, onPaper: false)
                    Spacer(minLength: 0)
                    Button { model.perform(row.action) } label: {
                        Text("Thăng cấp \(row.level + 1)").font(.system(size: 15, weight: .heavy, design: .rounded)).outlined()
                    }
                    .buttonStyle(GameButtonStyle(enabled: row.enabled))
                    .disabled(!row.enabled)
                }
            } else {
                Text("Đã đạt cấp tối đa")
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .outlined(Ink.gold)
            }
            if let r = row.refund {
                HStack(spacing: 8) {
                    Text("Giữ và kéo nhà để dời chỗ")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .outlined()
                        .lineLimit(2)
                    Spacer(minLength: 0)
                    Button {
                        if confirmDemolish { model.demolish(buildingId) } else { confirmDemolish = true }
                    } label: {
                        VStack(spacing: 1) {
                            Text(confirmDemolish ? "Bấm lần nữa để phá" : "Phá dỡ")
                                .font(.system(size: 12, weight: .heavy, design: .rounded))
                                .outlined()
                            Text("hoàn \(r.wood) gỗ · \(r.meat) thịt")
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .outlined()
                        }
                    }
                    .buttonStyle(GameButtonStyle(red: true))
                }
            }
        }
    }
}

/// Hàng sao pixel (cấp công trình).
struct StarRow: View {
    let count: Int
    var size: CGFloat = 14

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<max(0, count), id: \.self) { _ in
                Image(uiImage: Art.starImage).interpolation(.none).resizable().frame(width: size, height: size)
            }
        }
    }
}
