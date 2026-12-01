// Châu lục, cho mức zoom "Châu lục" và tên trên bản đồ thế giới.

public struct Continent: Sendable {
    public let name: String
    /// Khung kinh độ, vĩ độ.
    public let lon0: Double, lon1: Double, lat0: Double, lat1: Double
    /// Chỗ đặt tên (thường trên biển, không đè lên tên nước).
    public let label: (lon: Double, lat: Double)

    public static let all: [Continent] = [
        Continent(name: "Châu Âu", lon0: -25, lon1: 45, lat0: 34, lat1: 72, label: (-10, 66)),
        Continent(name: "Châu Phi", lon0: -20, lon1: 55, lat0: -36, lat1: 38, label: (20, 8)),
        Continent(name: "Châu Á", lon0: 25, lon1: 160, lat0: -11, lat1: 78, label: (95, 52)),
        Continent(name: "Bắc Mỹ", lon0: -170, lon1: -50, lat0: 7, lat1: 78, label: (-100, 52)),
        Continent(name: "Nam Mỹ", lon0: -82, lon1: -34, lat0: -56, lat1: 13, label: (-60, -12)),
        Continent(name: "Châu Đại Dương", lon0: 110, lon1: 180, lat0: -48, lat1: 0, label: (134, -26)),
    ]

    /// Châu lục chứa điểm (châu Âu được xét trước).
    public static func of(lon: Double, lat: Double) -> Continent {
        all.first { lon >= $0.lon0 && lon <= $0.lon1 && lat >= $0.lat0 && lat <= $0.lat1 } ?? all[0]
    }
}
