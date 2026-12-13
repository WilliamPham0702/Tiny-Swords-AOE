// Thông số trận (port từ src/game/config.ts). Đây là giá trị khởi đầu để thử nghiệm.

/// Việc của dân làng.
public enum Job: String, CaseIterable, Sendable, Codable {
    case wood, farm, hunt, gold, stone

    public var title: String {
        switch self {
        case .wood: return "Đốn củi"
        case .farm: return "Trồng trọt"
        case .hunt: return "Săn cừu"
        case .gold: return "Đào vàng"
        case .stone: return "Đục đá"
        }
    }

    public var yield: Double {
        switch self {
        case .wood: return Config.yieldWood
        case .farm: return Config.yieldFarm
        case .hunt: return Config.yieldHunt
        case .gold: return Config.yieldGold
        case .stone: return Config.yieldStone
        }
    }

    /// Thứ tự tự chia việc cho dân mới.
    public static let autoOrder: [Job] = [.wood, .farm, .hunt, .wood, .gold, .stone, .farm, .wood, .hunt, .gold, .stone]
}

public enum Config {
    /// Số nước mỗi trận, bốc từ 15 nước chơi được.
    public static let matchCountries = 5
    /// Các mức Tốc độ (%). Tốc độ là chỉ số ẩn, không bao giờ hiện ra màn hình.
    /// Mọi nước cùng tốc độ (bỏ chênh lệch ±5%).
    public static let speedLevels = [100, 100, 100, 100, 100]
    /// Một ván khoảng 30 phút: 10 phút chuẩn bị (đủ nhà, lính cơ bản), rồi cứ khoảng 4 phút một trận đánh.
    public static let matchSeconds = 30.0 * 60
    public static let prepSeconds = 10.0 * 60
    /// Nước người chơi bị loại (hoặc hết giờ): game chạy nhanh bấy nhiêu lần để kết thúc sớm.
    public static let loseSpeedup = 20.0
    public static let marchTilesPerSec = 4.0
    /// Quân tới biên giới nước bị đánh rồi còn đi bộ vào thành chừng này giây (giờ hành quân đã gồm); chưa tới thì chưa đánh nhau.
    public static let arrivalSeconds = 12.0
    /// Giây giao chiến tối đa của một trận (quá thì bên đánh rút về).
    public static let fightSeconds = 150.0
    /// Mỗi giây, một lính chuẩn hạ được bấy nhiêu lính địch.
    public static let killRate = 0.05
    /// Nhịp hành động của nước máy (giây game giữa hai lần xây/luyện lính). Chậm để người chơi theo kịp.
    public static let aiPace = 9.0
    /// Nước máy: các mức sức mạnh và độ hung hăng chia ngẫu nhiên cho từng nước mỗi ván; nghỉ giữa các trận (giây).
    public static let botPowerLevels = [0.7, 0.95, 1.25, 1.6]
    public static let botAggressionLevels = [0.35, 0.6, 0.85, 1.0]
    public static let botBattleGap = 25.0
    /// Khoảng nghỉ giữa hai trận khi Chiến tranh toàn ván đang bật (giây game).
    public static let warBattleGap = 40.0
    /// Thuộc địa: mỗi thuộc địa đem lại bấy nhiêu gỗ và thịt mỗi giây cho nước chủ.
    public static let colonyYield = 6.0
    /// Hệ số sản lượng dân của nước người chơi (để có tiền mua nhà và lính sớm hơn).
    public static let viewerYield = 1.4
    /// Phù thuỷ trong trận: mỗi Phù thuỷ băng tối đa 6 lính đối phương; lính bị băng chết dần `witchChillRate` lính/giây.
    public static let witchTargets = 6.0
    public static let witchChillRate = 0.6
    /// Mỗi giây, một lính chuẩn gây bấy nhiêu máu cho Vua, nhà chính, nhà kho.
    public static let siegeDamage = 1.0
    public static let kingHP = 20.0
    public static let kingHPPerStar = 5.0
    /// Vòng vũ khí quanh Vua: bán kính (ô) và sức đánh thêm.
    public static let ringBaseRadius = 2.0
    public static let ringPerStar = 0.4
    public static let ringPower = 4.0
    public static func ringRadius(stars: Int) -> Double { ringBaseRadius + ringPerStar * Double(max(0, stars - 1)) }
    /// Vua hành quân xa: ô mỗi giây, hệ số lính đánh trả Vua, giây dưỡng thương sau khi bị đánh lui.
    public static let kingTripTilesPerSec = 6.0
    public static let kingTripHurt = 0.15
    public static let kingRestSeconds = 60.0
    /// Máu nhà chính mỗi cấp (cộng 1 cấp gốc).
    public static let castleHP = 40.0
    /// Máu mỗi cấp của một nhà khi bị đánh sập khi thắng 1 nước (thành chính có máu riêng, `castleHP`).
    public static let buildingHP = 10.0
    /// Máu nhà kho mỗi cấp.
    public static let storeHP = 30.0
    public static let baseStrength = 100.0
    public static let strengthPerSec = 0.2
    public static let startWorkers = 2
    public static let startWood = 200.0
    public static let startMeat = 120.0
    public static let maxWorkers = 30
    public static let workerEvery = 20.0
    /// Mỗi dân mỗi giây: đốn củi, trồng trọt, săn cừu, đào vàng, đục đá.
    /// Năng suất mỗi dân mỗi giây (user 2026-12-01 22:25: tăng gấp 10 để 10 phút đủ tài nguyên đánh).
    public static let yieldWood = 26.0
    public static let yieldFarm = 18.0
    public static let yieldHunt = 22.0
    public static let yieldGold = 7.0
    public static let yieldStone = 7.0
    /// Chế độ chiến tranh: nghỉ giữa hai lần tự đánh (giây game).
    public static let warModeGap = 30.0
    /// Thịt lính mang về sau mỗi con quái hạ được.
    public static let goblinMeat = 20
    public static let startSoldiers = 5
    public static let strengthPerSoldier = 25.0
    public static let maxSoldiers = 16
    public static let woodPerHouse = 120.0
    public static let battleAttrition = 0.35
    /// Nghỉ giữa hai lượt đánh (giây game).
    public static let battleGap = 180.0

    // Nước Goblin (user 2026-12-02 11:19).
    /// Đánh bại nước Goblin: bên thắng nhận chừng này tài nguyên.
    public static let goblinRewardWood = 10000.0
    public static let goblinRewardMeat = 10000.0
    public static let goblinRewardGold = 10000.0
    public static let goblinRewardStone = 10000.0
    /// Toán quái đầu tiên đi cướp sau bấy nhiêu giây, rồi cứ mỗi `goblinBandEvery` giây một toán.
    public static let goblinBandFirst = 120.0
    public static let goblinBandEvery = 45.0
    /// Một toán quái mang tối đa bấy nhiêu con, ở lại nước bị cướp tối đa bấy nhiêu giây.
    public static let goblinBandMax = 8
    public static let goblinBandSeconds = 60.0
    // Chế độ Ngẫu nhiên: Goblin cuồng nộ (user 2026-12-12).
    /// Lần sự kiện đầu xuất hiện ngẫu nhiên trong khoảng này (giây game sau khi hết chuẩn bị), các lần sau cách nhau `eventGap`.
    public static let eventFirst = 90.0...420.0
    public static let eventGap = 240.0...600.0
    public static let frenzySeconds = 45.0
    /// Số quái mỗi nước lúc thường (để nhân 10 đến 100 lần), và hệ số nhân.
    public static let frenzyBase = 5.0
    public static let frenzyMult = 10...100
    /// Mỗi quái cuồng nộ bị hạ cho nước đó tài nguyên ngẫu nhiên trong khoảng này.
    public static let frenzyLoot = 10...100
    /// Tối đa quái cuồng nộ vẽ trên một bản đồ (số liệu tính trong luật vẫn đủ).
    public static let frenzyVisualMax = 60
    /// Quái mạnh hơn lính thường một chút khi đi cướp.
    public static let goblinPower = 1.1
    /// Mỗi Tu sĩ trong trận làm quân bên mình chết chậm đi bấy nhiêu phần (tối đa gấp đôi).
    public static let monkHealPerUnit = 0.08
    /// Tiên Tri thôi miên: mỗi `prophetEvery` giây một Tiên Tri biến một nhóm lính đánh (số = cấp Tiên Tri)
    /// thành lính bên mình. Lính bị thôi miên tốn một dân mỗi con.
    public static let prophetEvery = 5.0
}

/// Màu Tiny Swords của 5 nước trong trận, theo thứ tự.
public enum TeamColor: String, CaseIterable, Sendable, Codable {
    case blue = "Blue", red = "Red", yellow = "Yellow", purple = "Purple", black = "Black"
    /// Nước Goblin (nước thứ 6).
    case goblin = "Goblin"

    /// Thư mục hình Tiny Swords của màu (Goblin không có bộ hình người: dùng tạm Đỏ ở chỗ chưa có hình quái).
    public var asset: String { self == .goblin ? "Red" : rawValue }

    /// Màu hiển thị (HUD, viền), dạng 0xRRGGBB.
    public var rgb: UInt32 {
        switch self {
        case .blue: return 0x4A8FE7
        case .red: return 0xE2504C
        case .yellow: return 0xF2C14E
        case .purple: return 0x9B6BD6
        case .black: return 0x3B3B46
        case .goblin: return 0x7FA83A
        }
    }
}
