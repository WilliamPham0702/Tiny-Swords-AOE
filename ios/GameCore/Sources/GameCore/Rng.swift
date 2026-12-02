// Số ngẫu nhiên có hạt giống, giống hệt mulberry32 của bản web (src/game/rng.ts)
// để cùng hạt giống thì cùng kết quả trên web và iOS.

public final class Mulberry32 {
    private var a: UInt32

    public init(seed: UInt32) { a = seed }

    /// Trạng thái hiện tại (để lưu ván; dựng lại bằng `init(seed:)` thì chạy tiếp đúng dãy số).
    public var state: UInt32 { a }

    /// Hạt giống từ số nguyên bất kỳ (lấy 32 bit thấp như `>>> 0` của JavaScript).
    public convenience init(_ seed: Int) { self.init(seed: UInt32(truncatingIfNeeded: seed)) }

    /// Số thực trong [0, 1).
    public func next() -> Double {
        a = a &+ 0x6D2B_79F5
        var t = a
        t = (t ^ (t >> 15)) &* (t | 1)
        t ^= t &+ ((t ^ (t >> 7)) &* (t | 61))
        return Double(t ^ (t >> 14)) / 4_294_967_296
    }

    /// Số nguyên trong [0, n).
    public func int(_ n: Int) -> Int { n <= 0 ? 0 : Swift.min(n - 1, Int(next() * Double(n))) }

    public func pick<T>(_ items: [T]) -> T { items[int(items.count)] }
}

/// Xáo trộn kiểu Fisher-Yates, giống `shuffle` của bản web.
public func shuffled<T>(_ items: [T], _ rand: Mulberry32) -> [T] {
    var a = items
    var i = a.count - 1
    while i > 0 {
        let j = Int(rand.next() * Double(i + 1))
        a.swapAt(i, j)
        i -= 1
    }
    return a
}

/// Hạt giống theo mã nước, giống `[...code].reduce((a, ch) => a * 31 + ch, 7)` của bản web.
public func codeSeed(_ code: String) -> Int {
    code.unicodeScalars.reduce(7) { $0 &* 31 &+ Int($1.value) }
}
