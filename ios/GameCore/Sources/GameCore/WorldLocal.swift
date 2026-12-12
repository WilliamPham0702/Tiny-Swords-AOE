// Cả thế giới: danh sách nước chơi được ngoài 15 nước châu Âu, và bộ dựng bản đồ riêng
// từ bản đồ thế giới (gần đúng: không có độ cao thật, không có cầu).

import Foundation

/// Các nước dựng từ bản đồ thế giới (mã, tên tiếng Việt). Gồm cả 15 nước châu Âu ở `playableCountries`.
public let worldCountries: [(code: String, name: String)] = [
    ("RUS", "Nga"), ("CAN", "Canada"), ("USA", "Mỹ"), ("CHN", "Trung Quốc"), ("BRA", "Brazil"), ("AUS", "Úc"),
    ("KAZ", "Kazakhstan"), ("ARG", "Argentina"), ("IND", "Ấn Độ"), ("DZA", "Algeria"), ("COD", "CHDC Congo"),
    ("MNG", "Mông Cổ"), ("MEX", "Mexico"), ("SAU", "Ả Rập Xê Út"), ("SDN", "Sudan"), ("IRN", "Iran"),
    ("LBY", "Libya"), ("IDN", "Indonesia"), ("ZAF", "Nam Phi"), ("TCD", "Chad"), ("MLI", "Mali"), ("PER", "Peru"),
    ("AGO", "Angola"), ("NER", "Niger"), ("COL", "Colombia"), ("BOL", "Bolivia"), ("ETH", "Ethiopia"),
    ("MRT", "Mauritania"), ("EGY", "Ai Cập"), ("PAK", "Pakistan"), ("TUR", "Thổ Nhĩ Kỳ"), ("TZA", "Tanzania"),
    ("VEN", "Venezuela"), ("NGA", "Nigeria"), ("CHL", "Chile"), ("NAM", "Namibia"), ("MOZ", "Mozambique"),
    ("ZMB", "Zambia"), ("AFG", "Afghanistan"), ("MMR", "Myanmar"), ("MAR", "Maroc"), ("MDG", "Madagascar"),
    ("SDS", "Nam Sudan"), ("BWA", "Botswana"), ("CAF", "Trung Phi"), ("TKM", "Turkmenistan"), ("UZB", "Uzbekistan"),
    ("KEN", "Kenya"), ("THA", "Thái Lan"), ("IRQ", "Iraq"), ("SOM", "Somalia"), ("YEM", "Yemen"),
    ("CMR", "Cameroon"), ("JPN", "Nhật Bản"), ("PNG", "Papua New Guinea"), ("PRY", "Paraguay"), ("ZWE", "Zimbabwe"),
    ("NZL", "New Zealand"), ("VNM", "Việt Nam"), ("COG", "Congo"), ("MYS", "Malaysia"), ("OMN", "Oman"),
    ("CIV", "Bờ Biển Ngà"), ("BFA", "Burkina Faso"), ("PHL", "Philippines"), ("GAB", "Gabon"), ("KGZ", "Kyrgyzstan"),
    ("ECU", "Ecuador"), ("GIN", "Guinea"), ("GHA", "Ghana"), ("LAO", "Lào"), ("UGA", "Uganda"), ("ISL", "Iceland"),
    ("SYR", "Syria"), ("GUY", "Guyana"), ("URY", "Uruguay"), ("SEN", "Senegal"), ("KHM", "Campuchia"),
    ("TUN", "Tunisia"), ("TJK", "Tajikistan"), ("NPL", "Nepal"), ("PRK", "Triều Tiên"), ("BGD", "Bangladesh"),
    ("SUR", "Suriname"), ("NIC", "Nicaragua"), ("ERI", "Eritrea"), ("AUT", "Áo"), ("BEN", "Benin"),
    ("CZE", "Séc"), ("LVA", "Latvia"), ("MWI", "Malawi"), ("PRT", "Bồ Đào Nha"), ("AZE", "Azerbaijan"),
    ("HND", "Honduras"), ("IRL", "Ireland"), ("GTM", "Guatemala"), ("KOR", "Hàn Quốc"), ("LTU", "Litva"),
    ("CUB", "Cuba"), ("SRB", "Serbia"), ("JOR", "Jordan"), ("LBR", "Liberia"), ("GEO", "Gruzia"),
    ("EST", "Estonia"), ("ARE", "UAE"), ("HRV", "Croatia"), ("PAN", "Panama"), ("DNK", "Đan Mạch"),
    ("SLE", "Sierra Leone"), ("BIH", "Bosnia"), ("SVK", "Slovakia"), ("LKA", "Sri Lanka"), ("NLD", "Hà Lan"),
    ("CHE", "Thụy Sĩ"), ("TGO", "Togo"), ("CRI", "Costa Rica"), ("MDA", "Moldova"), ("DOM", "Dominicana"),
]

extension LocalMaps {
    /// Bản đồ riêng của nước: dữ liệu thật nếu có (15 nước châu Âu), không thì dựng từ bản đồ thế giới.
    public static func map(for code: String, world: EuropeMap? = EuropeMap.world) -> LocalMap? {
        if let m = all[code] { return m.greened() }
        guard let world, let info = world.info(code) else { return nil }
        return generate(info, world: world).greened()
    }

    private static func hash(_ seed: Int, _ a: Int, _ b: Int) -> Double {
        var h = UInt64(truncatingIfNeeded: seed) &* 0x9E3779B97F4A7C15
        h ^= UInt64(truncatingIfNeeded: a) &* 0xBF58476D1CE4E5B9
        h ^= UInt64(truncatingIfNeeded: b) &* 0x94D049BB133111EB
        h ^= h >> 31
        h = h &* 0xD6E8FEB86659FD93
        h ^= h >> 29
        return Double(h % 100_000) / 100_000
    }

    /// Nhiễu trơn (nội suy hai chiều) để bờ cõi và rừng không vuông vức.
    private static func noise(_ seed: Int, _ x: Double, _ y: Double) -> Double {
        let x0 = Int(floor(x)), y0 = Int(floor(y))
        let fx = x - Double(x0), fy = y - Double(y0)
        let sx = fx * fx * (3 - 2 * fx), sy = fy * fy * (3 - 2 * fy)
        let a = hash(seed, x0, y0), b = hash(seed, x0 + 1, y0)
        let c = hash(seed, x0, y0 + 1), d = hash(seed, x0 + 1, y0 + 1)
        let top = a + (b - a) * sx
        let bottom = c + (d - c) * sx
        return top + (bottom - top) * sy
    }

    public static let generatedCols = 24
    public static let generatedRows = 32

    static func generate(_ info: CountryInfo, world: EuropeMap) -> LocalMap {
        let cols = generatedCols, rows = generatedRows
        let seed = codeSeed(info.code)
        let scale = 0.5
        var owner = [Owner](repeating: .none, count: cols * rows)
        var terrain = [Terrain](repeating: .sea, count: cols * rows)
        var trees = [UInt8](repeating: 0, count: cols * rows)
        let capital = (col: cols / 2, row: rows / 2)
        for j in 0..<rows {
            for i in 0..<cols {
                let k = j * cols + i
                let jx = (noise(seed, Double(i) * 0.35, Double(j) * 0.35) - 0.5) * 1.3
                let jy = (noise(seed + 7, Double(i) * 0.35, Double(j) * 0.35) - 0.5) * 1.3
                let wx = Double(info.capital.col) + (Double(i - capital.col) + 0.5) * scale + jx * scale
                let wy = Double(info.capital.row) + (Double(j - capital.row) + 0.5) * scale + jy * scale
                let c = Int(floor(wx)), r = Int(floor(wy))
                let idx = world.countryAt(c, r)
                var t = world.terrainAt(c, r)
                let dc = i - capital.col, dr = j - capital.row
                let core = dc * dc + dr * dr <= 49
                if idx == info.index {
                    owner[k] = .own
                } else if idx >= 0 {
                    owner[k] = .neighbor
                } else if t.isWater {
                    owner[k] = .none
                } else {
                    owner[k] = .outside
                }
                // Sông đổi thành đất liền để không cắt đôi lãnh thổ (không có cầu).
                if t == .river { t = .plain }
                if core {
                    owner[k] = .own
                    if t.isWater || t == .mountain || t == .foreign { t = .plain }
                }
                terrain[k] = t
                let n = noise(seed + 3, Double(i) * 0.5, Double(j) * 0.5)
                switch t {
                case .forest: trees[k] = UInt8(min(9, 3 + Int(n * 7)))
                case .plain: trees[k] = n > 0.8 ? 2 : (n > 0.65 ? 1 : 0)
                case .steppe, .dry: trees[k] = n > 0.85 ? 1 : 0
                case .mountain: trees[k] = n > 0.6 ? 2 : 0
                default: trees[k] = 0
                }
                // Quanh thủ đô để trống một khoảng cho thành và nhà.
                if core && dc * dc + dr * dr <= 12 { trees[k] = 0 }
            }
        }
        return LocalMap(
            code: info.code, cols: cols, rows: rows, capital: capital,
            owner: owner, terrain: terrain, trees: trees,
            height: [Height](repeating: .low, count: cols * rows), bridges: [])
    }
}


extension LocalMap {
    /// Lãnh thổ của mình toàn đất xanh xây được (user 2026-12-12): núi, đất khô, thảo nguyên, băng thành đất xanh; đất cao, vách
    /// thành đất thấp; rừng chỉ còn lác đác (mỗi cây một ô). Nước (sông, hồ) và đất nước khác giữ nguyên.
    public func greened() -> LocalMap {
        var t = terrain, h = height
        for r in 0..<rows {
            for c in 0..<cols {
                let i = r * cols + c
                guard owner[i] == .own else { continue }
                h[i] = .low
                switch t[i] {
                case .mountain, .dry, .steppe, .ice: t[i] = .plain
                case .forest:
                    let far = hypot(Double(c - capital.col), Double(r - capital.row)) > 5
                    if !(far && (c * 31 + r * 17) % 3 == 0) { t[i] = .plain }
                default: break
                }
            }
        }
        return LocalMap(code: code, cols: cols, rows: rows, capital: capital, owner: owner, terrain: t, trees: trees, height: h, bridges: bridges)
    }
}
