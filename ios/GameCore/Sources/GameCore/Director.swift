// Camera tự động (port từ src/game/director.ts): bám nước người chơi, thỉnh thoảng lướt sang
// các nước còn lại rồi quay về; theo trận đánh có nước người chơi.

public enum CameraTarget: Sendable, Equatable {
    /// Bản đồ vùng game (bản đồ riêng) của một nước.
    case country(String)
    case battle
    /// Vùng đất của 5 nước trong trận trên bản đồ thế giới.
    case overview
    /// Các mức zoom người chơi chọn: quốc gia, châu lục (theo nước), toàn thế giới.
    case nation(String)
    case continent(String)
    case world
}

public final class CameraDirector {
    public static let visitEvery = 30.0
    public static let visitFor = 6.0
    public static let battleIntro = 6.0
    /// Người chơi tự kéo hoặc chạm thẻ: camera tự động nghỉ bấy nhiêu giây.
    public static let manualHold = 12.0

    private var clock = 0.0
    private var nextVisit = CameraDirector.visitEvery
    private var visit: (code: String, until: Double)?
    private var visitIndex = 0
    private var battleIntroUntil = -1.0
    private var manual: (target: CameraTarget?, until: Double)?

    public init() {}

    /// Người chơi tự điều khiển (nil = kéo tay, giữ nguyên chỗ đang xem).
    public func takeManual(_ target: CameraTarget?, hold: Double = CameraDirector.manualHold) {
        manual = (target, clock + hold)
    }

    public func onBattle() { battleIntroUntil = clock + CameraDirector.battleIntro }

    /// Chỗ camera nên nhìn; nil = để yên (đang điều khiển tay).
    public func update(_ realSeconds: Double, _ flow: MatchFlow) -> CameraTarget? {
        clock += realSeconds
        if let m = manual {
            if clock < m.until { return m.target }
            manual = nil
        }
        let viewer = flow.setup.viewer
        if flow.phase == .over { return flow.winner.map { .country($0) } ?? .overview }

        if let b = flow.battle {
            if !flow.viewerAlive || b.attacker == viewer || b.defender == viewer { return .battle }
            if clock < battleIntroUntil { return .battle }
        } else if !flow.viewerAlive {
            return .overview
        }

        if let v = visit, clock >= v.until { visit = nil }
        if visit == nil && clock >= nextVisit {
            let others = flow.alive.filter { $0 != viewer }
            if flow.battle != nil {
                visit = ("@battle", clock + CameraDirector.visitFor)
            } else if !others.isEmpty {
                let code = others[visitIndex % others.count]
                visitIndex += 1
                visit = (code, clock + CameraDirector.visitFor)
            }
            nextVisit = clock + CameraDirector.visitEvery
        }
        if let v = visit { return v.code == "@battle" ? .battle : .country(v.code) }
        return .country(viewer)
    }
}
