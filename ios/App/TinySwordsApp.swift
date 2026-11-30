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

/// Màn hình chính: cảnh SpriteKit toàn màn hình, thanh chọn nước nằm đè phía trên.
struct GameView: View {
    @State private var index = 0
    @State private var scene = GameScene(code: playableCountries[0].code)
    @State private var showSettings = false
    @StateObject private var updater = Updater()

    var body: some View {
        ZStack(alignment: .top) {
            SpriteView(scene: scene, preferredFramesPerSecond: 120, options: [.ignoresSiblingOrder])
                .ignoresSafeArea()
            HStack(spacing: 12) {
                Button { step(-1) } label: { Image(systemName: "chevron.left") }
                VStack(spacing: 2) {
                    Text(playableCountries[index].name).font(.headline)
                    Text("Bản Swift thử nghiệm").font(.caption2).opacity(0.7)
                }
                .frame(minWidth: 160)
                Button { step(1) } label: { Image(systemName: "chevron.right") }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(.black.opacity(0.45), in: Capsule())
            .padding(.top, 8)
        }
        // Nút bánh răng (Cài đặt) ở góc dưới bên phải.
        .overlay(alignment: .bottomTrailing) {
            Button { showSettings = true } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(.black.opacity(0.45), in: Circle())
                    .overlay {
                        if case .available = updater.state {
                            Circle().fill(.red).frame(width: 12, height: 12).offset(x: 16, y: -16)
                        }
                    }
            }
            .accessibilityLabel("Cài đặt")
            .padding(.trailing, 16)
            .padding(.bottom, 12)
        }
        .sheet(isPresented: $showSettings) { SettingsView(updater: updater) }
        // Mở game thì tự kiểm tra bản mới (nếu đã có địa chỉ cập nhật).
        .task { if !updater.manifestURL.isEmpty { await updater.check() } }
    }

    private func step(_ d: Int) {
        index = (index + d + playableCountries.count) % playableCountries.count
        scene.load(code: playableCountries[index].code)
    }
}
