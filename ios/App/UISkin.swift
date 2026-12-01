import GameCore
import SwiftUI
import UIKit

/// Khung giao diện ghép từ bộ UI_Elements của Tiny Swords (bàn gỗ, giấy, ruy băng, nút). Các tấm ảnh gốc là lưới 3x3
/// có khe hở giữa các mảnh, nên phải ghép liền lại rồi mới kéo giãn kiểu chín mảnh (nine-slice).
enum Skin: Hashable {
    case wood, paper, special, scroll, blueButton, blueButtonPressed, redButton, redButtonPressed
    /// Ruy băng tiêu đề, hàng màu: 0 xanh, 1 đỏ, 2 vàng, 3 tím, 4 đen.
    case ribbon(Int)

    private static let ui = "free/UI_Elements/UI_Elements/"
    /// Mảnh của tấm 448 điểm ảnh (góc 128) và tấm 320 điểm ảnh (góc 64).
    private static let big = [(0, 128), (192, 256), (320, 448)]
    private static let small = [(0, 64), (128, 192), (256, 320)]

    var path: String {
        switch self {
        case .wood: return Skin.ui + "Wood_Table/WoodTable.png"
        case .paper: return Skin.ui + "Papers/RegularPaper.png"
        case .special: return Skin.ui + "Papers/SpecialPaper.png"
        case .scroll: return Skin.ui + "Banners/Banner.png"
        case .blueButton: return Skin.ui + "Buttons/BigBlueButton_Regular.png"
        case .blueButtonPressed: return Skin.ui + "Buttons/BigBlueButton_Pressed.png"
        case .redButton: return Skin.ui + "Buttons/BigRedButton_Regular.png"
        case .redButtonPressed: return Skin.ui + "Buttons/BigRedButton_Pressed.png"
        case .ribbon: return Skin.ui + "Ribbons/BigRibbons.png"
        }
    }

    var cols: [(Int, Int)] {
        switch self {
        case .wood, .scroll, .ribbon: return Skin.big
        default: return Skin.small
        }
    }

    var rows: [(Int, Int)] {
        switch self {
        case let .ribbon(r): let y = 128 * max(0, min(4, r)); return [(y, y + 128)]
        case .wood, .scroll: return Skin.big
        default: return Skin.small
        }
    }

    /// Bề dày góc (điểm ảnh gốc) sau khi ghép.
    var corner: CGFloat { cols[0].1 - cols[0].0 == 128 ? 128 : 64 }

    /// Gỗ, ruy băng lát lặp cho giữ vân; giấy, nút kéo giãn cho mịn.
    var tiled: Bool {
        switch self {
        case .wood, .scroll, .ribbon: return true
        default: return false
        }
    }

    var isRibbon: Bool {
        if case .ribbon = self { return true }
        return false
    }

    static func teamRibbon(_ team: TeamColor) -> Skin {
        .ribbon(TeamColor.allCases.firstIndex(of: team) ?? 0)
    }
}

extension Art {
    private static var skins: [Skin: CGImage] = [:]

    /// Ảnh đã ghép liền các mảnh của một khung.
    static func skin(_ s: Skin) -> CGImage? {
        if let c = skins[s] { return c }
        guard let src = image(s.path).cgImage else { return nil }
        let k = CGFloat(src.width) / (s.cols.last.map { CGFloat($0.1) } ?? 1)
        let w = s.cols.reduce(0) { $0 + $1.1 - $1.0 }, h = s.rows.reduce(0) { $0 + $1.1 - $1.0 }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let out = UIGraphicsImageRenderer(size: CGSize(width: CGFloat(w) * k, height: CGFloat(h) * k), format: format).image { ctx in
            let g = ctx.cgContext
            g.interpolationQuality = .none
            var y: CGFloat = 0
            for r in s.rows {
                var x: CGFloat = 0
                let rh = CGFloat(r.1 - r.0) * k
                for c in s.cols {
                    let cw = CGFloat(c.1 - c.0) * k
                    if let piece = src.cropping(to: CGRect(x: CGFloat(c.0) * k, y: CGFloat(r.0) * k, width: cw, height: rh)) {
                        UIImage(cgImage: piece).draw(in: CGRect(x: x, y: y, width: cw, height: rh))
                    }
                    x += cw
                }
                y += rh
            }
        }
        let c = out.cgImage
        skins[s] = c
        return c
    }

    /// Icon_01 búa, 02 gỗ, 03 vàng, 04 thịt, (13 đá), 05 kiếm, 06 khiên, 07 tiếp, 08 lùi, 09 X, 10 bánh răng, 11 thông tin, 12 nhạc.
    /// Riêng 13 là đá (bộ tranh không có biểu tượng đá, dùng tảng đá trang trí).
    static func icon(_ n: Int) -> UIImage {
        if n == 13 { return image("free/Terrain/Decorations/Rocks/Rock1.png") }
        return image(String(format: "free/UI_Elements/UI_Elements/Icons/Icon_%02d.png", n))
    }
}

/// Khung chín mảnh. `px` là số điểm màn hình cho mỗi điểm ảnh gốc (0.25 = góc 128 điểm ảnh thành 32 điểm).
struct SkinView: View {
    let skin: Skin
    var px: CGFloat = 0.25

    var body: some View {
        if let cg = Art.skin(skin) {
            let scale = CGFloat(cg.width) / CGFloat(skin.cols.reduce(0) { $0 + $1.1 - $1.0 }) / px
            let c = skin.corner * px
            let insets = EdgeInsets(top: skin.isRibbon ? 0 : c, leading: c, bottom: skin.isRibbon ? 0 : c, trailing: c)
            Image(uiImage: UIImage(cgImage: cg, scale: scale, orientation: .up))
                .resizable(capInsets: insets, resizingMode: skin.tiled ? .tile : .stretch)
                .interpolation(.none)
        } else {
            Color.clear
        }
    }
}

/// Màu chữ trên giấy và chữ nổi trên gỗ, nút.
enum Ink {
    static let dark = Color(rgb: 0x3B2A1A)
    static let soft = Color(rgb: 0x6B5236)
    static let bad = Color(rgb: 0xC0392B)
    static let good = Color(rgb: 0x3E8E2F)
    static let gold = Color(rgb: 0xFFE066)
}

extension View {
    /// Chữ trắng có viền tối cho dễ đọc trên gỗ, nút, bản đồ.
    func outlined(_ color: Color = .white) -> some View {
        foregroundStyle(color)
            .shadow(color: Color(rgb: 0x1B1410), radius: 0, x: 1, y: 1)
            .shadow(color: Color(rgb: 0x1B1410), radius: 0, x: -1, y: -1)
            .shadow(color: Color(rgb: 0x1B1410), radius: 0, x: 1, y: -1)
            .shadow(color: Color(rgb: 0x1B1410), radius: 0, x: -1, y: 1)
    }
}

/// Ảnh pixel giữ nét.
struct PixelIcon: View {
    let image: UIImage
    var size: CGFloat = 22

    var body: some View {
        Image(uiImage: image).interpolation(.none).resizable().scaledToFit().frame(width: size, height: size)
    }
}

/// Nút xanh / đỏ Tiny Swords, lún xuống khi bấm, xám khi không bấm được.
struct GameButtonStyle: ButtonStyle {
    var red = false
    var enabled = true

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed && enabled
        configuration.label
            .padding(.horizontal, 14)
            .padding(.top, pressed ? 9 : 7)
            .padding(.bottom, pressed ? 7 : 9)
            .background(SkinView(skin: red ? (pressed ? .redButtonPressed : .redButton) : (pressed ? .blueButtonPressed : .blueButton), px: 0.2))
            .saturation(enabled ? 1 : 0)
            .opacity(enabled ? 1 : 0.75)
    }
}

/// Nút vuông nhỏ có biểu tượng (thanh dưới, nút đóng).
struct IconButton<Label: View>: View {
    var size: CGFloat = 46
    var red = false
    let action: () -> Void
    @ViewBuilder let label: () -> Label

    var body: some View {
        Button(action: action) {
            label().frame(width: size, height: size)
        }
        .buttonStyle(SquareButtonStyle(size: size, red: red))
    }
}

struct SquareButtonStyle: ButtonStyle {
    let size: CGFloat
    var red = false

    func makeBody(configuration: Configuration) -> some View {
        let p = configuration.isPressed
        let name = "free/UI_Elements/UI_Elements/Buttons/Small\(red ? "Red" : "Blue")SquareButton_\(p ? "Pressed" : "Regular").png"
        // Phần thấy được của nút chiếm khoảng 70% ảnh 128 điểm ảnh.
        configuration.label
            .offset(y: p ? 2 : 0)
            .background(
                Image(uiImage: Art.image(name)).interpolation(.none).resizable().frame(width: size / 0.7, height: size / 0.7)
            )
    }
}

/// Bảng kiểu game: khung bàn gỗ, ruy băng tiêu đề màu nước mình, nút đóng X.
struct GamePanel<Content: View>: View {
    let title: String
    let team: TeamColor
    var onClose: (() -> Void)?
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            content()
        }
        .padding(.horizontal, 22)
        .padding(.top, 34)
        .padding(.bottom, 20)
        .frame(maxWidth: 500)
        .background(SkinView(skin: .wood, px: 0.3))
        .overlay(alignment: .top) {
            Text(title)
                .font(.system(size: 17, weight: .heavy, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .outlined()
                .padding(.horizontal, 46)
                .padding(.bottom, 6)
                .frame(height: 46)
                .background(SkinView(skin: .teamRibbon(team), px: 0.36))
                .offset(y: -12)
        }
        .overlay(alignment: .topTrailing) {
            if let onClose {
                IconButton(size: 34, red: true, action: onClose) { PixelIcon(image: Art.icon(9), size: 20) }
                    .offset(x: -6, y: 2)
                    .accessibilityLabel("Đóng")
            }
        }
    }
}

/// Ô giấy bên trong bảng.
struct PaperCard<Content: View>: View {
    var special = false
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SkinView(skin: special ? .special : .paper, px: 0.22))
    }
}

/// Biểu tượng tài nguyên + số; số đỏ khi thiếu.
struct Amount: View {
    /// Số gọn cho HUD: 12345 thành "12.3k", 1234567 thành "1.2M", để HUD không tràn khi nhiều tiền.
    static func short(_ v: Int) -> String {
        let a = abs(v)
        if a >= 1_000_000 { return String(format: "%.1fM", Double(v) / 1_000_000) }
        if a >= 10_000 { return String(format: "%.1fk", Double(v) / 1000) }
        return "\(v)"
    }

    let icon: Int
    let value: Int
    var need: Int?
    var size: CGFloat = 18
    var onPaper = true

    var body: some View {
        HStack(spacing: 3) {
            PixelIcon(image: Art.icon(icon), size: size)
            let text = need.map { "\(Amount.short(min(value, $0)))/\(Amount.short($0))" } ?? Amount.short(value)
            let short = need.map { value < $0 } ?? false
            if onPaper {
                Text(text)
                    .font(.system(size: size * 0.72, weight: .heavy, design: .rounded).monospacedDigit())
                    .foregroundStyle(short ? Ink.bad : Ink.dark)
                    .lineLimit(1)
                    .fixedSize()
            } else {
                Text(text)
                    .font(.system(size: size * 0.72, weight: .heavy, design: .rounded).monospacedDigit())
                    .outlined(short ? Color(rgb: 0xFF8A7A) : .white)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
    }
}
