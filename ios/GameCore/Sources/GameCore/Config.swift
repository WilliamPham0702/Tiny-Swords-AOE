// Thông số trận (port từ src/game/config.ts). Đây là giá trị khởi đầu để thử nghiệm.

public enum Config {
    /// Số nước mỗi trận, bốc từ 15 nước chơi được.
    public static let matchCountries = 5
    /// Các mức Tốc độ (%). Tốc độ là chỉ số ẩn, không bao giờ hiện ra màn hình.
    public static let speedLevels = [90, 95, 100, 105, 110]
    public static let matchSeconds = 10.0 * 60
    public static let prepSeconds = 5.0 * 60
    /// Nước người chơi bị loại (hoặc hết giờ): game chạy nhanh bấy nhiêu lần để kết thúc sớm.
    public static let loseSpeedup = 20.0
    public static let marchTilesPerSec = 4.0
    public static let fightSeconds = 25.0
    public static let baseStrength = 100.0
    public static let strengthPerSec = 1.0
    public static let startWorkers = 4
    public static let maxWorkers = 30
    public static let workerEvery = 15.0
    public static let yieldWood = 0.5
    public static let yieldMeat = 0.35
    public static let yieldGold = 0.15
    public static let startSoldiers = 5
    public static let strengthPerSoldier = 25.0
    public static let maxSoldiers = 16
    public static let woodPerHouse = 120.0
    public static let battleAttrition = 0.35
    /// Nghỉ giữa hai lượt đánh (giây game).
    public static let battleGap = 3.0
}

/// Màu Tiny Swords của 5 nước trong trận, theo thứ tự.
public enum TeamColor: String, CaseIterable, Sendable {
    case blue = "Blue", red = "Red", yellow = "Yellow", purple = "Purple", black = "Black"

    /// Màu hiển thị (HUD, viền), dạng 0xRRGGBB.
    public var rgb: UInt32 {
        switch self {
        case .blue: return 0x4A8FE7
        case .red: return 0xE2504C
        case .yellow: return 0xF2C14E
        case .purple: return 0x9B6BD6
        case .black: return 0x3B3B46
        }
    }
}
