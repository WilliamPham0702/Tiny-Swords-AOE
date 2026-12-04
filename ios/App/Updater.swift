import Foundation
import SwiftUI
import UIKit

/// Thông tin bản game mới nhất, do GitHub Actions ghi sau mỗi lần build (update.json).
struct UpdateManifest: Decodable {
    let version: String
    let build: Int
    /// Link tải file .ipa của bản mới.
    let ipa: URL
    let notes: String?
}

/// Kiểm tra và cài bản mới. Game iOS không được tự nạp mã mới, nên "cập nhật" = cài đè IPA mới
/// qua SideStore (giữ nguyên dữ liệu chơi).
@MainActor
final class Updater: ObservableObject {
    enum State: Equatable {
        case idle, checking, upToDate, available(version: String, build: Int, notes: String?), failed(String)
    }

    @Published var state: State = .idle
    /// Địa chỉ file update.json (chỉnh được trong Cài đặt cho tới khi chốt nơi để file).
    @AppStorage("updateManifestURL") var manifestURL: String = ""
    private var latest: UpdateManifest?

    var currentVersion: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?" }
    var currentBuild: Int { Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") ?? 0 }

    func check() async {
        guard let url = URL(string: manifestURL), url.scheme?.hasPrefix("http") == true else {
            state = .failed("Chưa có địa chỉ cập nhật")
            return
        }
        state = .checking
        do {
            var req = URLRequest(url: url)
            req.cachePolicy = .reloadIgnoringLocalCacheData
            let (data, _) = try await URLSession.shared.data(for: req)
            let m = try JSONDecoder().decode(UpdateManifest.self, from: data)
            latest = m
            state = m.build > currentBuild ? .available(version: m.version, build: m.build, notes: m.notes) : .upToDate
        } catch {
            state = .failed("Không kiểm tra được: \(error.localizedDescription)")
        }
    }

    /// Mở SideStore để cài bản mới; nếu máy không có SideStore thì mở link IPA trong Safari.
    func install() {
        guard let ipa = latest?.ipa else { return }
        var c = URLComponents(string: "sidestore://install")!
        c.queryItems = [URLQueryItem(name: "url", value: ipa.absoluteString)]
        let side = c.url!
        UIApplication.shared.open(side) { ok in
            if !ok { UIApplication.shared.open(ipa) }
        }
    }
}

/// Trang Cài đặt (mở từ nút bánh răng góc dưới phải).
struct SettingsView: View {
    @ObservedObject var updater: Updater
    var onNewMatch: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    @State private var ambientOn = Sound.shared.ambientOn
    @State private var sfxOn = Sound.shared.sfxOn
    @State private var exploreOn = LocalView.exploring

    var body: some View {
        NavigationStack {
            Form {
                if let onNewMatch {
                    Section("Ván chơi") {
                        Button(role: .destructive) {
                            onNewMatch()
                            dismiss()
                        } label: {
                            Label("Bắt đầu ván mới", systemImage: "arrow.counterclockwise")
                        }
                    }
                }
                Section("Chơi") {
                    Toggle(isOn: $exploreOn) { Label("Thám hiểm (bản đồ tối, sáng dần khi quân đi qua)", systemImage: "map") }
                        .onChange(of: exploreOn) { _, v in
                            LocalView.exploring = v
                            UserDefaults.standard.set(v, forKey: "explore")
                        }
                }
                Section("Âm thanh") {
                    Toggle(isOn: $ambientOn) { Label("Nhạc nền (gió, chim hót)", systemImage: "music.note") }
                        .onChange(of: ambientOn) { _, v in Sound.shared.ambientOn = v }
                    Toggle(isOn: $sfxOn) { Label("Âm thanh hành động (đánh nhau, bắn tên, xây…)", systemImage: "speaker.wave.2") }
                        .onChange(of: sfxOn) { _, v in Sound.shared.sfxOn = v }
                }
                Section("Cập nhật") {
                    LabeledContent("Phiên bản", value: "\(updater.currentVersion) (bản \(updater.currentBuild))")
                    statusRow
                    Button {
                        Task { await updater.check() }
                    } label: {
                        Label("Kiểm tra bản mới", systemImage: "arrow.triangle.2.circlepath")
                    }
                    .disabled(updater.state == .checking)
                    if case .available = updater.state {
                        Button {
                            updater.install()
                        } label: {
                            Label("Cài bản mới", systemImage: "square.and.arrow.down")
                        }
                    }
                }
                Section {
                    TextField("https://…/update.json", text: $updater.manifestURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                } header: {
                    Text("Địa chỉ cập nhật")
                } footer: {
                    Text("Bản mới được cài đè qua SideStore, dữ liệu chơi giữ nguyên.")
                }
            }
            .navigationTitle("Cài đặt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Xong") { dismiss() } }
            }
        }
    }

    @ViewBuilder private var statusRow: some View {
        switch updater.state {
        case .idle: EmptyView()
        case .checking: HStack { ProgressView(); Text("Đang kiểm tra…") }
        case .upToDate: Label("Đang dùng bản mới nhất", systemImage: "checkmark.circle").foregroundStyle(.green)
        case let .available(version, build, notes):
            VStack(alignment: .leading, spacing: 4) {
                Label("Có bản mới \(version) (bản \(build))", systemImage: "sparkles").foregroundStyle(.yellow)
                if let notes, !notes.isEmpty { Text(notes).font(.footnote).foregroundStyle(.secondary) }
            }
        case let .failed(msg): Label(msg, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
        }
    }
}
