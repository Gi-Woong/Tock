import Foundation

/// 한국어·영어 문장에서 일정 이름과 시작 시각을 찾음. 기기 안에서 규칙으로만 처리하고 어디에도 보내지 않음
/// 예: "내일 오후 3시에 민수랑 회의 있어", "Lunch with Sam next Friday at noon", "30분 뒤 전화"
struct AgendaParser {
    let now: Date
    let cal: Calendar
    /// 12/20 을 월/일로 읽음
    let monthFirst: Bool
    /// "3:30" 을 오후로 봄 ("03:30" 은 언제나 새벽)
    let guessPM: Bool

    private var s = ""
    /// parse 뒤에 읽음: 끝나는 시각을 적었으면 ("3시부터 5시까지", "3~5시", "1시간 동안")
    private(set) var end: Date?
    private var endHour: (h: Int, m: Int, exact: Bool)?   // exact: 24시간제나 오전/오후로 적음
    private var length: Int?   // 분


    init(now: Date, timeZone: TimeZone, monthFirst: Bool, guessPM: Bool) {
        self.now = now
        self.monthFirst = monthFirst
        self.guessPM = guessPM
        var c = Calendar(identifier: .gregorian)
        c.timeZone = timeZone
        c.firstWeekday = 2   // 월요일 시작: "다음 주", "next Friday"
        cal = c
    }

    /// 반복 일정 (지원하지 않으므로 한 번짜리로 잘못 넣지 않게 거절)
    static func repeats(_ raw: String) -> Bool {
        raw.range(of: #"(?<!\p{L})(매일|매주|매달|매월|매년|격주)(?!\p{L})|(?<!\p{L})every\s+(other\s+)?(day|week|month|year|morning|afternoon|evening|night|weekday|mon|tue|wed|thu|fri|sat|sun)"#,
                  options: [.regularExpression, .caseInsensitive]) != nil
    }

    // MARK: 찾기 도구

    private static var cache: [String: NSRegularExpression] = [:]
    private static let mark = "\u{1}"   // 시각이 있던 자리

    /// 처음 맞는 곳을 떼어 내고 그룹을 돌려줌
    private mutating func take(_ pattern: String, leaving: String = " ") -> [String]? {
        let re: NSRegularExpression
        if let c = Self.cache[pattern] { re = c } else {
            guard let c = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { assertionFailure(pattern); return nil }
            Self.cache[pattern] = c
            re = c
        }
        let ns = s as NSString
        guard let m = re.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { return nil }
        let g = (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0)) }
        s = ns.replacingCharacters(in: m.range, with: leaving)
        return g
    }

    /// 앞뒤 빈칸을 빼고, 전각(１５：００)이나 다른 문자 체계의 숫자를 0–9 로
    private static func plain(_ raw: String) -> String {
        var out = String.UnicodeScalarView()
        for u in raw.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars where u != "\u{1}" {
            if u == "：" { out.append(":") }
            else if u.value > 127, u.properties.generalCategory == .decimalNumber, let v = u.properties.numericValue { out.append(Unicode.Scalar(UInt8(48 + Int(v)))) }
            else { out.append(u) }
        }
        return String(out)
    }

    // MARK: 숫자와 낱말

    private static let koHours = ["한": 1, "두": 2, "세": 3, "네": 4, "다섯": 5, "여섯": 6, "일곱": 7, "여덟": 8, "아홉": 9, "열": 10, "열한": 11, "열두": 12]
    private static let koMinutes = ["오": 5, "십": 10, "십오": 15, "이십": 20, "이십오": 25, "삼십": 30, "삼십오": 35, "사십": 40, "사십오": 45, "오십": 50, "오십오": 55]
    private static let koDays = ["하루": 1, "이틀": 2, "사흘": 3, "나흘": 4, "닷새": 5, "엿새": 6, "이레": 7, "여드레": 8, "아흐레": 9, "열흘": 10, "보름": 15, "일주일": 7,
                                  "이일": 2, "삼일": 3, "사일": 4, "오일": 5, "육일": 6, "칠일": 7, "팔일": 8, "구일": 9, "십일": 10]
    private static let enNumbers = ["a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10,
                                    "eleven": 11, "twelve": 12, "fifteen": 15, "twenty": 20, "thirty": 30, "forty": 40, "forty-five": 45, "fifty": 50]
    private static let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]

    /// 영어가 아닌 앱 언어의 달 이름 (앞에 날짜가 있을 때만 봄)
    private static let otherMonths: [String: Int] = {
        let names = [["januar", "jänner", "enero", "janvier", "gennaio", "janeiro", "января"], ["februar", "febrero", "février", "febbraio", "fevereiro", "февраля"],
                     ["märz", "marzo", "mars", "março", "марта"], ["abril", "avril", "aprile", "апреля"], ["mai", "mayo", "maggio", "maio", "мая"],
                     ["juni", "junio", "juin", "giugno", "junho", "июня"], ["juli", "julio", "juillet", "luglio", "julho", "июля"], ["agosto", "août", "августа"],
                     ["septiembre", "septembre", "settembre", "setembro", "сентября"], ["oktober", "octubre", "octobre", "ottobre", "outubro", "октября"],
                     ["noviembre", "novembre", "novembro", "ноября"], ["dezember", "diciembre", "décembre", "dicembre", "dezembro", "декабря"]]
        return Dictionary(uniqueKeysWithValues: names.enumerated().flatMap { i, l in l.map { ($0, i + 1) } })
    }()

    private static func number(_ t: String) -> Int? {
        let k = t.lowercased()
        return Int(k) ?? koHours[k] ?? koMinutes[k] ?? enNumbers[k]
    }

    // 정규식 조각
    private static let koH = "열한|열두|다섯|여섯|일곱|여덟|아홉|한|두|세|네|열"
    private static let koM = "오십오|사십오|삼십오|이십오|십오|오십|사십|삼십|이십|십|오"
    private static let enN = "forty-five|fifteen|eleven|twelve|twenty|thirty|three|seven|eight|forty|fifty|four|five|nine|one|two|six|ten"
    private static let koPart = #"(?:(새벽|아침|오전|정오|낮|점심|오후|저녁|밤|午前|午後|上午|下午)에?\s*)?"#
    private static let koClock = #"[시時时点點](?!간|間|리즈|즌)(?:\s*(?:(\d{1,2}|"# + koM + #")\s*[분分]|([반半])(?!\p{L}(?<!에|부|쯤|까|으|로)))?)?(?:\s*정각)?"#
    private static let koParticle = #"(?:(?:쯤|경)?(?:에는|에|으로|로|부터|까지)?(?!\p{L}))?"#
    private static let ampm = #"(?:\s*(a\.m\.|p\.m\.|am|pm)(?!\p{L}))"#
    private static let at = #"(?:(?<!\p{L})(?:at|by|from|around|for)\s+|@\s*)?"#
    private static let enWeek = #"(monday|tuesday|wednesday|thursday|friday|saturday|sunday|tues|thurs|thur|mon|tue|wed|thu|fri|(?-i:Sat|Sun)(?=\s*(?:$|[\d,@]|(?:at|noon|from|midnight)(?!\p{L})))|(?<=on |this |next )(?:sat|sun))(?!\p{L})"#
    private static let enMonth = #"(january|february|march|april|june|july|august|september|october|november|december|jan|feb|mar|apr|may|jun|jul|aug|sept|sep|oct|nov|dec)\.?"#

    private enum Half { case am, pm, night, noon }

    private static func half(_ w: String) -> Half? {
        switch w.lowercased().replacingOccurrences(of: ".", with: "") {
        case "새벽", "아침", "오전", "午前", "上午", "am", "morning", "breakfast": return .am
        case "오후", "저녁", "午後", "下午", "pm", "afternoon", "evening", "dinner": return .pm
        case "낮", "점심", "lunch": return .noon
        case "밤", "night", "tonight": return .night
        default: return nil
        }
    }

    // MARK: 본체

    /// parse 뒤에 읽음: 오전/오후를 안 적어서 다르게도 읽을 수 있는 시각 (제안용)
    private(set) var others: [Date] = []

    mutating func parse(_ raw: String) -> (title: String, start: Date)? {
        guard !Self.repeats(raw) else { return nil }
        s = Self.plain(raw)
        takeLength()
        if let t = takeOffset() { setEnd(t); return finish(t) }

        let today = cal.startOfDay(for: now)
        var day: Date?, dayWord = "", fixed = false   // fixed: 지났어도 다음 주로 미루지 않음
        // tomorrow morning, Friday night
        if let g = take(#"(?<=tomorrow|today|(?:mon|tues|wednes|thurs|fri|satur|sun)day)\s+(morning|afternoon|evening|night)(?!\p{L})"#) { dayWord = g[1] }
        switch takeDay(today) {
        case .bad: return nil
        case .none: break
        case let .found(d, f): day = d; fixed = f
        }
        if let g = take(#"(?<!\p{L})tonight(?!\p{L})"#) { dayWord = g[0]; day = day ?? today; fixed = true }
        _ = take(#"(?<!\p{L})(?:이따가?|있다가)(?!\p{L})"#)

        guard let clock = takeClock(day: day != nil, hint: dayWord) else { return nil }
        guard clock.hour < 24, clock.minute < 60 else { return nil }
        takeEnd()

        // 오전/오후를 안 적었으면 1–6시는 오후, 7–11시는 오전이 먼저. 지났으면 같은 날 반대쪽
        func make(_ d: Date, _ h: Int) -> Date? {
            cal.date(byAdding: .day, value: clock.nextDay ? 1 : 0, to: d).flatMap { cal.date(bySettingHour: h, minute: clock.minute, second: 0, of: $0) }
        }
        var hours = [clock.hour]
        if clock.open, (1...11).contains(clock.hour) {
            hours = clock.hour <= 6 ? [clock.hour + 12] : clock.canFlip || fixed && day == today ? [clock.hour, clock.hour + 12] : [clock.hour]
        }
        let base = day ?? today
        if clock.open, (1...11).contains(clock.hour) {   // 새벽은 일부러 적을 때가 많아 뺌
            others = [clock.hour, clock.hour + 12].filter { $0 >= 6 }.compactMap { make(base, $0) }.filter { $0 > now }
        }
        if let t = hours.compactMap({ make(base, $0) }).first(where: { $0 > now }) { setEnd(t); return finish(t, fallback: clock.word) }
        if fixed { return nil }
        // 날짜가 없으면 내일, 요일만 적었으면 다음 주
        guard let d = cal.date(byAdding: .day, value: day == nil ? 1 : 7, to: base), let t = make(d, hours[0]), t > now else { return nil }
        setEnd(t)
        return finish(t, fallback: clock.word)
    }

    /// 날짜, 시각, 이름이 적혀 있는지 따로 봄 (제안용). 시각이 없어도 됨
    mutating func parts(_ raw: String) -> Parts {
        s = Self.plain(raw)
        func named() -> Bool {
            guard let t = finish(now)?.title else { return false }
            return t.contains(where: \.isLetter) && !["오전", "오후", "아침", "저녁"].contains(t)
        }
        if let t = takeOffset() { return Parts(day: cal.startOfDay(for: t), clock: 0, named: named()) }
        var day: Date?
        switch takeDay(cal.startOfDay(for: now)) {
        case let .found(d, _): day = d
        case .bad: day = cal.startOfDay(for: now)
        case .none: break
        }
        let clock = takeClock(day: false, hint: "")?.hour
        if clock != nil { takeEnd() }
        return Parts(day: day, clock: clock, named: named())
    }

    // MARK: 지금부터 ("30분 뒤", "in 2 hours")

    private mutating func takeOffset() -> Date? {
        var minutes: Int?
        let after = #"\s*(?:뒤|후|있다가|이따가?)(?:에)?(?!\p{L})"#
        if let g = take(#"(?<![\p{L}\d])(\d{1,2}|"# + Self.koH + #")\s*시간\s*(?:(\d{1,3}|"# + Self.koM + #")\s*분|(반))?"# + after) {
            minutes = (Self.number(g[1]) ?? 0) * 60 + (g[3].isEmpty ? Self.number(g[2]) ?? 0 : 30)
        } else if let g = take(#"(?<![\p{L}\d])(?<!시 )(\d{1,3}|"# + Self.koM + #")\s*분"# + after) {
            minutes = Self.number(g[1])
        } else if take(#"(?<!\p{L})(?:in\s+half\s+an?\s+hour|half\s+an?\s+hour\s+from\s+now)(?!\p{L})"#) != nil {
            minutes = 30
        } else if take(#"(?<!\p{L})in\s+an?\s+hour\s+and\s+a\s+half(?!\p{L})"#) != nil {
            minutes = 90
        } else {
            let n = #"(\d{1,3}(?:\.\d)?|an?|"# + Self.enN + ")"
            let hour = n + #"\s*(?:hours?|hrs?|h)(?:\s*(?:and\s+)?(?:(a\s+half)|(\d{1,2})\s*(?:minutes?|mins?|m)))?"#
            let minute = n + #"\s*(?:minutes?|mins?|m)"#
            for (a, b) in [(#"(?<!\p{L})in\s+"#, #"(?!\p{L})"#), (#"(?<![\p{L}\d.])"#, #"\s+from\s+now(?!\p{L})"#)] {
                if let g = take(a + hour + b) {
                    minutes = Int((Double(g[1]) ?? Double(Self.number(g[1]) ?? 0)) * 60) + (g[2].isEmpty ? Int(g[3]) ?? 0 : 30)
                } else if let g = take(a + minute + b) {
                    minutes = Self.number(g[1])
                }
                if minutes != nil { break }
            }
        }
        guard let m = minutes, m > 0 else { return nil }
        let t = now.addingTimeInterval(Double(m) * 60)
        return cal.dateInterval(of: .minute, for: t)?.start
    }

    // MARK: 날짜

    private enum Day { case none, bad, found(Date, fixed: Bool) }

    private mutating func takeDay(_ today: Date) -> Day {
        let cal = self.cal
        func make(_ y: Int, _ m: Int, _ d: Int) -> Date? {
            guard (1...12).contains(m), (1...31).contains(d),
                  let r = cal.date(from: DateComponents(year: y, month: m, day: d)), cal.component(.day, from: r) == d else { return nil }
            return r
        }
        let thisYear = cal.component(.year, from: today)
        var yearHint: Int?   // "내년 3월 5일"
        /// 연도가 없으면 올해, 지난 날짜면 내년. 두 자리 연도는 2000년대
        func date(_ y: Int?, _ m: Int, _ d: Int) -> Date? {
            if let y = y ?? yearHint { return make(y < 100 ? 2000 + y : y, m, d) }
            guard let r = make(thisYear, m, d) else { return make(thisYear + 1, m, d) }
            return r < today ? make(thisYear + 1, m, d) : r
        }
        func add(_ c: Calendar.Component, _ n: Int) -> Date { cal.date(byAdding: c, value: n, to: today)! }
        /// n달 뒤의 d일 (d 가 없으면 말일)
        func inMonth(_ n: Int, _ d: Int?) -> Date? {
            let first = cal.date(byAdding: .month, value: n, to: cal.dateInterval(of: .month, for: today)!.start)!
            let c = cal.dateComponents([.year, .month], from: first)
            return make(c.year!, c.month!, d ?? cal.range(of: .day, in: .month, for: first)!.count)
        }
        func months(_ w: String) -> Int { w.hasPrefix("다다음") ? 2 : w.hasPrefix("이") ? 0 : 1 }
        let p = #"(?:에는|에|은|날|로|으로)?(?!\p{L})"#, on = #"(?:(?<!\p{L})(?:on|for|by)\s+)?(?:the\s+)?"#
        let tail = #"(?:\s*[일日号號])?(?:날)?(?:에(?!\p{L}))?"#
        let Y = #"((?:19|20)\d{2})"#, start = #"(?<![\p{L}\d.:/-])"#
        // 점이나 하이픈으로 쓴 짧은 날짜는 바로 뒤에 요일이나 시각이 올 때만 날짜로 봄 ("3-4명", "1.5 버전")
        let thenTime = #"(?=\s*\.?\s*(?:\(?[월화수목금토일](?:요일|욜|\))|(?:(?:새벽|아침|오전|낮|점심|오후|저녁|밤|at|um|à|a\s+las|às|alle|в|@)\s*)?\d{1,2}(?::\d|\s*[시時时点](?!즌|리즈|간)|\s*(?:am|pm)(?!\p{L}))|정오|자정|noon|midnight))"#
        let thisOrNext = #"(?<!\p{L})(이번\s*달|이달|다다음\s*달|다음\s*달|담\s*달|내달)\s*"#

        if let g = take(#"(?<!\p{L})(올해|금년|내년|명년|후년)(?:에)?\s*(?=\d{1,2}\s*(?:[월月/.-]))"#) {
            yearHint = thisYear + (["올해", "금년"].contains(g[1]) ? 0 : g[1] == "후년" ? 2 : 1)
        }
        takeSpokenDate()

        var exact: Date?, hit = false
        if let g = take(start + Y + #"\s?([-/.])\s?(\d{1,2})\s?\2\s?(\d{1,2})(?!\d)(?:T(?=\d)|\.(?!\d)|"# + tail + ")") {   // 2026-12-20, 2026. 12. 20.
            hit = true; exact = date(Int(g[1]), Int(g[3])!, Int(g[4])!)
        } else if let g = take(#"(?<!\d)['’‘]?((?:20)?\d{2})\s*[년年]\s*(\d{1,2})\s*[월月]\s*(\d{1,2})(?!\d|:|\s*[시時时点])"# + tail) {
            hit = true; exact = date(Int(g[1]), Int(g[2])!, Int(g[3])!)
        } else if let g = take(start + #"(\d{1,2})\s?([-/.])\s?(\d{1,2})\s?\2\s?"# + Y + #"(?!\d)(?:에(?!\p{L}))?"#) {   // 20.12.2026, 12/20/2026
            hit = true
            let a = Int(g[1])!, b = Int(g[3])!, y = Int(g[4])!
            exact = monthFirst ? make(y, a, b) ?? make(y, b, a) : make(y, b, a) ?? make(y, a, b)
        } else if let g = take(start + #"(\d{1,2})\s?([-/.])\s?(\d{1,2})\s?\2\s?(\d{1,2})(?![\d:]|[-/]\d)(?:\.(?!\d)|"# + tail + ")") {   // 26.12.20, 12/20/26, 20.12.26
            hit = true
            let a = Int(g[1])!, b = Int(g[3])!, c = Int(g[4])!
            // 자리만으로는 알 수 없으므로 언어의 순서대로 보고 앞으로 올 날짜가 되는 것을 고름
            let orders = monthFirst ? [(a, b, c), (c, a, b), (c, b, a)] : [(c, b, a), (a, b, c), (c, a, b)]
            exact = orders.compactMap { date($0.0, $0.1, $0.2) }.first { $0 >= today && $0 < add(.year, 20) }
        } else if let d = takeDigits(today, make) {   // 20261220, 261220
            hit = true; exact = d
        } else if let g = take(#"(?<!\d)(\d{1,2})\s*[월月]\s*(\d{1,2})(?:\s*[일日号號](?:날)?(?:에(?!\p{L}))?|(?![\p{L}\d:./-]|\s*[시時时点]))"#) {   // 12월 20일, 12월 20
            hit = true; exact = date(nil, Int(g[1])!, Int(g[2])!)
        } else if let g = take(#"(?<!\d)(\d{1,2})\s*월\s*말일"# + p) {
            hit = true
            let m = Int(g[1])!, y = yearHint ?? (m < cal.component(.month, from: today) ? thisYear + 1 : thisYear)
            exact = make(y, m, 1).flatMap { make(y, m, cal.range(of: .day, in: .month, for: $0)!.count) }
        } else if let g = take(thisOrNext + "말일" + p) {
            hit = true; exact = inMonth(months(g[1]), nil)
        } else if take(#"(?<!\p{L})(?:말일"# + p + #"|월말(?:에)?"# + thenTime + ")") != nil {
            hit = true; exact = inMonth(0, nil)
        } else if let g = take(#"(?<![\d/])(\d{1,2})/(\d{1,2})(?![\d/])"# + tail) {
            hit = true
            let a = Int(g[1])!, b = Int(g[2])!
            exact = monthFirst ? date(nil, a, b) : date(nil, b, a)
        } else if monthFirst, let g = take(#"(?<![\p{L}\d.])(1[0-2]|0?[1-9])\.\s?([0-3]\d)(?![\d%]|\.\d)\.?"#)   // 12.25
                    ?? take(start + #"(1[0-2]|0?[1-9])(?:\.\s?|-)([0-3]?\d)(?!\d|[.-]\d)\.?"# + thenTime) {                     // 1.5 15:00, 12-20 오후 3시
            hit = true; exact = date(nil, Int(g[1])!, Int(g[2])!)
        } else if !monthFirst, let g = take(start + #"([0-3]?\d)\.\s?(1[0-2]|0?[1-9])\.(?!\d)"#) ?? take(start + #"([0-3]?\d)[.-](1[0-2]|0?[1-9])(?![\d.-])"# + thenTime) {   // 20.12.
            hit = true; exact = date(nil, Int(g[2])!, Int(g[1])!)
        } else if let g = take(on + #"(?<!\p{L})"# + Self.enMonth + #"\s+(\d{1,2})(?:st|nd|rd|th)?(?!\d|:|\s*(?:am|pm|a\.m|p\.m)(?!\p{L}))(?:,?\s+(20\d{2})(?!\d))?"#) {
            hit = true; exact = date(Int(g[3]), Self.months.firstIndex(of: String(g[1].lowercased().prefix(3)))! + 1, Int(g[2])!)
        } else if let g = take(on + #"(?<![\d:/])(\d{1,2})(?:st|nd|rd|th)?(?:\s+|-)(?:of\s+)?"# + Self.enMonth + #"(?!\p{L})(?:(?:,?\s+|-)(20\d{2})(?!\d))?"#) {
            hit = true; exact = date(Int(g[3]), Self.months.firstIndex(of: String(g[2].lowercased().prefix(3)))! + 1, Int(g[1])!)
        } else if let g = take(#"(?<![\d:/])(\d{1,2})(?:\.|er|º|°)?\s+(?:de\s+)?("# + Self.otherMonths.keys.sorted { $0.count > $1.count }.joined(separator: "|") + #")(?!\p{L})(?:\s+(?:de\s+)?(20\d{2})(?!\d))?"#) {   // 20. Dezember, 20 de diciembre de 2026
            hit = true; exact = date(Int(g[3]), Self.otherMonths[g[2].lowercased()]!, Int(g[1])!)
        } else if let g = take(thisOrNext + #"(\d{1,2})일"# + p) {
            hit = true; exact = inMonth(months(g[1]), Int(g[2])!)
        } else if let g = take(#"(?<![\p{L}\d])(\d{1,2})일"# + p + #"(?!\s*(?:뒤|후|간|동안|차))"#) ?? take(#"(?<!\p{L})(?:on|for|by)\s+the\s+(\d{1,2})(?:st|nd|rd|th)(?!\p{L})"#) {
            hit = true; exact = (0...2).compactMap { inMonth($0, Int(g[1])!) }.first { $0 >= today }
        }
        if hit {
            guard let d = exact, d >= today else { return .bad }
            dropWeekday(of: d)
            return .found(d, fixed: true)
        }

        // N일 뒤, N주 뒤
        let later = #"\s*(?:뒤|후|있다가?|이따가?|지나서)"#
        if let g = take(#"(?<![\p{L}\d])(?:(\d{1,3})\s*일|("# + Self.koDays.keys.sorted { $0.count > $1.count }.joined(separator: "|") + "))" + later + p) {
            let d = add(.day, Int(g[1]) ?? Self.koDays[g[2]] ?? 0)
            dropWeekday(of: d)
            return .found(d, fixed: true)
        }
        let count = #"(\d{1,3}|(?:a\s+)?couple(?:\s+of)?|an?|"# + Self.enN + #")\s+(day|week|month)s?"#
        if let g = take(#"(?<!\p{L})in\s+"# + count + #"(?!\p{L})"#) ?? take(#"(?<![\p{L}\d])"# + count + #"\s+(?:from\s+(?:now|today)|later)(?!\p{L})"#) {
            let n = g[1].lowercased().contains("couple") ? 2 : Self.number(g[1]) ?? 0, u = g[2].lowercased()
            return .found(u == "day" ? add(.day, n) : u == "week" ? add(.day, n * 7) : add(.month, n), fixed: true)
        }
        if let g = take(#"(?<![\p{L}\d])(\d{1,2}|한|두|세)\s*(?:달|개월)"# + later + p) { return .found(add(.month, Self.number(g[1]) ?? 0), fixed: true) }

        // 주 (월요일 시작) + 요일
        var week: Int?
        if take(#"(?<!\p{L})(?:다다음|다담)\s*주"# + p) != nil || take(#"(?<!\p{L})(?:the\s+)?week\s+after\s+next(?!\p{L})"#) != nil { week = 2 }
        else if take(#"(?<!\p{L})(?:다음\s*주|담\s*주|내주|차주)"# + p) != nil || take(#"(?<!\p{L})next\s+week(?!\p{L})"#) != nil { week = 1 }
        else if take(#"(?<!\p{L})(?:이번\s*주|금주)"# + p) != nil || take(#"(?<!\p{L})this\s+week(?!\p{L})"#) != nil { week = 0 }
        else if let g = take(#"(?<![\p{L}\d])(\d{1,2}|한|두|세)\s*주(?:일)?"# + later + p) { week = Self.number(g[1]) }

        var weekday: Int?   // 월 0 … 일 6
        if let g = take(#"(?:(이번|다음|오는)\s*)?(?<!\p{L})([월화수목금토일])(?:요일|욜)"# + p) ?? take(#"()\(([월화수목금토일])\)"#) {
            weekday = "월화수목금토일".firstIndex(of: Character(g[2])).map { "월화수목금토일".distance(from: "월화수목금토일".startIndex, to: $0) }
            if g[1] == "다음", week == nil { week = 1 }
        } else if let g = take(#"(?:(?<!\p{L})(?:on|for|by)\s+)?(?:(?<!\p{L})(next|this|coming)\s+)?(?<!\p{L})"# + Self.enWeek) {
            weekday = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"].firstIndex(of: String(g[2].lowercased().prefix(3)))
            if g[1].lowercased() == "next", week == nil { week = 1 }
        }
        let todayIndex = (cal.component(.weekday, from: today) + 5) % 7
        if let w = weekday {
            if let n = week {
                let d = add(.day, n * 7 + w - todayIndex)
                return d < today ? .bad : .found(d, fixed: true)
            }
            return .found(add(.day, (w - todayIndex + 7) % 7), fixed: false)
        }
        if let n = week { return n == 0 ? .none : .found(add(.day, n * 7), fixed: true) }

        // 오늘, 내일
        if take(#"(?<!\p{L})(?:on\s+)?(?:the\s+)?day\s+after\s+tomorrow(?!\p{L})"#) != nil { return .found(add(.day, 2), fixed: true) }
        for (word, n) in [("그글피", 4), ("글피", 3), ("내일 모레", 2), ("낼 모레", 2), (L("모레"), 2), ("내일모레", 2), ("낼모레", 2), ("모레", 2), (L("내일"), 1), ("내일", 1), ("낼", 1), ("명일", 1), ("익일", 1), ("tomorrow", 1), ("tmrw", 1), (L("오늘"), 0), ("오늘", 0), ("today", 0)]
        where take(#"(?:(?<!\p{L})(?:for|by)\s+)?(?<!\p{L})"# + NSRegularExpression.escapedPattern(for: word).replacingOccurrences(of: " ", with: #"\s+"#) + p) != nil {
            dropWeekday(of: add(.day, n))
            return .found(add(.day, n), fixed: true)
        }
        return .none
    }

    /// 붙여 쓴 날짜: 20261220, 261220. 사번이나 전화번호와 헷갈리지 않게 올 날짜일 때만
    private mutating func takeDigits(_ today: Date, _ make: (Int, Int, Int) -> Date?) -> Date?? {
        let keep = s
        guard let g = take(#"(?<![\p{L}\d.:/-])(20)?(\d{2})(\d{2})(\d{2})(?![\d:/-]|\.\d)(?:에(?!\p{L}))?"#) else { return nil }
        if let d = make(2000 + Int(g[2])!, Int(g[3])!, Int(g[4])!) {
            if !g[1].isEmpty { return .some(d) }
            if d >= today, d < cal.date(byAdding: .year, value: 5, to: today)! { return .some(d) }
        }
        s = keep
        return nil
    }

    /// "십이월 이십일" → "12월 20일"
    private mutating func takeSpokenDate() {
        let ones = ["일": 1, "이": 2, "삼": 3, "사": 4, "오": 5, "육": 6, "칠": 7, "팔": 8, "구": 9]
        func value(_ w: String) -> Int {
            guard let i = w.firstIndex(of: "십") else { return ones[w] ?? 0 }
            return (ones[String(w[..<i])] ?? 1) * 10 + (ones[String(w[w.index(after: i)...])] ?? 0)
        }
        guard let g = take(#"(?<!\p{L})(십[일이]?|[일이삼사오칠팔구]|유|시)월\s*([이삼]?십[일이삼사오육칠팔구]?|[일이삼사오육칠팔구])일(?=에?(?!\p{L}))"#, leaving: "\u{2}") else { return }
        let m = g[1] == "유" ? 6 : g[1] == "시" ? 10 : value(g[1])
        s = s.replacingOccurrences(of: "\u{2}", with: "\(m)월 \(value(g[2]))일")
    }

    /// "12월 20일 (일)", "Sunday, Dec 20" 처럼 같은 날의 요일을 함께 적었으면 뺌
    private mutating func dropWeekday(of d: Date) {
        let i = (cal.component(.weekday, from: d) + 5) % 7
        let ko = Array("월화수목금토일")[i], en = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"][i]
        _ = take(#"\(\s*"# + "\(ko)" + #"(?:요일)?\s*\)|(?<!\p{L})"# + "\(ko)" + #"(?:요일|욜)(?:에)?(?!\p{L})|(?:(?<!\p{L})on\s+)?(?<!\p{L})"# + en + #"(?:day|sday|nesday|rsday|urday|s|rs|r)?(?!\p{L}),?"#)
    }

    // MARK: 시각

    private struct Clock {
        var hour = 0, minute = 0
        var open = false       // 오전/오후를 모름
        var canFlip = true     // 지났으면 같은 날 오후로
        var nextDay = false    // 밤 12시, 자정
        var word = ""          // 이름이 없을 때 쓸 말 ("저녁 7시" → 저녁)
    }

    private mutating func takeClock(day: Bool, hint: String) -> Clock? {
        let l = #"(?<![\d:.])"#, P = Self.koPart, M = Self.mark

        // 3-5pm, from 3 to 5, 오후 3~5시: 시작만 씀
        if let g = take(Self.at + l + #"(\d{1,2})(?::(\d{2}))?\s*(?:-|–|~|to|until)\s*(\d{1,2})(?::(\d{2}))?"# + Self.ampm, leaving: M) {
            guard let h = Int(g[1]), let e = Int(g[3]), (1...12).contains(h), (1...12).contains(e) else { return nil }
            endHour = (e, Int(g[4]) ?? 0, false)
            let pm = g[5].lowercased().hasPrefix("p")
            return clock(h, Int(g[2]) ?? 0, h % 12 <= e % 12 ? (pm ? .pm : .am) : (pm ? .am : .pm), "")
        }
        if let g = take(P + l + #"(\d{1,2})\s*[~–-]\s*(\d{1,2})\s*시(?!간|즌|리즈)"# + Self.koParticle, leaving: M) { endHour = (Int(g[3])!, 0, false); return clock(Int(g[2])!, 0, Self.half(g[1]), g[1], hint) }
        if let g = take(#"(?<!\p{L})from\s+(\d{1,2})(?::(\d{2}))?\s+(?:to|until)\s+\d{1,2}(?::\d{2})?(?!\d|\s*[ap]\.?m)"#, leaving: M) { return clock(Int(g[1])!, Int(g[2]) ?? 0, nil, "", hint) }

        // 16:00, 오후 4:30, 4:30 pm
        if let g = take(P + Self.at + l + #"(\d{1,2}):(\d{2})(?!\d)"# + Self.ampm + "?" + Self.koParticle, leaving: M) {
            let word = g[1] + g[4], half = Self.half(word)
            guard var c = clock(Int(g[2])!, Int(g[3])!, half, g[1], hint) else { return nil }
            if half == nil, c.open { c.canFlip = false; if g[2].hasPrefix("0") || !guessPM { c.open = false } }
            return c
        }
        // 4시, 오후 4시 반, 세 시 삼십 분
        if let g = take(P + #"(?<!\d)(\d{1,2})\s*"# + Self.koClock + Self.koParticle, leaving: M)
            ?? take(P + #"(?<!\p{L})("# + Self.koH + #")\s*"# + Self.koClock + #"(?:(?:쯤|경)?(?:에는|에|으로|로|부터|까지)?(?!\p{L}))"#, leaving: M) {
            return clock(Self.number(g[2])!, g[4].isEmpty ? Self.number(g[3]) ?? 0 : 30, Self.half(g[1]), g[1], hint)
        }
        // 4pm
        if let g = take(Self.at + l + #"(\d{1,2}|"# + Self.enN + ")" + Self.ampm, leaving: M) { return clock(Self.number(g[1])!, 0, Self.half(g[2]), "") }
        // half past three, quarter to 5
        if let g = take(Self.at + #"(?<!\p{L})(half|(?:a\s+)?quarter|\d{1,2}|five|ten|twenty)\s+(past|to)\s+(\d{1,2}|"# + Self.enN + #")(?![\p{L}\d:])"# + Self.ampm + "?", leaving: M) {
            let w = g[1].lowercased(), n = w == "half" ? 30 : w.hasSuffix("quarter") ? 15 : Self.number(w) ?? 0
            guard var h = Self.number(g[3]), (1...12).contains(h), (1...59).contains(n) else { return nil }
            let before = g[2].lowercased() == "to"
            if before { h = h == 1 ? 12 : h - 1 }
            return clock(h, before ? 60 - n : n, Self.half(g[4]), "", hint)
        }
        // 3 o'clock, at 3, at seven thirty
        if let g = take(Self.at + l + #"(?<!\p{L})(\d{1,2}|"# + Self.enN + #")()\s*o['’]?clock(?!\p{L})"#, leaving: M)
            ?? take(#"(?:(?<!\p{L})(?:at|by|around)\s+|@\s*)(\d{1,2}|"# + Self.enN + #")(?:[\s-]+(fifteen|thirty|forty-five))?(?![\p{L}\d:/%-]|\.\d)"#, leaving: M) {
            return clock(Self.number(g[1])!, Self.number(g[2]) ?? 0, nil, "", hint)
        }
        // 정오, 자정
        if take(#"(?<!\p{L})정오(?:에|쯤|부터|까지)?(?!\p{L})"#, leaving: M) != nil || take(Self.at + #"(?<!\p{L})(?:noon|midday)(?!\p{L})"#, leaving: M) != nil { return Clock(hour: 12) }
        if take(#"(?<!\p{L})자정(?:에|쯤|부터|까지)?(?!\p{L})"#, leaving: M) != nil || take(Self.at + #"(?<!\p{L})midnight(?!\p{L})"#, leaving: M) != nil { return Clock(hour: 0, nextDay: true) }
        // "내일 점심 약속": 날짜가 있을 때만 때를 시각으로 (아침 9시, 점심 12시, 저녁 6시). 이름에는 남김
        guard day else { return nil }
        return (hint.isEmpty ? partWord() : hint).flatMap { w in
            switch Self.half(w) {
            case .am: return Clock(hour: 9, word: w)
            case .noon: return Clock(hour: 12, word: w)
            case .pm where w.lowercased() != "afternoon": return Clock(hour: 18, word: w)
            case .night: return Clock(hour: 18, word: w)
            default: return nil
            }
        }
    }

    /// 이름 안에 있는 때: "저녁 약속 7시", "dinner at 7"
    private func partWord() -> String? {
        guard let r = s.range(of: #"(?<!\p{L})(?:아침|점심|저녁|breakfast|morning|lunch|afternoon|dinner|evening)(?!\p{L})"#, options: [.regularExpression, .caseInsensitive]) else { return nil }
        return String(s[r])
    }

    private mutating func clock(_ h: Int, _ m: Int, _ explicit: Half?, _ word: String, _ hint: String = "") -> Clock? {
        var c = Clock(hour: h, minute: m, word: ["아침", "점심", "저녁"].contains(word) ? word : "")
        guard h <= 23 else { return nil }
        var half = explicit
        // in the morning, this evening, tomorrow afternoon
        if half == nil, let g = take(#"(?<!\p{L})(?:in\s+the\s+|this\s+)(morning|afternoon|evening)(?!\p{L})|(?<!\p{L})at\s+night(?!\p{L})"#) { half = g[1].isEmpty ? .night : Self.half(g[1]) }
        if half == nil { half = Self.half(hint) ?? partWord().flatMap(Self.half) }
        if h == 0 || h > 12 { return ["오전", "오후"].contains(word) || (explicit != nil && word.isEmpty) ? nil : c }
        switch half {
        case .am: c.hour = h % 12
        case .pm: c.hour = h % 12 + 12
        case .noon: c.hour = h <= 5 ? h + 12 : h
        case .night:
            if h == 12 { c.hour = 0; c.nextDay = true } else if h <= 4 { c.nextDay = true } else { c.hour = h + 12 }
        case nil: c.open = true
        }
        return c
    }

    /// "3시부터 5시까지", "15:00-16:00": 끝나는 시각은 버림
    private mutating func takeEnd() {
        let K = Self.koPart + #"(?:\d{1,2}|"# + Self.koH + #")\s*"# + Self.koClock
        let T = Self.koPart + #"\d{1,2}:\d{2}(?!\d)"# + Self.ampm + "?"
        let g = take(Self.mark + #"\s*(?:(?:[~–-]|to|until|till)\s*(?:"# + K + "|" + T + #"|\d{1,2}"# + Self.ampm + ")(?:까지)?|(?:" + K + "|" + T + ")까지)", leaving: " " + Self.mark + " ")
        guard let t = g?[0] else { return }
        // 떼어 낸 글만 따로 읽음
        var sub = AgendaParser(now: now, timeZone: cal.timeZone, monthFirst: monthFirst, guessPM: guessPM)
        sub.s = t.replacingOccurrences(of: Self.mark, with: "").replacingOccurrences(of: #"^\s*(?:[~–-]|to|until|till)\s*"#, with: "", options: [.regularExpression, .caseInsensitive])
        if let c = sub.takeClock(day: false, hint: "") { endHour = (c.hour, c.minute, !c.open) }
    }

    /// "1시간 동안", "90분간", "for 2 hours"
    private mutating func takeLength() {
        if let g = take(#"(?<![\p{L}\d])(?:(\d{1,2}|"# + Self.koH + #")\s*시간\s*(반)?\s*)?(?:(\d{1,3})\s*분\s*)?(?<=[간반분]|[간반분]\s)동안(?!\p{L})"#), !(g[1] + g[3]).isEmpty {
            length = (Self.number(g[1]) ?? 0) * 60 + (g[2].isEmpty ? 0 : 30) + (Int(g[3]) ?? 0)
        } else if let g = take(#"(?<!\p{L})for\s+(\d{1,3}(?:\.5)?|an?|"# + Self.enN + #")\s*(hours?|hrs?|h|minutes?|mins?|m)(?!\p{L})"#) {
            length = Int((Double(g[1]) ?? Double(Self.number(g[1]) ?? 0)) * (g[2].lowercased().hasPrefix("h") ? 60 : 1))
        }
    }

    private mutating func setEnd(_ start: Date) {
        if let n = length, n > 0 { end = start.addingTimeInterval(Double(n) * 60); return }
        guard let e = endHour else { return }
        let hours = e.exact || e.h > 12 || e.h == 0 ? [e.h] : [e.h % 12, e.h % 12 + 12]
        end = (0...1).flatMap { d in hours.compactMap { h in cal.date(byAdding: .day, value: d, to: start).flatMap { cal.date(bySettingHour: h, minute: e.m, second: 0, of: $0) } } }
            .filter { $0 > start && $0.timeIntervalSince(start) <= 16 * 3600 }.min()
    }

    // MARK: 이름 다듬기

    private func finish(_ start: Date, fallback: String = "") -> (title: String, start: Date)? {
        var t = s.replacingOccurrences(of: Self.mark, with: " ").split(whereSeparator: \.isWhitespace).joined(separator: " ")
        func cut(_ p: String) {
            let r = t.replacingOccurrences(of: p, with: "", options: [.regularExpression, .caseInsensitive]).trimmingCharacters(in: .whitespaces)
            if !r.isEmpty { t = r }
        }
        let edge = #"^[\s,.;:~–-]+|[\s,;:~–-]+$|(?<!\p{L})(?:at|@)$"#
        cut(edge)
        // 부탁하는 말: "회의 일정 추가해줘", "약속이 있어"
        cut(#"[\s.!?]+$"#)
        cut(#"(?:(?<=\p{L})[을를]|\s+일정(?:을|으로)?|\s+알림(?:을)?)?\s*(?:(?:추가|등록|저장|예약)\s*해\s*(?:줘|주세요|줄래)요?|(?:잡아|넣어|적어|알려)\s*(?:줘|주세요|줄래)요?)$"#)
        cut(#"(?:(?<=\p{L})(?:이|가))?\s+(?:있어요?|있음|있습니다|있다|있어서|예정|예정이야|예정입니다)$"#)
        cut(#"^(?:please\s+)?(?:remind\s+me\s+(?:to|about|of)|add|(?:schedule|create|set\s+up)\s+(?:an?|the|(?=(?:meeting|call)(?!\p{L})))|i(?:\s+have|['’]ve\s+got|['’]ve)(?:\s+(?:an?|the|to))?|there(?:\s+is|['’]s)(?:\s+an?)?)(?:\s+|(?<=\s))"#)
        cut(#"^(?:an?|the)\s+(?=\p{L})"#)
        cut(#"\s+(?:to|in|on)\s+my\s+calendar$|\s+please$"#)
        cut(edge)
        if t.range(of: #"[\p{L}\p{N}]"#, options: .regularExpression) == nil { t = fallback }
        return t.isEmpty ? nil : (t, start)
    }
}
