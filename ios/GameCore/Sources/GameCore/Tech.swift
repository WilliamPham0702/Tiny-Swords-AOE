import Foundation

/// Công nghệ theo ba nhánh: kinh tế, quân sự, phòng thủ. Mỗi công nghệ 3 cấp, nghiên cứu ở thành chính (không cần nhà riêng).
public enum Tech: String, CaseIterable, Codable, Sendable {
    case logging, farming, mining
    case forging, armoring
    case walls, watch

    public static let maxLevel = 3
    /// Mỗi cấp cộng thêm (tỉ lệ).
    public static let yieldPerLevel = 0.10
    public static let attackPerLevel = 0.08
    public static let armorPerLevel = 0.08
    public static let wallPerLevel = 0.06
    public static let wallHPPerLevel = 0.15
    public static let watchPerLevel = 0.10

    public var title: String {
        switch self {
        case .logging: return "Đốn gỗ"
        case .farming: return "Canh tác"
        case .mining: return "Khai khoáng"
        case .forging: return "Rèn vũ khí"
        case .armoring: return "Rèn giáp"
        case .walls: return "Tường thành"
        case .watch: return "Canh gác"
        }
    }

    public var icon: String {
        switch self {
        case .logging: return "🪓"
        case .farming: return "🌾"
        case .mining: return "⛏️"
        case .forging: return "⚔️"
        case .armoring: return "🛡️"
        case .walls: return "🧱"
        case .watch: return "🗼"
        }
    }

    public var branch: String {
        switch self {
        case .logging, .farming, .mining: return "Kinh tế"
        case .forging, .armoring: return "Quân sự"
        case .walls, .watch: return "Phòng thủ"
        }
    }

    /// Tác dụng mỗi cấp, hiện trong bảng.
    public var effect: String {
        switch self {
        case .logging: return "+10% gỗ mỗi cấp"
        case .farming: return "+10% thịt (ruộng, săn) mỗi cấp"
        case .mining: return "+10% vàng và đá mỗi cấp"
        case .forging: return "+8% sức đánh mọi lính mỗi cấp"
        case .armoring: return "-8% thiệt hại lính phải chịu mỗi cấp"
        case .walls: return "Quân đánh nước bạn yếu đi 6%, thành chính +15% máu mỗi cấp"
        case .watch: return "+10% sức bắn của phe thủ (tháp, đồn, quân) mỗi cấp"
        }
    }

    /// Giá lên `level` (1...3).
    public func cost(level: Int) -> Cost? {
        guard level >= 1, level <= Tech.maxLevel else { return nil }
        let k = level
        switch self {
        case .logging, .farming: return Cost(250 * k, 150 * k, gold: 80 * k, stone: 60 * k)
        case .mining: return Cost(250 * k, 150 * k, gold: 60 * k, stone: 100 * k)
        case .forging, .armoring: return Cost(300 * k, 250 * k, gold: 150 * k, stone: 100 * k)
        case .walls, .watch: return Cost(300 * k, 200 * k, gold: 100 * k, stone: 200 * k)
        }
    }

    /// Cấp thành chính cần có để nghiên cứu lên `level` (2, 4, 6).
    public static func needsCastle(level: Int) -> Int { level * 2 }
}

extension MatchFlow {
    public func techLevel(_ code: String, _ t: Tech) -> Int { techs[code]?[t] ?? 0 }

    /// Nghiên cứu công nghệ lên cấp kế. Trả về cấp mới, nil nếu không đủ điều kiện / tiền.
    @discardableResult
    public func researchTech(_ code: String, _ t: Tech) -> Int? {
        let next = techLevel(code, t) + 1
        guard alive.contains(code), let cost = t.cost(level: next),
              (towns[code]?.castleLevel ?? 1) >= Tech.needsCastle(level: next),
              var e = economy[code], e.afford(cost) else { return nil }
        e.pay(cost)
        economy[code] = e
        techs[code, default: [:]][t] = next
        return next
    }

    /// Công nghệ máy nên nghiên cứu tiếp (rẻ nhất trong những cái đủ điều kiện và đủ tiền, ưu tiên quân sự).
    func aiTech(_ code: String) -> Tech? {
        let e = economy[code] ?? Economy()
        let c = towns[code]?.castleLevel ?? 1
        let order: [Tech] = [.forging, .logging, .farming, .armoring, .mining, .walls, .watch]
        return order.filter { t in
            let n = techLevel(code, t) + 1
            guard let cost = t.cost(level: n), c >= Tech.needsCastle(level: n) else { return false }
            return e.afford(cost)
        }.min { techLevel(code, $0) < techLevel(code, $1) }
    }
}
