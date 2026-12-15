import Foundation

/// 일정을 적는 동안 캡슐로 보여 줄 제안. 빠진 것을 날짜 → 시각 → 이름 순서로, 쓰다 만 말은 이어서 완성함
struct AgendaSuggestion: Equatable, Identifiable {
    var label: String
    /// 입력란에 들어갈 글 (모든 언어에서 다시 읽을 수 있는 꼴)
    var insert: String
    /// 쓰다 만 마지막 말을 바꿈
    var replacesLast = false
    /// 적은 글 전체를 바꿈
    var replacesAll = false
    var id: String { label + "|" + insert }
}

struct AgendaSuggest {
    var now: Date
    var timeZone: TimeZone
    var lang: AppLang
    var h24: Bool
    var guessPM: Bool
    /// 전에 적었던 이름 (최근 것부터)
    var recent: [String]

    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = timeZone; return c }
    private var words: Bool { [.ko, .en].contains(lang) }   // 낱말로 쓴 날짜를 읽을 수 있는 언어

    func suggestions(for raw: String) -> [AgendaSuggestion] {
        var parser = AgendaParser(now: now, timeZone: timeZone, monthFirst: lang.monthFirst, guessPM: guessPM)
        let parts = parser.parts(raw)
        let tokens = raw.split(whereSeparator: \.isWhitespace).map(String.init)
        if let last = tokens.last, raw.last?.isWhitespace == false {
            let c = complete(last, before: tokens.dropLast().last, parts)
            if !c.isEmpty { return unique(c) }
        } else if let last = tokens.last, parts.clock == nil, let pm = Self.halfWords[last] {
            return hours(pm: pm).map { AgendaSuggestion(label: clock($0), insert: clock($0), replacesLast: true) }
        }
        let half = parts.clock == nil ? [] : otherHalf(raw)
        if parts.day == nil {
            // 이미 적은 시각이 오늘은 다 지났으면 "오늘"을 뺌
            let today = parts.clock == nil || read(raw + " " + L("오늘") + " x") != nil
            return unique(half + days().dropFirst(today ? 0 : 1))
        }
        if parts.clock == nil { return unique(times(on: parts.day!)) }
        return unique(half + (parts.named ? [] : names.map { AgendaSuggestion(label: $0, insert: $0) }))
    }

    // MARK: 오전/오후를 안 적은 시각

    private func read(_ raw: String) -> (title: String, start: Date, end: Date?, others: [Date])? {
        var p = AgendaParser(now: now, timeZone: timeZone, monthFirst: lang.monthFirst, guessPM: guessPM)
        return p.parse(raw).map { ($0.title, $0.start, p.end, p.others) }
    }

    /// "11:30 회의"가 내일 오전으로 읽혔어도 오늘 오후 11시 30분을 고를 수 있게. 다시 읽어 뜻이 같은 것만 냄
    private func otherHalf(_ raw: String) -> [AgendaSuggestion] {
        let named = read(raw)
        guard let r = named ?? read(raw + " x") else { return [] }
        return r.others.filter { $0 != r.start }.compactMap { t in
            let n = cal.dateComponents([.day], from: day(0), to: cal.startOfDay(for: t)).day ?? 0
            let word = n == 0 ? L("오늘") : n == 1 ? L("내일") : date(t)
            let label = (n < 2 ? word : short(t)) + " " + time(t)
            let end = r.end.map { t.addingTimeInterval($0.timeIntervalSince(r.start)) }
            let range = end.map { lang == .ko ? time(t) + "부터 " + time($0) + "까지" : time(t) + "-" + time($0) } ?? time(t)
            let text = word + " " + range + (named == nil ? "" : " " + r.title)
            guard let again = read(named == nil ? text + " x" : text), again.start == t, again.end == end, again.title == r.title else { return nil }
            return AgendaSuggestion(label: label, insert: text, replacesAll: true)
        }
    }
    private func time(_ t: Date) -> String { clock(cal.component(.hour, from: t), cal.component(.minute, from: t)) }

    private func unique(_ l: [AgendaSuggestion]) -> [AgendaSuggestion] {
        var seen = Set<String>()
        return l.filter { seen.insert($0.label).inserted }
    }

    // MARK: 날짜

    private func day(_ n: Int) -> Date { cal.date(byAdding: .day, value: n, to: cal.startOfDay(for: now))! }
    private func date(_ d: Date) -> String {
        let c = cal.dateComponents([.month, .day], from: d)
        if lang == .ko { return "\(c.month!)월 \(c.day!)일" }
        return lang.monthFirst ? "\(c.month!)/\(c.day!)" : "\(c.day!)/\(c.month!)"
    }
    private func short(_ d: Date) -> String { Agenda.shortDay(d, lang: lang, timeZone: timeZone) }
    private func dated(_ d: Date, last: Bool = false) -> AgendaSuggestion { AgendaSuggestion(label: short(d), insert: date(d), replacesLast: last) }

    private func days() -> [AgendaSuggestion] {
        [L("오늘"), L("내일")].map { AgendaSuggestion(label: $0, insert: $0) } + (2...6).map { dated(day($0)) }
    }

    // MARK: 시각

    private func clock(_ h: Int, _ m: Int = 0) -> String {
        let h12 = h % 12 == 0 ? 12 : h % 12
        if lang == .ko { return (h < 12 ? "오전 " : "오후 ") + "\(h12)시" + (m == 0 ? "" : " \(m)분") }
        if lang == .en && !h24 { return m == 0 ? "\(h12) \(h < 12 ? "AM" : "PM")" : String(format: "%d:%02d %@", h12, m, h < 12 ? "AM" : "PM") }
        return String(format: "%02d:%02d", h, m)
    }
    private func times(on d: Date) -> [AgendaSuggestion] {
        var list = [9, 10, 14, 15, 18, 19]
        if cal.isDate(d, inSameDayAs: now) {
            let h = cal.component(.hour, from: now) + 1
            list = h <= 23 ? Array(h...min(h + 5, 23)) : []
        }
        return list.map { AgendaSuggestion(label: clock($0), insert: clock($0)) }
    }
    private static let halfWords = ["오전": false, "오후": true, "아침": false, "저녁": true]
    private func hours(pm: Bool) -> [Int] { pm ? [13, 14, 15, 16, 18, 19] : [8, 9, 10, 11] }

    // MARK: 이름

    private var names: [String] {
        recent + [L("회의"), L("점심 약속"), L("저녁 약속"), L("병원"), L("운동"), L("통화")]
    }

    // MARK: 쓰다 만 말

    private func complete(_ w: String, before: String?, _ parts: AgendaParser.Parts) -> [AgendaSuggestion] {
        func s(_ t: String) -> AgendaSuggestion { AgendaSuggestion(label: t, insert: t, replacesLast: true) }
        var out: [AgendaSuggestion] = []
        if parts.clock == nil, let pm = Self.halfWords[w], ["오전", "오후"].contains(w) { return hours(pm: pm).map { s(clock($0)) } }
        if let n = Int(w), w.count <= 2 {
            if parts.clock == nil, (1...12).contains(n) {
                if let before, Self.halfWords[before] != nil { return [s("\(n)시"), s("\(n)시 30분")] }
                let pmFirst = n <= 6 || n == 12, am = n % 12, pm = n % 12 + 12
                out += (pmFirst ? [pm, am] : [am, pm]).map { s(clock($0)) }
            } else if parts.clock == nil, (13...23).contains(n) { out.append(s(String(format: "%02d:00", n))) }
            if parts.day == nil, (1...31).contains(n) {
                if let d = (0...62).lazy.map(day).first(where: { cal.component(.day, from: $0) == n }) { out.append(dated(d, last: true)) }
            }
            return out
        }
        if parts.day == nil, lang == .ko, w.hasSuffix("월"), let m = Int(w.dropLast()), (1...12).contains(m) {   // "12월" → 가까운 날들
            let inMonth = (1...366).lazy.map(day).filter { cal.component(.month, from: $0) == m }
            return inMonth.prefix(5).map { AgendaSuggestion(label: short($0), insert: date($0), replacesLast: true) }
        }
        let key = Self.jamo(w)
        func starts(_ t: String) -> Bool { let j = Self.jamo(t); return j.count > key.count && j.starts(with: key) }
        if parts.day == nil {
            var dayWords = [L("오늘"), L("내일")]
            if lang == .ko { dayWords += ["모레", "글피"] + Array("월화수목금토일").map { "\($0)요일" } + ["이번 주", "다음 주"] }
            if lang == .en { dayWords += ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday", "next week"] }
            out += dayWords.filter(starts).map(s)
        }
        if parts.clock == nil, words {
            out += (lang == .ko ? ["오전", "오후", "정오", "자정"] : ["noon", "midnight"]).filter(starts).map(s)
        }
        out += names.filter(starts).map(s)
        return out
    }

    /// 조합 중인 글자도 견줄 수 있게 낱자로 풂: "내이" → ㄴㅐㅇㅣ, "회으" 는 "회의" 의 앞부분
    static func jamo(_ t: String) -> [String] {
        let cho = Array("ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ"), jung = Array("ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ")
        let jong = [""] + Array("ㄱㄲㄳㄴㄵㄶㄷㄹㄺㄻㄼㄽㄾㄿㅀㅁㅂㅄㅅㅆㅇㅈㅊㅋㅌㅍㅎ").map(String.init)
        let split = ["ㅘ": "ㅗㅏ", "ㅙ": "ㅗㅐ", "ㅚ": "ㅗㅣ", "ㅝ": "ㅜㅓ", "ㅞ": "ㅜㅔ", "ㅟ": "ㅜㅣ", "ㅢ": "ㅡㅣ", "ㄳ": "ㄱㅅ", "ㄵ": "ㄴㅈ", "ㄶ": "ㄴㅎ", "ㄺ": "ㄹㄱ", "ㄻ": "ㄹㅁ",
                     "ㄼ": "ㄹㅂ", "ㄽ": "ㄹㅅ", "ㄾ": "ㄹㅌ", "ㄿ": "ㄹㅍ", "ㅀ": "ㄹㅎ", "ㅄ": "ㅂㅅ"]
        return t.lowercased().precomposedStringWithCanonicalMapping.unicodeScalars.flatMap { u -> [String] in
            var l = [String(u)]
            if (0xAC00...0xD7A3).contains(u.value) {
                let i = Int(u.value) - 0xAC00
                l = [String(cho[i / 588]), String(jung[i % 588 / 28]), jong[i % 28]].filter { !$0.isEmpty }
            }
            return l.flatMap { (split[$0] ?? $0).map(String.init) }
        }
    }
}

extension AgendaParser {
    /// 적은 글에 무엇이 들어 있는지
    struct Parts {
        var day: Date?
        var clock: Int?
        var named: Bool
    }
}
