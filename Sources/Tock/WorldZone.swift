import Foundation

// MARK: - 국가별 시간대

struct WorldZone: Identifiable {
    let id: String        // IANA 식별자
    let region: String    // ISO 국가 코드 ("" = UTC)
    let code: String      // 시계에 표시할 도시 코드

    var timeZone: TimeZone { TimeZone(identifier: id) ?? .gmt }

    static let all: [WorldZone] = [
        .init(id: "Pacific/Auckland", region: "NZ", code: "AKL"),
        .init(id: "Australia/Sydney", region: "AU", code: "SYD"),
        .init(id: "Asia/Seoul", region: "KR", code: "SEL"),
        .init(id: "Asia/Tokyo", region: "JP", code: "TYO"),
        .init(id: "Asia/Shanghai", region: "CN", code: "BJS"),
        .init(id: "Asia/Taipei", region: "TW", code: "TPE"),
        .init(id: "Asia/Hong_Kong", region: "HK", code: "HKG"),
        .init(id: "Asia/Singapore", region: "SG", code: "SIN"),
        .init(id: "Asia/Manila", region: "PH", code: "MNL"),
        .init(id: "Asia/Bangkok", region: "TH", code: "BKK"),
        .init(id: "Asia/Ho_Chi_Minh", region: "VN", code: "SGN"),
        .init(id: "Asia/Jakarta", region: "ID", code: "JKT"),
        .init(id: "Asia/Kolkata", region: "IN", code: "DEL"),
        .init(id: "Asia/Dubai", region: "AE", code: "DXB"),
        .init(id: "Europe/Moscow", region: "RU", code: "MOW"),
        .init(id: "Europe/Istanbul", region: "TR", code: "IST"),
        .init(id: "Africa/Cairo", region: "EG", code: "CAI"),
        .init(id: "Africa/Johannesburg", region: "ZA", code: "JNB"),
        .init(id: "Europe/Berlin", region: "DE", code: "BER"),
        .init(id: "Europe/Paris", region: "FR", code: "PAR"),
        .init(id: "Europe/Madrid", region: "ES", code: "MAD"),
        .init(id: "Europe/Rome", region: "IT", code: "ROM"),
        .init(id: "Europe/Amsterdam", region: "NL", code: "AMS"),
        .init(id: "Europe/Zurich", region: "CH", code: "ZRH"),
        .init(id: "Europe/Stockholm", region: "SE", code: "STO"),
        .init(id: "Europe/London", region: "GB", code: "LON"),
        .init(id: "UTC", region: "", code: "UTC"),
        .init(id: "America/Sao_Paulo", region: "BR", code: "SAO"),
        .init(id: "America/Argentina/Buenos_Aires", region: "AR", code: "BUE"),
        .init(id: "America/Toronto", region: "CA", code: "YTO"),
        .init(id: "America/Vancouver", region: "CA", code: "YVR"),
        .init(id: "America/New_York", region: "US", code: "NYC"),
        .init(id: "America/Chicago", region: "US", code: "CHI"),
        .init(id: "America/Denver", region: "US", code: "DEN"),
        .init(id: "America/Los_Angeles", region: "US", code: "LAX"),
        .init(id: "Pacific/Honolulu", region: "US", code: "HNL"),
        .init(id: "America/Mexico_City", region: "MX", code: "MEX"),
    ]

    static func find(_ id: String) -> WorldZone? { id.isEmpty ? nil : all.first { $0.id == id } }

    /// 앱 언어의 국가 이름순. 같은 나라 안에서는 동쪽부터. UTC 는 맨 앞.
    static var sorted: [WorldZone] {
        let lang = Prefs.shared.uiLang
        return all.map { ($0, $0.country(lang), $0.timeZone.secondsFromGMT()) }.sorted { a, b in
            if a.0.region.isEmpty != b.0.region.isEmpty { return a.0.region.isEmpty }
            if a.0.region != b.0.region { return a.1.compare(b.1, locale: lang.locale) == .orderedAscending }
            return a.2 > b.2
        }.map(\.0)
    }

    func country(_ lang: AppLang) -> String {
        region.isEmpty ? "UTC" : (lang.locale.localizedString(forRegionCode: region) ?? region)
    }

    /// "대한민국 (UTC+9)", 시간대가 여럿인 나라는 "미국 · New York (UTC−5)"
    func label(_ lang: AppLang) -> String {
        if region.isEmpty { return "UTC" }
        var s = country(lang)
        if WorldZone.all.filter({ $0.region == region }).count > 1 {
            s += " · " + (id.split(separator: "/").last ?? "").replacingOccurrences(of: "_", with: " ")
        }
        let m = timeZone.secondsFromGMT() / 60
        let mm = abs(m) % 60
        return s + " (UTC" + (m < 0 ? "−" : "+") + "\(abs(m) / 60)" + (mm == 0 ? "" : String(format: ":%02d", mm)) + ")"
    }
}
