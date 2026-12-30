import Foundation
import FBCore

/// Persistence for everything the app keeps. Local SQLite, single writer (architecture section 7).
///
/// Event and reminder titles are never written here: the plan tables hold identifiers, matched rules and seconds only.
public final class Store: @unchecked Sendable {
    private let db: SQLiteDB
    private let lock = NSLock()
    public let url: URL

    public init(url: URL) throws {
        self.url = url
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        db = try SQLiteDB(path: url.path)
        try migrate()
    }

    public static func inMemory() throws -> Store {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("fb-\(UUID().uuidString)")
        return try Store(url: dir.appendingPathComponent("test.sqlite"))
    }

    public static func defaultURL(folder: String = "FocusBudget", file: String = "focusbudget.sqlite") -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent(folder).appendingPathComponent(file)
    }

    private func sync<T>(_ body: () throws -> T) rethrows -> T {
        lock.lock(); defer { lock.unlock() }
        return try body()
    }

    // MARK: Migrations

    private func migrate() throws {
        try db.exec("""
        CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT);
        CREATE TABLE IF NOT EXISTS activity (
          id INTEGER PRIMARY KEY, start_utc INTEGER NOT NULL, end_utc INTEGER NOT NULL,
          bundle_id TEXT NOT NULL, host TEXT, category TEXT NOT NULL,
          idle_excluded INTEGER NOT NULL DEFAULT 0, block_id INTEGER,
          flagged_mac_used INTEGER NOT NULL DEFAULT 0, block_name TEXT
        );
        CREATE INDEX IF NOT EXISTS activity_start ON activity(start_utc);
        CREATE TABLE IF NOT EXISTS daily_summary (
          day_key TEXT PRIMARY KEY, productive_sec INTEGER, distracting_sec INTEGER, neutral_sec INTEGER,
          offline_sec INTEGER, budget_min INTEGER, distracting_in_scope_sec INTEGER, focus_score INTEGER,
          longest_focus_sec INTEGER, context_switches INTEGER, top_items_json TEXT, stretches45 INTEGER DEFAULT 0
        );
        CREATE TABLE IF NOT EXISTS rule (
          id INTEGER PRIMARY KEY, kind TEXT NOT NULL, pattern TEXT NOT NULL, category TEXT NOT NULL, applies_to TEXT,
          UNIQUE(kind, pattern)
        );
        CREATE TABLE IF NOT EXISTS block_instance (
          id INTEGER PRIMARY KEY, template_id TEXT, name TEXT, symbol TEXT, category TEXT, rewarded INTEGER DEFAULT 0,
          start_utc INTEGER, end_utc INTEGER, planned_min INTEGER, source TEXT
        );
        CREATE TABLE IF NOT EXISTS settings (key TEXT PRIMARY KEY, value TEXT);
        CREATE TABLE IF NOT EXISTS ledger_entry (
          id INTEGER PRIMARY KEY, created_utc INTEGER, day_key TEXT NOT NULL, kind TEXT NOT NULL,
          ref_id TEXT NOT NULL, coins INTEGER NOT NULL, UNIQUE (day_key, kind, ref_id)
        );
        CREATE TABLE IF NOT EXISTS journey_day (day_key TEXT PRIMARY KEY, hours REAL NOT NULL);
        CREATE TABLE IF NOT EXISTS inventory (item_id TEXT PRIMARY KEY, acquired_utc INTEGER, equipped_slot TEXT);
        CREATE TABLE IF NOT EXISTS badge (id TEXT PRIMARY KEY, unlocked_utc INTEGER);
        CREATE TABLE IF NOT EXISTS calendar_rule (id TEXT PRIMARY KEY, keyword TEXT NOT NULL, block_template_id TEXT);
        CREATE TABLE IF NOT EXISTS focus_window (
          day_key TEXT, start_utc INTEGER, end_utc INTEGER, state TEXT NOT NULL,
          productive_sec_inside INTEGER NOT NULL DEFAULT 0, PRIMARY KEY (day_key, start_utc)
        );
        CREATE TABLE IF NOT EXISTS plan_item (
          day_key TEXT, reminder_id TEXT, position INTEGER, focus_sec INTEGER DEFAULT 0, state TEXT NOT NULL,
          PRIMARY KEY (day_key, reminder_id)
        );
        CREATE TABLE IF NOT EXISTS delivery_log (
          day_key TEXT NOT NULL, topic TEXT NOT NULL, event TEXT NOT NULL, count INTEGER NOT NULL DEFAULT 0,
          PRIMARY KEY (day_key, topic, event)
        );
        CREATE TABLE IF NOT EXISTS chest (id INTEGER PRIMARY KEY, source TEXT, created_utc INTEGER, tier TEXT, opened_utc INTEGER, item_id TEXT, UNIQUE(source));
        """)
    }

    // MARK: Key-value

    public func setValue<T: Encodable>(_ value: T, for key: String, table: String = "settings") throws {
        let data = try JSONEncoder.fb.encode(value)
        let text = String(decoding: data, as: UTF8.self)
        try sync { _ = try db.run("INSERT INTO \(table)(key, value) VALUES(?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value", [.text(key), .text(text)]) }
    }

    public func value<T: Decodable>(_ type: T.Type, for key: String, table: String = "settings") -> T? {
        rawValue(for: key, table: table).flatMap { try? JSONDecoder.fb.decode(T.self, from: $0) }
    }

    private func rawValue(for key: String, table: String = "settings") -> Data? {
        let text: String? = try? sync { try db.query("SELECT value FROM \(table) WHERE key = ?", [.text(key)]) { $0.text(0) }.first ?? nil }
        return text?.data(using: .utf8)
    }

    public func loadSettings() -> AppSettings { rawValue(for: "app").map(AppSettings.reading) ?? AppSettings() }
    public func saveSettings(_ s: AppSettings) { try? setValue(s, for: "app") }

    // MARK: Messages delivered

    /// Counts of messages sent, answered and ignored. No text, positions or times. Kept for 14 days.
    public func countDelivery(dayKey: String, topic: String, event: String) {
        try? sync {
            _ = try db.run("INSERT INTO delivery_log(day_key, topic, event, count) VALUES(?, ?, ?, 1) ON CONFLICT(day_key, topic, event) DO UPDATE SET count = count + 1",
                           [.text(dayKey), .text(topic), .text(event)])
            _ = try db.run("DELETE FROM delivery_log WHERE day_key NOT IN (SELECT DISTINCT day_key FROM delivery_log ORDER BY day_key DESC LIMIT 14)", [])
        }
    }

    // MARK: Activities

    public func append(_ slices: [TimeSlice]) throws {
        guard !slices.isEmpty else { return }
        try sync {
            try db.transaction {
                for s in slices {
                    try db.run("""
                    INSERT INTO activity(start_utc, end_utc, bundle_id, host, category, flagged_mac_used, block_name)
                    VALUES(?,?,?,?,?,?,?)
                    """, [.int(Int64(s.start.timeIntervalSince1970)), .int(Int64(s.end.timeIntervalSince1970)),
                          .text(s.bundleID), .opt(s.host), .text(s.category.rawValue),
                          .int(s.flaggedMacUsed ? 1 : 0), .opt(s.blockName)])
                }
            }
        }
    }

    public func slices(from: Date, to: Date) -> [TimeSlice] {
        let rows: [TimeSlice] = (try? sync {
            try db.query("""
            SELECT start_utc, end_utc, bundle_id, host, category, flagged_mac_used, block_name FROM activity
            WHERE end_utc > ? AND start_utc < ? ORDER BY start_utc
            """, [.int(Int64(from.timeIntervalSince1970)), .int(Int64(to.timeIntervalSince1970))]) { r in
                TimeSlice(start: Date(timeIntervalSince1970: Double(r.int(0))), end: Date(timeIntervalSince1970: Double(r.int(1))),
                          bundleID: r.text(2) ?? "", host: r.text(3), category: ActivityCategory(rawValue: r.text(4) ?? "") ?? .neutral,
                          flaggedMacUsed: r.int(5) != 0, blockName: r.text(6))
            }
        }) ?? []
        // Clip to the requested range so day totals stay exact for spans on a boundary.
        return rows.map { s in var c = s; c.start = max(c.start, from); c.end = min(c.end, to); return c }.filter { $0.duration > 0 }
    }

    public func deleteActivities(before date: Date) throws {
        try sync { _ = try db.run("DELETE FROM activity WHERE end_utc < ?", [.int(Int64(date.timeIntervalSince1970))]) }
    }

    public func deleteActivities(from: Date, to: Date) throws {
        try sync { _ = try db.run("DELETE FROM activity WHERE start_utc >= ? AND end_utc <= ?",
                                  [.int(Int64(from.timeIntervalSince1970)), .int(Int64(to.timeIntervalSince1970))]) }
    }

    public func deleteActivities(itemKey: String) throws {
        try sync { _ = try db.run("DELETE FROM activity WHERE bundle_id = ? OR host = ?", [.text(itemKey), .text(itemKey)]) }
    }

    /// Delete data (D4). Coins, items and badges are not touched.
    public func deleteAllActivity() throws {
        try sync {
            try db.transaction {
                try db.run("DELETE FROM activity")
                try db.run("DELETE FROM daily_summary")
                try db.run("DELETE FROM block_instance")
                try db.run("DELETE FROM focus_window")
                try db.run("DELETE FROM plan_item")
                try db.run("DELETE FROM delivery_log")
            }
        }
    }

    public func rewriteCategories(itemKey: String, to category: ActivityCategory, from: Date) throws {
        try sync {
            _ = try db.run("UPDATE activity SET category = ? WHERE (host = ? OR (host IS NULL AND bundle_id = ?)) AND start_utc >= ? AND flagged_mac_used = 0",
                           [.text(category.rawValue), .text(itemKey), .text(itemKey), .int(Int64(from.timeIntervalSince1970))])
        }
    }

    public func firstActivityDate() -> Date? {
        let v: Int64? = (try? sync { try db.query("SELECT MIN(start_utc) FROM activity") { $0.isNull(0) ? nil : $0.int(0) }.first ?? nil }) ?? nil
        return v.map { Date(timeIntervalSince1970: Double($0)) }
    }

    // MARK: Daily summaries (kept forever)

    public func upsert(_ s: DaySummary) throws {
        let json = (try? JSONEncoder.fb.encode(s.topItems)).map { String(decoding: $0, as: UTF8.self) } ?? "[]"
        try sync {
            _ = try db.run("""
            INSERT INTO daily_summary(day_key, productive_sec, distracting_sec, neutral_sec, offline_sec, budget_min,
              distracting_in_scope_sec, focus_score, longest_focus_sec, context_switches, top_items_json, stretches45)
            VALUES(?,?,?,?,?,?,?,?,?,?,?,?)
            ON CONFLICT(day_key) DO UPDATE SET productive_sec=excluded.productive_sec, distracting_sec=excluded.distracting_sec,
              neutral_sec=excluded.neutral_sec, offline_sec=excluded.offline_sec, budget_min=excluded.budget_min,
              distracting_in_scope_sec=excluded.distracting_in_scope_sec, focus_score=excluded.focus_score,
              longest_focus_sec=excluded.longest_focus_sec, context_switches=excluded.context_switches,
              top_items_json=excluded.top_items_json, stretches45=excluded.stretches45
            """, [.text(s.dayKey), .int(Int64(s.productive)), .int(Int64(s.distracting)), .int(Int64(s.neutral)),
                  .int(Int64(s.offline)), .int(Int64(s.budgetMin)), .int(Int64(s.distractingInScope)),
                  s.focusScore.map { .int(Int64($0)) } ?? .null, .int(Int64(s.longestFocus)),
                  .int(Int64(s.contextSwitches)), .text(json), .int(Int64(s.focusStretches45))])
        }
    }

    public func summaries(keys: [String]) -> [String: DaySummary] {
        guard !keys.isEmpty else { return [:] }
        let placeholders = keys.map { _ in "?" }.joined(separator: ",")
        let rows: [DaySummary] = (try? sync {
            try db.query("""
            SELECT day_key, productive_sec, distracting_sec, neutral_sec, offline_sec, budget_min, distracting_in_scope_sec,
              focus_score, longest_focus_sec, context_switches, top_items_json, stretches45
            FROM daily_summary WHERE day_key IN (\(placeholders))
            """, keys.map { .text($0) }) { r in
                var s = DaySummary(dayKey: r.text(0) ?? "")
                s.productive = Double(r.int(1)); s.distracting = Double(r.int(2)); s.neutral = Double(r.int(3))
                s.offline = Double(r.int(4)); s.budgetMin = Int(r.int(5)); s.distractingInScope = Double(r.int(6))
                s.focusScore = r.isNull(7) ? nil : Int(r.int(7)); s.longestFocus = Double(r.int(8))
                s.contextSwitches = Int(r.int(9))
                if let j = r.text(10), let d = j.data(using: .utf8), let items = try? JSONDecoder.fb.decode([TopItem].self, from: d) { s.topItems = items }
                s.focusStretches45 = Int(r.int(11))
                return s
            }
        }) ?? []
        return Dictionary(uniqueKeysWithValues: rows.map { ($0.dayKey, $0) })
    }

    public func allSummaries() -> [DaySummary] {
        let keys: [String] = (try? sync { try db.query("SELECT day_key FROM daily_summary ORDER BY day_key") { $0.text(0) ?? "" } }) ?? []
        return summaries(keys: keys).values.sorted { $0.dayKey < $1.dayKey }
    }

    // MARK: Rules

    public func rules() -> [ClassificationRule] {
        (try? sync {
            try db.query("SELECT kind, pattern, category FROM rule ORDER BY id") { r in
                ClassificationRule(kind: ClassificationRule.Kind(rawValue: r.text(0) ?? "app") ?? .app, pattern: r.text(1) ?? "",
                                   category: ActivityCategory(rawValue: r.text(2) ?? "") ?? .neutral)
            }
        }) ?? []
    }

    public func setRule(_ rule: ClassificationRule) throws {
        try sync {
            _ = try db.run("INSERT INTO rule(kind, pattern, category) VALUES(?,?,?) ON CONFLICT(kind, pattern) DO UPDATE SET category = excluded.category",
                           [.text(rule.kind.rawValue), .text(rule.pattern), .text(rule.category.rawValue)])
        }
    }

    public func deleteRule(kind: ClassificationRule.Kind, pattern: String) throws {
        try sync { _ = try db.run("DELETE FROM rule WHERE kind = ? AND pattern = ?", [.text(kind.rawValue), .text(pattern)]) }
    }

    // MARK: Blocks

    public func insert(_ b: BlockInstance) throws -> Int64 {
        try sync {
            _ = try db.run("""
            INSERT INTO block_instance(template_id, name, symbol, category, rewarded, start_utc, end_utc, planned_min, source)
            VALUES(?,?,?,?,?,?,?,?,?)
            """, [.opt(b.templateID), .text(b.name), .text(b.symbol), .text(b.category.rawValue), .int(b.rewarded ? 1 : 0),
                  .int(Int64(b.start.timeIntervalSince1970)), b.end.map { .int(Int64($0.timeIntervalSince1970)) } ?? .null,
                  .opt(b.plannedMin.map { Int64($0) }), .text(b.source)])
            return db.lastInsertID
        }
    }

    public func update(_ b: BlockInstance) throws {
        try sync {
            _ = try db.run("UPDATE block_instance SET end_utc = ?, planned_min = ? WHERE id = ?",
                           [b.end.map { .int(Int64($0.timeIntervalSince1970)) } ?? .null, .opt(b.plannedMin.map { Int64($0) }), .int(b.id)])
        }
    }

    /// Removes a block and the time that was filled in for it. What was used on the Mac stays.
    public func deleteBlock(_ b: BlockInstance) throws {
        try sync {
            try db.transaction {
                _ = try db.run("DELETE FROM block_instance WHERE id = ?", [.int(b.id)])
                _ = try db.run("DELETE FROM activity WHERE bundle_id = 'fb.block' AND start_utc >= ?", [.int(Int64(b.start.timeIntervalSince1970))])
            }
        }
    }

    public func blocks(from: Date, to: Date) -> [BlockInstance] {
        (try? sync {
            try db.query("""
            SELECT id, template_id, name, symbol, category, rewarded, start_utc, end_utc, planned_min, source FROM block_instance
            WHERE start_utc < ? AND (end_utc IS NULL OR end_utc > ?) ORDER BY start_utc
            """, [.int(Int64(to.timeIntervalSince1970)), .int(Int64(from.timeIntervalSince1970))]) { r in
                BlockInstance(id: r.int(0), templateID: r.text(1), name: r.text(2) ?? "", symbol: r.text(3) ?? "circle",
                              category: ActivityCategory(rawValue: r.text(4) ?? "") ?? .offline, rewarded: r.int(5) != 0,
                              start: Date(timeIntervalSince1970: Double(r.int(6))),
                              end: r.isNull(7) ? nil : Date(timeIntervalSince1970: Double(r.int(7))),
                              plannedMin: r.isNull(8) ? nil : Int(r.int(8)), source: r.text(9) ?? "manual")
            }
        }) ?? []
    }

    // MARK: Ledger and rewards

    /// Insert-or-ignore on (day, kind, ref): recalculating never pays twice.
    @discardableResult
    public func addLedger(_ drafts: [LedgerDraft], now: Date) throws -> Int {
        var inserted = 0
        try sync {
            try db.transaction {
                for d in drafts {
                    inserted += try db.run("INSERT OR IGNORE INTO ledger_entry(created_utc, day_key, kind, ref_id, coins) VALUES(?,?,?,?,?)",
                                           [.int(Int64(now.timeIntervalSince1970)), .text(d.dayKey), .text(d.kind.rawValue), .text(d.ref), .int(Int64(d.coins))])
                }
            }
        }
        return inserted
    }

    public func earnedCoins(dayKey: String) -> Int {
        let v: Int64? = (try? sync {
            try db.query("SELECT COALESCE(SUM(coins),0) FROM ledger_entry WHERE day_key = ? AND coins > 0 AND kind NOT IN ('chest','purchase')", [.text(dayKey)]) { $0.int(0) }.first
        }) ?? nil
        return Int(v ?? 0)
    }

    public func walletCoins() -> Int {
        let v: Int64? = (try? sync { try db.query("SELECT COALESCE(SUM(coins),0) FROM ledger_entry") { $0.int(0) }.first }) ?? nil
        return Int(v ?? 0)
    }

    public struct LedgerRow: Identifiable, Hashable, Sendable {
        public var id: Int64
        public var created: Date
        public var dayKey: String
        public var kind: LedgerKind
        public var ref: String
        public var coins: Int
    }

    public func ledger(limit: Int = 200) -> [LedgerRow] {
        (try? sync {
            try db.query("SELECT id, created_utc, day_key, kind, ref_id, coins FROM ledger_entry ORDER BY id DESC LIMIT ?", [.int(Int64(limit))]) { r in
                LedgerRow(id: r.int(0), created: Date(timeIntervalSince1970: Double(r.int(1))), dayKey: r.text(2) ?? "",
                          kind: LedgerKind(rawValue: r.text(3) ?? "") ?? .focus, ref: r.text(4) ?? "", coins: Int(r.int(5)))
            }
        }) ?? []
    }

    public func recordJourney(dayKey: String, hours: Double) throws {
        try sync {
            _ = try db.run("INSERT INTO journey_day(day_key, hours) VALUES(?,?) ON CONFLICT(day_key) DO UPDATE SET hours = MAX(hours, excluded.hours)",
                           [.text(dayKey), .double(hours)])
        }
    }

    public func journeyHours() -> Double {
        let v: Double? = (try? sync { try db.query("SELECT COALESCE(SUM(hours),0) FROM journey_day") { $0.double(0) }.first }) ?? nil
        return v ?? 0
    }

    public func inventory() -> [String: String?] {
        let rows: [(String, String?)] = (try? sync { try db.query("SELECT item_id, equipped_slot FROM inventory") { ($0.text(0) ?? "", $0.text(1)) } }) ?? []
        return Dictionary(uniqueKeysWithValues: rows)
    }

    public func addItem(_ id: String, now: Date) throws {
        try sync { _ = try db.run("INSERT OR IGNORE INTO inventory(item_id, acquired_utc) VALUES(?,?)", [.text(id), .int(Int64(now.timeIntervalSince1970))]) }
    }

    public func equip(_ id: String, slot: String) throws {
        try sync {
            try db.transaction {
                try db.run("UPDATE inventory SET equipped_slot = NULL WHERE equipped_slot = ?", [.text(slot)])
                try db.run("UPDATE inventory SET equipped_slot = ? WHERE item_id = ?", [.text(slot), .text(id)])
            }
        }
    }

    public func unequip(_ id: String) throws {
        try sync { _ = try db.run("UPDATE inventory SET equipped_slot = NULL WHERE item_id = ?", [.text(id)]) }
    }

    public func unlockBadges(_ ids: [String], now: Date) throws {
        try sync {
            try db.transaction {
                for id in ids { try db.run("INSERT OR IGNORE INTO badge(id, unlocked_utc) VALUES(?,?)", [.text(id), .int(Int64(now.timeIntervalSince1970))]) }
            }
        }
    }

    public func badges() -> [String: Date] {
        let rows: [(String, Date)] = (try? sync { try db.query("SELECT id, unlocked_utc FROM badge") { ($0.text(0) ?? "", Date(timeIntervalSince1970: Double($0.int(1)))) } }) ?? []
        return Dictionary(uniqueKeysWithValues: rows)
    }

    /// Resets the playful layer only (a separate action from deleting activity history).
    public func resetPlayfulLayer() throws {
        try sync {
            try db.transaction {
                for t in ["ledger_entry", "journey_day", "inventory", "badge", "chest"] { try db.run("DELETE FROM \(t)") }
                try db.run("DELETE FROM meta WHERE key IN ('streak','quests')")
            }
        }
    }

    public struct ChestRow: Identifiable, Sendable, Hashable {
        public var id: Int64
        public var source: String
        public var tier: ChestTier
        public var opened: Date?
        public var itemID: String?
    }

    public func ensureChest(source: String, tier: ChestTier, now: Date) throws {
        try sync { _ = try db.run("INSERT OR IGNORE INTO chest(source, created_utc, tier) VALUES(?,?,?)", [.text(source), .int(Int64(now.timeIntervalSince1970)), .text(tier.rawValue)]) }
    }

    public func chests() -> [ChestRow] {
        (try? sync {
            try db.query("SELECT id, source, tier, opened_utc, item_id FROM chest ORDER BY id") { r in
                ChestRow(id: r.int(0), source: r.text(1) ?? "", tier: ChestTier(rawValue: r.text(2) ?? "small") ?? .small,
                         opened: r.isNull(3) ? nil : Date(timeIntervalSince1970: Double(r.int(3))), itemID: r.text(4))
            }
        }) ?? []
    }

    public func openChest(id: Int64, item: String, now: Date) throws {
        try sync { _ = try db.run("UPDATE chest SET opened_utc = ?, item_id = ? WHERE id = ?", [.int(Int64(now.timeIntervalSince1970)), .text(item), .int(id)]) }
    }

    // MARK: Calendar rules and plan (identifiers only)

    public func calendarRules() -> [CalendarRule] {
        (try? sync { try db.query("SELECT id, keyword, block_template_id FROM calendar_rule ORDER BY rowid") { CalendarRule(id: $0.text(0) ?? "", keyword: $0.text(1) ?? "", templateID: $0.text(2) ?? "") } }) ?? []
    }

    public func saveCalendarRules(_ rules: [CalendarRule]) throws {
        try sync {
            try db.transaction {
                try db.run("DELETE FROM calendar_rule")
                for r in rules { try db.run("INSERT INTO calendar_rule(id, keyword, block_template_id) VALUES(?,?,?)", [.text(r.id), .text(r.keyword), .text(r.templateID)]) }
            }
        }
    }

    public func focusWindows(dayKey: String) -> [FocusWindow] {
        (try? sync {
            try db.query("SELECT start_utc, end_utc, state FROM focus_window WHERE day_key = ? ORDER BY start_utc", [.text(dayKey)]) { r in
                FocusWindow(start: Date(timeIntervalSince1970: Double(r.int(0))), end: Date(timeIntervalSince1970: Double(r.int(1))),
                            state: FocusWindow.State(rawValue: r.text(2) ?? "") ?? .suggested)
            }
        }) ?? []
    }

    public func replaceFocusWindows(dayKey: String, windows: [FocusWindow]) throws {
        try sync {
            try db.transaction {
                try db.run("DELETE FROM focus_window WHERE day_key = ?", [.text(dayKey)])
                for w in windows where w.state != .suggested {
                    try db.run("INSERT INTO focus_window(day_key, start_utc, end_utc, state) VALUES(?,?,?,?)",
                               [.text(dayKey), .int(Int64(w.start.timeIntervalSince1970)), .int(Int64(w.end.timeIntervalSince1970)), .text(w.state.rawValue)])
                }
            }
        }
    }

    public struct PlanItemRow: Identifiable, Hashable, Sendable {
        public var reminderID: String
        public var position: Int
        public var focusSec: Int
        public var state: String
        public var id: String { reminderID }
        public init(reminderID: String, position: Int, focusSec: Int, state: String) {
            self.reminderID = reminderID; self.position = position; self.focusSec = focusSec; self.state = state
        }
    }

    public func planItems(dayKey: String) -> [PlanItemRow] {
        (try? sync {
            try db.query("SELECT reminder_id, position, focus_sec, state FROM plan_item WHERE day_key = ? ORDER BY position", [.text(dayKey)]) { r in
                PlanItemRow(reminderID: r.text(0) ?? "", position: Int(r.int(1)), focusSec: Int(r.int(2)), state: r.text(3) ?? "open")
            }
        }) ?? []
    }

    public func savePlanItems(dayKey: String, items: [PlanItemRow]) throws {
        try sync {
            try db.transaction {
                try db.run("DELETE FROM plan_item WHERE day_key = ?", [.text(dayKey)])
                for i in items {
                    try db.run("INSERT INTO plan_item(day_key, reminder_id, position, focus_sec, state) VALUES(?,?,?,?,?)",
                               [.text(dayKey), .text(i.reminderID), .int(Int64(i.position)), .int(Int64(i.focusSec)), .text(i.state)])
                }
            }
        }
    }

    public func addFocusSeconds(dayKey: String, reminderID: String, seconds: Int) throws {
        try sync { _ = try db.run("UPDATE plan_item SET focus_sec = focus_sec + ? WHERE day_key = ? AND reminder_id = ?", [.int(Int64(seconds)), .text(dayKey), .text(reminderID)]) }
    }

    public func recentPlanItems(since dayKey: String) -> [(dayKey: String, reminderID: String, focusSec: Int)] {
        (try? sync {
            try db.query("SELECT day_key, reminder_id, focus_sec FROM plan_item WHERE day_key >= ? AND focus_sec > 0", [.text(dayKey)]) { ($0.text(0) ?? "", $0.text(1) ?? "", Int($0.int(2))) }
        }) ?? []
    }

    // MARK: Export (S11)

    /// `days` are day keys, or nil for everything.
    public func exportDailyCSV(days: ClosedRange<String>? = nil) -> String {
        var out = "day,productive_min,distracting_min,neutral_min,offline_min,budget_min,distracting_in_scope_min,focus_score,longest_focus_min,context_switches\n"
        for s in allSummaries() where days?.contains(s.dayKey) ?? true {
            out += "\(s.dayKey),\(Int(s.productive / 60)),\(Int(s.distracting / 60)),\(Int(s.neutral / 60)),\(Int(s.offline / 60)),\(s.budgetMin),\(Int(s.distractingInScope / 60)),\(s.focusScore.map(String.init) ?? ""),\(Int(s.longestFocus / 60)),\(s.contextSwitches)\n"
        }
        return out
    }

    public func exportActivitiesCSV(from: Date, to: Date) -> String {
        let iso = ISO8601DateFormatter()
        var out = "start,end,bundle_id,host,category\n"
        for s in slices(from: from, to: to) {
            out += "\(iso.string(from: s.start)),\(iso.string(from: s.end)),\(s.bundleID),\(s.host ?? ""),\(s.category.rawValue)\n"
        }
        return out
    }

    public func exportJSON(from: Date, to: Date, days: ClosedRange<String>? = nil, includeActivities: Bool = true) -> Data {
        struct Export: Codable { var summaries: [DaySummary]; var activities: [TimeSlice] }
        var summaries = allSummaries().filter { days?.contains($0.dayKey) ?? true }
        // The top list names apps and sites, so it goes with the activities.
        if !includeActivities { for i in summaries.indices { summaries[i].topItems = [] } }
        let e = Export(summaries: summaries, activities: includeActivities ? slices(from: from, to: to) : [])
        return (try? JSONEncoder.fb.encode(e)) ?? Data()
    }
}

extension JSONEncoder {
    static let fb: JSONEncoder = { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.outputFormatting = [.sortedKeys]; return e }()
}
extension JSONDecoder {
    static let fb: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }()
}
