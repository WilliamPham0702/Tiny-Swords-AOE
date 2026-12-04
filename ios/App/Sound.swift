import AVFoundation

/// Âm thanh game: nền (gió, chim hót) lặp liên tục và tiếng hành động (chém, bắn tên, lửa nổ, hồi máu, nhà sập, xây nhà,
/// tù và chiến tranh, thắng thua). File .wav trong thư mục Sounds (tạo bằng `ios/scripts/make-sounds.py`;
/// muốn đổi tiếng thì chép file cùng tên đè lên).
/// Âm thanh tôn trọng nút gạt im lặng của máy và trộn chung với nhạc của app khác.
final class Sound {
    static let shared = Sound()

    private var pools: [String: [AVAudioPlayer]] = [:]
    private var next: [String: Int] = [:]
    private var last: [String: TimeInterval] = [:]
    private var ambient: AVAudioPlayer?
    private let ready: Bool

    /// Nhạc nền (gió, chim hót), bật/tắt riêng (lưu trong máy).
    var ambientOn: Bool {
        get { UserDefaults.standard.object(forKey: "ambientOn") as? Bool ?? true }
        set {
            UserDefaults.standard.set(newValue, forKey: "ambientOn")
            if newValue { startAmbient() } else { ambient?.stop() }
        }
    }

    /// Âm thanh hành động (đánh nhau, bắn tên, xây, nhà sập...), bật/tắt riêng (lưu trong máy).
    var sfxOn: Bool {
        get { UserDefaults.standard.object(forKey: "sfxOn") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "sfxOn") }
    }

    private init() {
        ready = (try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers])) != nil
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    private func url(_ name: String) -> URL? {
        Bundle.main.resourceURL?.appendingPathComponent("Sounds").appendingPathComponent("\(name).wav")
    }

    /// Phát một tiếng. `gap`: không phát lại cùng tiếng trong bấy nhiêu giây (đỡ ồn khi nhiều lính cùng đánh).
    func play(_ name: String, volume: Float = 1, gap: TimeInterval = 0.07) {
        guard ready, sfxOn else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if let l = last[name], now - l < gap { return }
        last[name] = now
        if pools[name] == nil {
            guard let u = url(name) else { return }
            pools[name] = (0..<4).compactMap { _ in
                let p = try? AVAudioPlayer(contentsOf: u)
                p?.prepareToPlay()
                return p
            }
        }
        guard let pool = pools[name], !pool.isEmpty else { return }
        let i = (next[name] ?? 0) % pool.count
        next[name] = i + 1
        let p = pool[i]
        p.volume = volume
        p.currentTime = 0
        p.play()
    }

    /// Nền: gió nhẹ và chim hót, lặp mãi.
    func startAmbient() {
        guard ready, ambientOn else { return }
        if ambient == nil, let u = url("ambient") {
            ambient = try? AVAudioPlayer(contentsOf: u)
            ambient?.numberOfLoops = -1
            ambient?.volume = 0.35
        }
        if ambient?.isPlaying == false { ambient?.play() }
    }
}
