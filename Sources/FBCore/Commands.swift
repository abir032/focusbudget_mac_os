import Foundation

// What people type to the character (spec CH15). Text goes in, commands come out. Nothing is stored, logged or sent.

public enum Command: Equatable, Sendable {
    case block(BlockTemplate, minutes: Int)
    case stop
    /// Without minutes: until "resume".
    case pause(Int?)
    case resume
    case left
    case next
    case task(String)
    case more(Int)
    case hide
    case open(String)
    /// Where it should be and what it should do there.
    case go(CrewWish)
    /// Stops moving around.
    case stay
}

public struct CommandFacts: Sendable {
    /// Presets and the user's own blocks.
    public var blocks: [BlockTemplate]
    public var running: Bool
    public var paused: Bool
    /// There is a character that can be told where to go.
    public var companion: Bool
    public init(blocks: [BlockTemplate], running: Bool, paused: Bool, companion: Bool = false) { self.blocks = blocks; self.running = running; self.paused = paused; self.companion = companion }
}

extension BlockTemplate {
    /// Can be asked for by name, but have no tile under "Start a block".
    public static let focus = BlockTemplate(id: "focus", name: "Focus", symbol: "scope", defaultMin: 25, category: .productive)
    public static let prayer = BlockTemplate(id: "prayer", name: "Prayer", symbol: "moon.stars", defaultMin: 15)
}

public enum CommandParser {
    public static let example = "I don’t know that one yet. Try “gym for 2 hours”."
    public static let longest = 720
    /// Screens that "open" knows, by the name the app uses for them.
    static let screens: [(name: String, words: String)] = [
        ("today", "today|dashboard|timeline"), ("plan", "plan"), ("week", "week|stats|report"), ("month", "month"),
        ("apps", "apps|sites|websites"), ("blocks", "blocks"), ("journey", "journey|shop|map"), ("settings", "settings|preferences")]
    private static let synonyms: [(id: String, words: String)] = [
        ("gym", "gym|work ?out|train(ing)?|exercise"), ("lunch", "lunch|eat(ing)?|dinner|breakfast"), ("prayer", "pray(er|ing)?|namaz|salah|salat"),
        ("walk", "walk(ing)?"), ("meeting", "meeting"), ("call", "call|phone"), ("reading", "read(ing)?"), ("study", "study(ing)?|learn(ing)?"),
        ("break", "break|rest|coffee|tea"), ("focus", "focus|work(ing)?|writ(e|ing)|deep work")]

    /// Shown before anything is typed.
    public static func suggestions(_ f: CommandFacts) -> [Command] {
        let pause: Command = f.paused ? .resume : .pause(nil)
        if f.running { return [.stop, .left, .next, pause, .hide] }
        return [.block(.focus, minutes: 25)] + f.blocks.filter { $0.id == "gym" }.map { .block($0, minutes: $0.defaultMin) } + [.left, f.companion && !f.paused ? .go(.work) : pause, .hide]
    }

    /// Everything the text can mean, the best first. Empty when it means nothing: there is never a guess.
    public static func parse(_ text: String, _ f: CommandFacts) -> [Command] {
        let raw = text.trimmingCharacters(in: .whitespacesAndNewlines), s = raw.lowercased().replacingOccurrences(of: "’", with: "'")
        guard !s.isEmpty else { return suggestions(f) }
        guard s != "add" else { return [] }
        let m = minutes(s)
        if let t = task(raw) { return [.task(t)] }
        if has(s, "more|extra|extend") || starts(s, "add") { return [.more(m ?? 10)] }
        // A block of the user's own comes before every built-in word.
        if let own = f.blocks.filter({ has(s, NSRegularExpression.escapedPattern(for: $0.name.lowercased())) }).max(by: { $0.name.count < $1.name.count }), !BlockTemplate.presets.contains(where: { $0.id == own.id }) {
            return [.block(own, minutes: length(m, own))]
        }
        // Half of "work next to me" must not start a focus block.
        if f.companion, s.count > 5, "work next to me".hasPrefix(s) { return [.go(.work)] }
        var out: [Command] = []
        func add(_ c: Command) { if !out.contains(c) { out.append(c) } }
        if starts(s, "stop|end|done|finish(ed)?|cancel") { add(.stop) }
        if starts(s, "resume|continue|unpause") { add(.resume) } else if starts(s, "pause") { add(f.paused ? .resume : .pause(m)) }
        if has(s, "left|budget|remain(s|ing)?|how (much|many)") { add(.left) }
        if has(s, "next(?! to )|what now|calendar") { add(.next) }
        if starts(s, "hide|go away|leave|quiet|shh+") { add(.hide) }
        let opened = s.replacingOccurrences(of: #"^(open|show)( me)?( the| my)?\s+"#, with: "", options: .regularExpression)
        if f.companion, m == nil {
            if starts(s, "stay|don't move|keep still|stand still") { add(.stay) }
            if starts(s, "sit") { add(.go(.sit)) }
            if has(s, "laptop|(work|type|study) (too|next to me|with me|beside me)") { add(.go(.work)) }
            if starts(s, "come") { add(.go(.come)) }
            if has(s, "somewhere|jump") || starts(s, "move") { add(.go(.elsewhere)) }
        }
        for p in screens where opened != s ? has(opened, p.words) : s.range(of: "^(\(p.words))$", options: .regularExpression) != nil { add(.open(p.name)) }
        guard out.isEmpty else { return out }
        let known = f.blocks + [.focus, .prayer]
        for p in synonyms where has(s, p.words) { if let t = known.first(where: { $0.id == p.id }) { return [.block(t, minutes: length(m, t))] } }
        // Still typing.
        guard s.count > 1, s.allSatisfy({ $0.isLetter || $0 == " " }) else { return [] }
        let simple: [(String, Command)] = [("stop", .stop), ("pause", f.paused ? .resume : .pause(nil)), ("resume", .resume), ("how much is left", .left), ("what's next", .next), ("whats next", .next), ("hide", .hide)]
        for (word, c) in simple where word.hasPrefix(s) { add(c) }
        if f.companion { for (word, c) in [("sit", Command.go(.sit)), ("come here", .go(.come)), ("go somewhere else", .go(.elsewhere)), ("stay there", .stay)] where word.hasPrefix(s) { add(c) } }
        for t in known where t.name.lowercased().hasPrefix(s) { add(.block(t, minutes: t.defaultMin)) }
        for p in screens where "open \(p.name)".hasPrefix(s) || p.name.hasPrefix(s) { add(.open(p.name)) }
        return Array(out.prefix(5))
    }

    private static func length(_ m: Int?, _ t: BlockTemplate) -> Int { m ?? max(1, t.defaultMin) }

    private static func task(_ raw: String) -> String? {
        guard let r = raw.range(of: #"^(add|task|to-?do|remind me to|remember to)\s+"#, options: [.regularExpression, .caseInsensitive]) else { return nil }
        let rest = String(raw[r.upperBound...]).replacingOccurrences(of: #"\s+to (my|today['’]s) list$"#, with: "", options: [.regularExpression, .caseInsensitive])
        // "add 10 minutes" is about the budget. "add" alone is not finished yet.
        if rest.range(of: #"^\d+(\.\d+)?\s*(m|min|mins|minutes?|h|hrs?|hours?)?(\s+more.*)?$"#, options: [.regularExpression, .caseInsensitive]) != nil { return nil }
        return rest.isEmpty ? nil : rest
    }

    /// "2 hours", "1h 30m", "1.5h", "half an hour", "25". Nil when there is no length or an impossible one.
    public static func minutes(_ s: String) -> Int? {
        func number(_ pattern: String) -> Double? {
            guard let re = try? NSRegularExpression(pattern: pattern), let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)), let r = Range(m.range(at: 1), in: s) else { return nil }
            return Double(s[r].replacingOccurrences(of: ",", with: "."))
        }
        var total = 0.0
        if has(s, "half an hour|half hour") { total = 30 } else {
            total = (number(#"(\d+(?:[.,]\d+)?)\s*(?:h|hrs?|hours?)(?![a-z])"#) ?? (has(s, "an hour|one hour") ? 1 : 0)) * 60
            if has(s, "and a half") { total += 30 }
            total += number(#"(\d+(?:[.,]\d+)?)\s*(?:m|mins?|minutes?)(?![a-z])"#) ?? 0
        }
        if total == 0 { total = number(#"(?<![\d.,])(\d{1,3})(?![\d.,])"#) ?? 0 }
        return total >= 1 && total <= Double(longest) ? Int(total.rounded()) : nil
    }

    private static func has(_ s: String, _ words: String) -> Bool { s.range(of: "(?<![\\p{L}\\d])(\(words))(?![\\p{L}\\d])", options: .regularExpression) != nil }
    private static func starts(_ s: String, _ words: String) -> Bool { s.range(of: "^(please )?(\(words))(?![\\p{L}\\d])", options: .regularExpression) != nil }
}
