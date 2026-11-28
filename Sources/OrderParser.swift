import Foundation

/// 从屏幕文字里抠出：金额、分钟数、公里数
struct OrderInfo {
    var pay: Double
    var minutes: Double
    var km: Double
    var raw: String
}

enum OrderParser {

    /// 从一屏 OCR 文字里找订单信息；找不全就返回 nil（绝不瞎猜）
    static func parse(_ text: String) -> OrderInfo? {
        let flat = text.replacingOccurrences(of: "\n", with: " ")

        let pay = findPay(flat)
        let minutes = findMinutes(flat)
        let km = findKm(flat)

        guard let p = pay, let m = minutes, let k = km else { return nil }
        return OrderInfo(pay: p, minutes: m, km: k, raw: flat)
    }

    /// 金额：$8.57 / NZ$14.50 / 8.57 元
    private static func findPay(_ s: String) -> Double? {
        let patterns = [
            #"NZ\$\s*(\d+(?:\.\d{1,2})?)"#,
            #"\$\s*(\d+(?:\.\d{1,2})?)"#,
        ]
        for p in patterns {
            if let m = firstMatch(p, in: s), let v = Double(m) { return v }
        }
        return nil
    }

    /// 分钟：20 min / 24分钟 / (24 min)
    private static func findMinutes(_ s: String) -> Double? {
        let patterns = [
            #"(\d{1,3})\s*min"#,
            #"(\d{1,3})\s*分钟"#,
            #"\(\s*(\d{1,3})\s*min\s*\)"#,
        ]
        for p in patterns {
            if let m = firstMatch(p, in: s), let v = Double(m), v > 0, v < 180 { return v }
        }
        return nil
    }

    /// 公里：9.5 km / 14.0 公里 / (9.5 km)
    private static func findKm(_ s: String) -> Double? {
        let patterns = [
            #"(\d+(?:\.\d{1,2})?)\s*km"#,
            #"(\d+(?:\.\d{1,2})?)\s*公里"#,
        ]
        for p in patterns {
            if let m = firstMatch(p, in: s), let v = Double(m), v > 0, v < 200 { return v }
        }
        return nil
    }

    private static func firstMatch(_ pattern: String, in text: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let m = re.firstMatch(in: text, options: [], range: range) else { return nil }
        guard m.numberOfRanges > 1, let r = Range(m.range(at: 1), in: text) else { return nil }
        return String(text[r])
    }
}
