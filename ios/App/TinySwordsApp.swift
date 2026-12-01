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
    let scene = GameScene(viewSize: CGSize(width: 390, height: 844))

    init() {
        scene.onHUD = { [weak self] h in
            guard let self, self.hud != h else { return }
            self.hud = h
        }
        scene.onFlash = { [weak self] text in self?.flash(text) }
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
    func releasePick() { scene.releasePick() }
    func overview() { scene.showOverview() }
    func focus(_ code: String) { scene.focus(code) }

    func toggleFast() {
        let steps = [1, 10, 30]
        fast = steps[((steps.firstIndex(of: fast) ?? 0) + 1) % steps.count]
        scene.fast = Double(fast)
    }
}

extension Color {
    init(rgb: UInt32, opacity: Double = 1) {
        self.init(red: Double((rgb >> 16) & 0xFF) / 255, green: Double((rgb >> 8) & 0xFF) / 255, blue: Double(rgb & 0xFF) / 255, opacity: opacity)
    }
}

private let gold = Color(rgb: 0xFFE066)
private let panel = Color(rgb: 0x14232E)

/// Màn hình chính: bản đồ toàn màn hình; trên cùng một dải HUD mỏng trong mờ (5 nước, thông số nước đang xem,
/// đồng hồ, thanh tiến độ); bản đồ nhỏ châu Âu ở góc trên bên phải; 4 nút nhỏ ở dưới.
struct GameView: View {
    @StateObject private var model = GameModel()
    @StateObject private var updater = Updater()
    @State private var showSettings = false
    @State private var showBuild = false

    var body: some View {
        ZStack {
            SpriteView(scene: model.scene, preferredFramesPerSecond: 60, options: [.ignoresSiblingOrder])
                .ignoresSafeArea()
            VStack(spacing: 6) {
                TopHUD(model: model)
                // Bản đồ nhỏ châu Âu ở góc trên bên phải, ngay dưới dải HUD; dòng trạng thái trận bên trái nó.
                HStack(alignment: .top, spacing: 6) {
                    if !model.hud.status.isEmpty {
                        Text(model.hud.status)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(panel.opacity(0.8), in: RoundedRectangle(cornerRadius: 6))
                            .allowsHitTesting(false)
                    }
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: 6) {
                        MiniMapView(hud: model.hud) { model.overview() }
                        ZoomBar(level: model.hud.zoom) { model.scene.zoomTo($0) }
                    }
                }
                .padding(.horizontal, 8)
                Spacer(minLength: 0)
                if model.hud.canCommand { ArmyBar(model: model) }
                bottomBar
            }
            flashLayer
            if let b = model.banner { bannerView(b) }
        }
        .sheet(isPresented: $showSettings) { SettingsView(updater: updater) }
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
        case "army": model.scene.demoCommand()
        case "world": model.scene.zoomTo(3)
        case "unit": model.scene.zoomTo(0)
        default: break
        }
    }

    private var bottomBar: some View {
        HStack(alignment: .bottom, spacing: 6) {
            // Nút đầu tiên: ngôi nhà, mở bảng xây dựng.
            Button { showBuild = true } label: {
                Image(systemName: "house.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Color(rgb: 0x3A2A10))
                    .frame(width: 44, height: 44)
                    .background(gold, in: Circle())
                    .overlay(Circle().stroke(.white.opacity(0.8), lineWidth: 2))
                    .overlay(alignment: .topTrailing) {
                        if model.hud.build.contains(where: \.enabled) {
                            Circle().fill(Color(rgb: 0x4CD964)).frame(width: 12, height: 12)
                                .overlay(Circle().stroke(.white, lineWidth: 1.5))
                        }
                    }
            }
            .accessibilityLabel("Xây dựng")
            .sheet(isPresented: $showBuild) {
                BuildSheet(model: model)
                    .presentationDetents([.medium, .large])
                    .presentationBackgroundInteraction(.enabled(upThrough: .medium))
            }
            SmallButton(title: "Ván mới") { model.newMatch() }
            SmallButton(title: "Toàn cảnh") { model.overview() }
            SmallButton(title: "Tua x\(model.fast)") { model.toggleFast() }
            Button { showSettings = true } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(.black.opacity(0.5), in: Circle())
                    .overlay(alignment: .topTrailing) {
                        if case .available = updater.state { Circle().fill(.red).frame(width: 10, height: 10) }
                    }
            }
            .accessibilityLabel("Cài đặt")
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 2)
    }

    private var flashLayer: some View {
        GeometryReader { g in
            VStack(spacing: 8) {
                ForEach(model.flashes) { f in
                    Text(f.text)
                        .font(.system(size: 16, weight: .bold))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(panel.opacity(0.88), in: RoundedRectangle(cornerRadius: 10))
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
            .padding(.top, g.size.height * 0.3)
            .animation(.easeOut(duration: 0.3), value: model.flashes)
        }
        .allowsHitTesting(false)
    }

    private func bannerView(_ b: Banner) -> some View {
        VStack(spacing: 14) {
            Text(b.text)
                .font(.system(size: 24, weight: .heavy))
                .multilineTextAlignment(.center)
                .foregroundStyle(b.won ? gold : .white)
            Text("Ván mới sau vài giây…").font(.footnote).foregroundStyle(Color(rgb: 0x9FD3EA))
        }
        .padding(24)
        .frame(maxWidth: 320)
        .background(panel.opacity(0.94), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(gold, lineWidth: 3))
        .allowsHitTesting(false)
    }
}

/// Dải HUD trên cùng: hàng 5 thẻ nước, hàng thông số nước đang xem + đồng hồ, thanh tiến độ trận.
/// Tốc độ là chỉ số ẩn nên không hiện.
struct TopHUD: View {
    @ObservedObject var model: GameModel

    var body: some View {
        let h = model.hud
        VStack(spacing: 5) {
            HStack(spacing: 4) {
                ForEach(h.chips) { chip in
                    Button { model.focus(chip.id) } label: { ChipView(chip: chip) }
                        .buttonStyle(.plain)
                        .frame(height: 36)
                }
            }
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 2).fill(Color(rgb: h.focusColor)).frame(width: 5, height: 22)
                    .opacity(h.focusAlive ? 1 : 0.4)
                ResIcon(path: "free/Terrain/Resources/Wood/Wood_Resource/Wood_Resource.png", size: 20, value: h.res[0])
                ResIcon(path: "free/Terrain/Resources/Meat/Meat_Resource/Meat_Resource.png", size: 20, value: h.res[1])
                ResIcon(path: "free/Terrain/Resources/Gold/Gold_Resource/Gold_Resource.png", size: 46, value: h.res[2])
                EmojiStat(emoji: "👷", value: h.res[3])
                EmojiStat(emoji: "🏠", value: h.res[4])
                EmojiStat(emoji: "⚔️", value: h.res[5])
                Spacer(minLength: 2)
                Text(h.timer)
                    .font(.system(size: 13, weight: .heavy).monospacedDigit())
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .fixedSize()
            }
            .frame(height: 22)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Rectangle().fill(Color(rgb: 0x0B151B, opacity: 0.8))
                    Rectangle().fill(Color(rgb: h.barWar ? 0xE2504C : 0x4FC3F7, opacity: 0.85))
                        .frame(width: max(4, g.size.width * CGFloat(min(1, h.barFrac))))
                    Text(h.barLabel)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.leading, 6)
                        .lineLimit(1)
                }
            }
            .frame(height: 14)
            .clipShape(RoundedRectangle(cornerRadius: 3))
        }
        .padding(.horizontal, 6)
        .padding(.top, 2)
        .padding(.bottom, 6)
        .background(Color(rgb: 0x0B151B, opacity: 0.5).ignoresSafeArea(edges: .top))
    }
}

struct ChipView: View {
    let chip: HUDChip

    var body: some View {
        HStack(spacing: 0) {
            Rectangle().fill(Color(rgb: chip.color)).frame(width: 4)
            VStack(alignment: .leading, spacing: 1) {
                Text((chip.viewer ? "★" : "") + chip.name)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(chip.viewer ? gold : .white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(chip.alive ? "💪 \(chip.strength)" : "Bị loại")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(chip.alive ? Color(rgb: 0xD8ECF5) : Color(rgb: 0xFF8A80))
                    .lineLimit(1)
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 3)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 36)
        .background(Color(rgb: chip.focused ? 0x24425A : 0x14232E, opacity: 0.85))
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(chip.focused ? gold : Color(rgb: 0x2F6F8F), lineWidth: chip.focused ? 2 : 1))
        .opacity(chip.alive ? 1 : 0.55)
        .contentShape(Rectangle())
    }
}

/// Biểu tượng tài nguyên (ảnh Tiny Swords, giữ nét pixel) kèm số.
struct ResIcon: View {
    let path: String
    let size: CGFloat
    let value: Int

    var body: some View {
        HStack(spacing: 2) {
            Image(uiImage: Art.image(path))
                .interpolation(.none)
                .resizable()
                .frame(width: size, height: size)
                .frame(width: 20, height: 20)
                .clipped()
            Text("\(value)").font(.system(size: 13, weight: .bold).monospacedDigit()).foregroundStyle(.white).lineLimit(1).fixedSize()
        }
    }
}

struct EmojiStat: View {
    let emoji: String
    let value: Int

    var body: some View {
        HStack(spacing: 2) {
            Text(emoji).font(.system(size: 13))
            Text("\(value)").font(.system(size: 13, weight: .bold).monospacedDigit()).foregroundStyle(.white).lineLimit(1).fixedSize()
        }
    }
}

struct SmallButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 9)
                .frame(height: 36)
                .background(Color(rgb: 0x2F6F8F, opacity: 0.8), in: Capsule())
                .overlay(Capsule().stroke(Color(rgb: 0x9FD3EA, opacity: 0.6), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

/// Bản đồ nhỏ châu Âu: chấm màu ở thủ đô 5 nước (vòng vàng là nước của bạn), khung trắng là chỗ đang xem.
/// Chạm để xem toàn cảnh.
struct MiniMapView: View {
    let hud: HUDSnapshot
    let onTap: () -> Void

    var body: some View {
        let cols = CGFloat(EuropeMap.shared?.cols ?? 127), rows = CGFloat(EuropeMap.shared?.rows ?? 145)
        let w: CGFloat = 100, h = w * rows / cols
        Image(uiImage: PixelImage.minimap)
            .interpolation(.none)
            .resizable()
            .frame(width: w, height: h)
            .overlay {
                Canvas { ctx, size in
                    let s = size.width / cols
                    for d in hud.dots {
                        let p = CGPoint(x: CGFloat(d.col + 0.5) * s, y: CGFloat(d.row + 0.5) * s)
                        ctx.fill(Path(ellipseIn: CGRect(x: p.x - 3, y: p.y - 3, width: 6, height: 6)), with: .color(Color(rgb: d.color)))
                        if d.viewer {
                            ctx.stroke(Path(ellipseIn: CGRect(x: p.x - 5, y: p.y - 5, width: 10, height: 10)), with: .color(gold), lineWidth: 1.5)
                        }
                    }
                    let v = hud.view
                    ctx.stroke(Path(CGRect(x: v.minX * s, y: v.minY * s, width: v.width * s, height: v.height * s)), with: .color(.white), lineWidth: 1.5)
                }
            }
            .clipped()
            .opacity(0.92)
            .padding(3)
            .background(Color(rgb: 0x0B151B, opacity: 0.85))
            .overlay(Rectangle().stroke(Color(rgb: 0x9FD3EA), lineWidth: 1.5))
            .contentShape(Rectangle())
            .onTapGesture(perform: onTap)
            .accessibilityLabel("Bản đồ châu Âu, chạm để xem toàn cảnh")
    }
}


/// Thanh chọn lính ngay trên menu dưới: từng loại lính hoặc tất cả. Đang chọn thì chạm bản đồ để lính đi tới.
struct ArmyBar: View {
    @ObservedObject var model: GameModel

    var body: some View {
        let h = model.hud
        VStack(alignment: .leading, spacing: 4) {
            if h.pick != nil {
                HStack(spacing: 6) {
                    Text(h.onOwnMap ? "👆 Chạm bản đồ để lính đi tới" : "Đang về bản đồ nước bạn…")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Color(rgb: 0x14232E, opacity: 0.85), in: Capsule())
                    if h.ordered > 0 {
                        Button { model.releasePick() } label: {
                            Text("Thả tự do")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(Color(rgb: 0x8A3B2E, opacity: 0.9), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            HStack(spacing: 5) {
                unit(.warrior, "Warrior", "Kiếm sĩ", h.army[0])
                unit(.archer, "Archer", "Cung thủ", h.army[1])
                unit(.lancer, "Lancer", "Kỵ thương", h.army[2])
                pickButton(.all, selected: h.pick == .all) {
                    Text("👥").font(.system(size: 18))
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Tất cả").font(.system(size: 11, weight: .bold))
                        Text("\(h.army.reduce(0, +))/\(h.soldierCap)").font(.system(size: 11, weight: .heavy).monospacedDigit())
                    }
                }
            }
        }
        .padding(.horizontal, 8)
    }

    private func unit(_ t: SoldierType, _ art: String, _ title: String, _ n: Int) -> some View {
        pickButton(.type(t), selected: model.hud.pick == .type(t)) {
            Image(uiImage: Art.portrait(model.hud.myTeam, art))
                .interpolation(.none)
                .resizable()
                .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.system(size: 11, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
                Text("\(n)").font(.system(size: 12, weight: .heavy).monospacedDigit())
            }
        }
    }

    private func pickButton<C: View>(_ p: ArmyPick, selected: Bool, @ViewBuilder _ content: () -> C) -> some View {
        Button { model.select(p) } label: {
            HStack(spacing: 3) { content() }
                .foregroundStyle(selected ? Color(rgb: 0x3A2A10) : .white)
                .padding(.horizontal, 5)
                .frame(maxWidth: .infinity, minHeight: 40, maxHeight: 40, alignment: .leading)
                .background(selected ? gold : Color(rgb: 0x14232E, opacity: 0.85), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(selected ? .white : Color(rgb: 0x2F6F8F), lineWidth: selected ? 2 : 1))
        }
        .buttonStyle(.plain)
    }
}

/// Bảng xây dựng (mở bằng nút ngôi nhà): công trình đang có để nâng cấp, công trình mới để xây.
struct BuildSheet: View {
    @ObservedObject var model: GameModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let h = model.hud
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        ResIcon(path: "free/Terrain/Resources/Wood/Wood_Resource/Wood_Resource.png", size: 20, value: h.myWood)
                        ResIcon(path: "free/Terrain/Resources/Meat/Meat_Resource/Meat_Resource.png", size: 20, value: h.myMeat)
                        EmojiStat(emoji: "⚔️", value: h.army.reduce(0, +))
                        Text("/ \(h.soldierCap) lính").font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
                        Spacer()
                    }
                }
                Section("Công trình đang có") {
                    ForEach(h.build.filter { !$0.isNew }) { row in BuildRowView(row: row, wood: h.myWood, meat: h.myMeat) { model.perform(row.action) } }
                }
                let fresh = h.build.filter(\.isNew)
                if !fresh.isEmpty {
                    Section("Xây mới") {
                        ForEach(fresh) { row in BuildRowView(row: row, wood: h.myWood, meat: h.myMeat) { model.perform(row.action) } }
                    }
                }
            }
            .navigationTitle("Xây dựng · Thành cấp \(h.castleLevel)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Xong") { dismiss() } } }
        }
    }
}

struct BuildRowView: View {
    let row: BuildRow
    let wood: Int
    let meat: Int
    let action: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(uiImage: Art.image(row.image))
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .frame(width: 50, height: 50)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.title).font(.system(size: 15, weight: .bold))
                Text(row.detail).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if let st = row.status {
                    Text(st).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color(rgb: 0xFFB74D))
                }
            }
            Spacer(minLength: 4)
            if let c = row.cost {
                Button(action: action) {
                    VStack(spacing: 2) {
                        Text(row.isNew ? "Xây" : "Nâng cấp").font(.system(size: 13, weight: .heavy))
                        HStack(spacing: 6) {
                            Text("🪵\(c.wood)").foregroundStyle(wood >= c.wood ? Color.primary : Color(rgb: 0xFF6B6B))
                            Text("🍖\(c.meat)").foregroundStyle(meat >= c.meat ? Color.primary : Color(rgb: 0xFF6B6B))
                        }
                        .font(.system(size: 11, weight: .bold).monospacedDigit())
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .frame(minWidth: 84)
                    .background(row.enabled ? gold.opacity(0.9) : Color.gray.opacity(0.25), in: RoundedRectangle(cornerRadius: 8))
                    .foregroundStyle(row.enabled ? Color(rgb: 0x3A2A10) : .secondary)
                }
                .buttonStyle(.plain)
                .disabled(!row.enabled)
            }
        }
        .padding(.vertical, 2)
        .opacity(row.status != nil && row.status != "Cấp tối đa" ? 0.7 : 1)
    }
}


/// Thanh zoom bên phải: 4 cấp từ gần tới xa. Chạm để nhảy cấp; hoặc dùng hai ngón chụm/mở trên bản đồ
/// để zoom liền mạch qua các cấp.
struct ZoomBar: View {
    let level: Int
    let onPick: (Int) -> Void
    private let items: [(icon: String, title: String)] = [("figure.fencing", "Lính"), ("house.lodge.fill", "Nước"), ("map.fill", "Vùng"), ("globe.europe.africa.fill", "Thế giới")]

    var body: some View {
        VStack(spacing: 2) {
            Image(systemName: "plus.magnifyingglass").font(.system(size: 11, weight: .bold)).foregroundStyle(.white.opacity(0.7))
            ForEach(items.indices, id: \.self) { i in
                Button { onPick(i) } label: {
                    VStack(spacing: 1) {
                        Image(systemName: items[i].icon).font(.system(size: 15, weight: .semibold))
                        Text(items[i].title).font(.system(size: 9, weight: .bold)).lineLimit(1).fixedSize()
                    }
                    .foregroundStyle(level == i ? Color(rgb: 0x3A2A10) : .white)
                    .frame(width: 50, height: 40)
                    .background(level == i ? gold : Color(rgb: 0x14232E, opacity: 0.85), in: RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Zoom \(items[i].title)")
            }
            Image(systemName: "minus.magnifyingglass").font(.system(size: 11, weight: .bold)).foregroundStyle(.white.opacity(0.7))
        }
        .padding(4)
        .background(Color(rgb: 0x0B151B, opacity: 0.55), in: RoundedRectangle(cornerRadius: 10))
    }
}
