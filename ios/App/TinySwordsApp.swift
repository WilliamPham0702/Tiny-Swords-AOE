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
    }

    private func step(_ d: Int) {
        index = (index + d + playableCountries.count) % playableCountries.count
        scene.load(code: playableCountries[index].code)
    }
}
