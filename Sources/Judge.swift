import Foundation

/// 判断结果
struct Verdict {
    var accept: Bool
    var speech: String
    var perMinute: Double
    var netHourly: Double
    var reason: String
}

enum Judge {

    // ===== 参数（和"规则一页纸"对应，改这里就行）=====
    static let fuelPerKm = 0.265        // 每公里成本（油+车损），由每日油价算出
    static let minPerMinute = 0.30      // 一分钟不到 3 毛 → 不接
    static let longKm = 10.0            // 超过 10 公里算长单
    static let longPerMinute = 0.50     // 长单要求一分钟 5 毛

    /// 死区关键词：地址里出现这些，说明送到山里/海边/工业区尽头，回来必空跑
    static let deadZoneWords: [String] = [
        // 西边山区海边
        "scenic drive", "piha", "karekare", "bethells", "muriwai", "huia",
        "whatipu", "cornwallis", "titirangi", "swanson",
        // 东南海边
        "clevedon", "kawakawa bay", "orere", "hunua", "maraetai",
        "beachlands", "whitford", "brookby",
        // 北岸远端
        "stillwater", "silverdale", "orewa", "whangaparaoa", "gulf harbour",
        "army bay", "tindalls",
        // 机场/工业区尽头
        "mangere", "wiri",
    ]

    static func evaluate(_ o: OrderInfo) -> Verdict {
        let perMin = o.pay / o.minutes
        let fuel = o.km * fuelPerKm
        let netHourly = (o.pay - fuel) / (o.minutes / 60.0)
        let lower = o.raw.lowercased()

        // 规则 1：送到死区 → 不接（回来没单，油白烧）
        if let hit = deadZoneWords.first(where: { lower.contains($0) }) {
            return Verdict(
                accept: false,
                speech: "不接，送到 \(hit) 那边，回来没单。",
                perMinute: perMin, netHourly: netHourly,
                reason: "落点是死区（\(hit)）"
            )
        }

        // 规则 2：一分钟不到 3 毛
        if perMin < minPerMinute {
            return Verdict(
                accept: false,
                speech: "不接，一分钟才 \(cents(perMin))。",
                perMinute: perMin, netHourly: netHourly,
                reason: "每分钟低于 0.30"
            )
        }

        // 规则 2：长单要求更高
        if o.km > longKm && perMin < longPerMinute {
            return Verdict(
                accept: false,
                speech: "不接，跑 \(Int(o.km)) 公里才一分钟 \(cents(perMin))。",
                perMinute: perMin, netHourly: netHourly,
                reason: "长单每分钟低于 0.50"
            )
        }

        // 规则 3：其他都接
        return Verdict(
            accept: true,
            speech: "接，一分钟 \(cents(perMin))，每小时 \(Int(netHourly)) 块。",
            perMinute: perMin, netHourly: netHourly,
            reason: "通过"
        )
    }

    /// 0.462 → "4毛6"
    private static func cents(_ v: Double) -> String {
        let jiao = Int(v * 10) % 10
        let fen = Int((v * 100).rounded()) % 10
        return "\(jiao)毛\(fen)"
    }
}
