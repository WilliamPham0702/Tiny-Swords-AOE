// Camera: đầu ván nhìn nước người chơi rồi đứng yên. Camera chỉ di chuyển khi người chơi tự kéo, zoom,
// chạm dấu nước trên bản đồ nhỏ (không còn tự lướt sang các nước khác hay tự theo trận đánh).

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
    /// Thời gian camera bay tới chỗ người chơi chọn (sau đó đứng yên ở đó).
    public static let manualHold = 4.0

    private var clock = 0.0
    private var manual: (target: CameraTarget?, until: Double)?
    /// Người chơi đã tự điều khiển camera: từ đó camera không tự về nước mình nữa.
    private var touched = false

    public init() {}

    /// Người chơi tự điều khiển (nil = kéo tay, giữ nguyên chỗ đang xem).
    public func takeManual(_ target: CameraTarget?, hold: Double = CameraDirector.manualHold) {
        manual = (target, clock + hold)
        touched = true
    }

    /// Giữ để tương thích: trận đánh không còn kéo camera đi.
    public func onBattle() {}

    /// Chỗ camera nên nhìn; nil = để yên.
    public func update(_ realSeconds: Double, _ flow: MatchFlow) -> CameraTarget? {
        clock += realSeconds
        if let m = manual {
            if clock < m.until { return m.target }
            manual = nil
        }
        return touched ? nil : .country(flow.setup.viewer)
    }
}
