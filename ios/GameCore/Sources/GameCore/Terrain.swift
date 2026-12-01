// Địa hình và cách chọn ô trong tileset Tiny Swords (port từ src/map/europe.ts).

public enum Terrain: UInt8, Sendable {
    case sea = 0, foreign, lake, river, plain, forest, mountain, steppe, dry, ice

    init(char: Character) {
        switch char {
        case "x": self = .foreign
        case "l": self = .lake
        case "r": self = .river
        case "p": self = .plain
        case "f": self = .forest
        case "m": self = .mountain
        case "s": self = .steppe
        case "d": self = .dry
        case "i": self = .ice
        default: self = .sea
        }
    }

    public var isWater: Bool { self == .sea || self == .lake || self == .river }
}

/// Số cột của tileset mặt đất (Tilemap_colorN.png 576x384, ô 64 px).
public let tilesetCols = 9
public let tileSize = 64

/// Ô viền phù hợp với 4 hàng xóm (bắc, đông, nam, tây) cùng loại. `elevated`: khối nâng cao (cột 5-8).
public func landTileIndex(n: Bool, e: Bool, s: Bool, w: Bool, elevated: Bool = false) -> Int {
    let tx = w && e ? 1 : e ? 0 : w ? 2 : 3
    let ty = n && s ? 1 : s ? 0 : n ? 2 : 3
    return ty * tilesetCols + tx + (elevated ? 5 : 0)
}

/// Ô vách đá (hàng 4, cột 5-8) đặt ngay dưới mép nam của khối nâng cao.
public func cliffTileIndex(e: Bool, w: Bool) -> Int {
    let tx = w && e ? 1 : e ? 0 : w ? 2 : 3
    return 4 * tilesetCols + 5 + tx
}
