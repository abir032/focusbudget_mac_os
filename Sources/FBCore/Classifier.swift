import Foundation

public struct ClassificationRule: Codable, Hashable, Sendable, Identifiable {
    public enum Kind: String, Codable, Sendable { case app, host }
    public var id: String { "\(kind.rawValue):\(pattern)" }
    public var kind: Kind
    public var pattern: String
    public var category: ActivityCategory
    public init(kind: Kind, pattern: String, category: ActivityCategory) {
        self.kind = kind; self.pattern = pattern; self.category = category
    }
}

public struct Classification: Hashable, Sendable {
    public enum Source: String, Sendable { case userRule, bundledDefault, browserFallback, unclassified }
    public var category: ActivityCategory
    public var source: Source
}

/// Maps `(bundleID, host)` to a category: user rules, then bundled defaults, then Neutral (spec 5.2, architecture 4).
public struct Classifier: Sendable {
    public var rules: [ClassificationRule]
    public var role: Role

    private let appRules: [String: ActivityCategory]
    private let hostRules: [String: ActivityCategory]

    public init(rules: [ClassificationRule] = [], role: Role = .generic) {
        self.rules = rules
        self.role = role
        var a: [String: ActivityCategory] = [:]
        var h: [String: ActivityCategory] = [:]
        for r in rules {
            switch r.kind {
            case .app: a[r.pattern] = r.category
            case .host: h[r.pattern.lowercased()] = r.category
            }
        }
        appRules = a
        hostRules = h
    }

    public func classify(bundleID: String, host: String?) -> Classification {
        if let host = host?.lowercased(), !host.isEmpty {
            if let c = Self.match(host: host, in: hostRules) { return .init(category: c, source: .userRule) }
            if let c = DefaultClassification.hostCategory(host, role: role) { return .init(category: c, source: .bundledDefault) }
        }
        if let c = appRules[bundleID] { return .init(category: c, source: .userRule) }
        if let c = DefaultClassification.appCategory(bundleID, role: role) { return .init(category: c, source: .bundledDefault) }
        if DefaultClassification.browsers.contains(bundleID) { return .init(category: .neutral, source: .browserFallback) }
        return .init(category: .neutral, source: .unclassified)
    }

    /// Suffix match so `m.youtube.com` follows a `youtube.com` rule.
    static func match(host: String, in table: [String: ActivityCategory]) -> ActivityCategory? {
        var candidate = host
        while true {
            if let c = table[candidate] { return c }
            guard let dot = candidate.firstIndex(of: ".") else { return nil }
            candidate = String(candidate[candidate.index(after: dot)...])
            if !candidate.contains(".") { return table[candidate] }
        }
    }
}

public enum DefaultClassification {
    public static let browsers: Set<String> = [
        "com.apple.Safari", "com.google.Chrome", "com.google.Chrome.canary", "company.thebrowser.Browser",
        "com.brave.Browser", "com.microsoft.edgemac", "org.mozilla.firefox", "com.operasoftware.Opera",
        "com.vivaldi.Vivaldi", "app.zen-browser.zen"
    ]

    public static let apps: [String: ActivityCategory] = {
        var d: [String: ActivityCategory] = [:]
        let productive = [
            "com.apple.dt.Xcode", "com.microsoft.VSCode", "com.microsoft.VSCodeInsiders", "com.apple.Terminal",
            "com.googlecode.iterm2", "com.figma.Desktop", "com.bohemiancoding.sketch3", "notion.id", "md.obsidian",
            "com.apple.iWork.Pages", "com.apple.iWork.Numbers", "com.apple.iWork.Keynote", "com.microsoft.Word",
            "com.microsoft.Excel", "com.microsoft.Powerpoint", "com.jetbrains.intellij", "com.jetbrains.intellij.ce",
            "com.jetbrains.pycharm", "com.jetbrains.pycharm.ce", "com.jetbrains.WebStorm", "com.jetbrains.goland",
            "com.jetbrains.rubymine", "com.jetbrains.CLion", "com.jetbrains.rider", "com.jetbrains.datagrip",
            "com.google.android.studio", "com.sublimetext.4", "com.sublimetext.3", "dev.zed.Zed", "dev.zed.Zed-Preview",
            "com.todesktop.230313mzl4w4u92", "com.github.GitHubClient", "com.postmanlabs.mac", "com.apple.Notes",
            "com.culturedcode.ThingsMac", "com.adobe.Photoshop", "com.adobe.Illustrator", "com.adobe.InDesign",
            "com.adobe.PremierePro", "com.adobe.AfterEffects", "com.apple.logic10", "com.apple.FinalCut",
            "com.blackmagic-design.DaVinciResolveLite", "org.blenderfoundation.blender", "com.apple.TextEdit",
            "com.apple.Preview", "abnerworks.Typora", "com.ulyssesapp.mac", "com.literatureandlatte.scrivener3",
            "pro.writer.mac", "com.bear-writer.BearNotes", "com.agiletortoise.Drafts-OSX", "com.omnigroup.OmniFocus3",
            "com.omnigroup.OmniOutliner5", "com.linear", "com.tinyapp.TablePlus", "com.sequel-ace.sequel-ace",
            "com.docker.docker", "com.panic.Nova", "com.coteditor.CotEditor", "com.macromates.TextMate",
            "org.vim.MacVim", "com.github.wez.wezterm", "dev.warp.Warp-Stable", "net.kovidgoyal.kitty",
            "com.mitchellh.ghostty", "com.apple.dt.Instruments", "com.apple.Automator", "com.apple.ScriptEditor2",
            "com.apple.iBooksX", "com.readdle.PDFExpert-Mac", "com.apple.mobilecal.stub", "net.shinyfrog.bear",
            "com.anthropic.claudefordesktop", "com.openai.chat", "com.getdrafts.drafts"
        ]
        let neutral = [
            "com.apple.finder", "com.apple.systempreferences", "com.apple.MobileSMS", "com.apple.iCal", "com.apple.mail",
            "com.spotify.client", "com.apple.Music", "com.tinyspeck.slackmacgap", "us.zoom.xos", "com.microsoft.teams2",
            "com.microsoft.teams", "com.apple.FaceTime", "com.apple.reminders", "com.apple.Maps", "com.apple.Photos",
            "com.apple.ActivityMonitor", "com.apple.calculator", "com.apple.Passwords", "com.1password.1password",
            "com.agilebits.onepassword7", "com.bitwarden.desktop", "com.apple.AppStore", "com.apple.Safari.stub",
            "com.apple.Stocks", "com.apple.weather", "com.apple.clock", "com.apple.AddressBook", "com.apple.freeform",
            "com.apple.Home", "com.apple.podcasts", "com.apple.VoiceMemos", "com.apple.archiveutility",
            "com.apple.DiskUtility", "com.apple.Console", "com.apple.keychainaccess", "com.apple.shortcuts",
            "com.hegenberg.BetterTouchTool", "com.raycast.macos", "com.runningwithcrayons.Alfred",
            "org.whispersystems.signal-desktop", "ru.keepcoder.Telegram", "com.tdesktop.Telegram",
            "net.whatsapp.WhatsApp", "com.apple.TV", "com.apple.QuickTimePlayerX", "org.videolan.vlc", "com.google.drivefs"
        ]
        let distracting = [
            "com.valvesoftware.steam", "com.hnc.Discord", "com.discord.Discord", "com.epicgames.EpicGamesLauncher",
            "com.apple.news", "com.apple.Chess", "com.apple.games", "tv.twitch.studio", "com.riotgames.RiotGames.RiotClient",
            "com.blizzard.Battle.net", "com.ea.EADesktop", "com.facebook.archon", "com.facebook.Messenger",
            "com.apple.GameCenter", "com.mojang.minecraft", "org.openemu.OpenEmu", "com.tiktok.desktop", "com.reddit.app"
        ]
        productive.forEach { d[$0] = .productive }
        neutral.forEach { d[$0] = .neutral }
        distracting.forEach { d[$0] = .distracting }
        return d
    }()

    public static let hosts: [String: ActivityCategory] = {
        var d: [String: ActivityCategory] = [:]
        let productive = [
            "github.com", "gitlab.com", "bitbucket.org", "stackoverflow.com", "stackexchange.com", "docs.google.com",
            "sheets.google.com", "slides.google.com", "notion.so", "figma.com", "linear.app", "developer.apple.com",
            "localhost", "atlassian.net", "jira.com", "trello.com", "asana.com", "claude.ai", "chatgpt.com",
            "openai.com", "anthropic.com", "docs.python.org", "developer.mozilla.org", "npmjs.com", "pypi.org",
            "crates.io", "swift.org", "kubernetes.io", "aws.amazon.com", "console.cloud.google.com", "vercel.com",
            "netlify.com", "readthedocs.io", "overleaf.com", "scholar.google.com", "arxiv.org", "coursera.org",
            "khanacademy.org", "codepen.io", "replit.com", "miro.com", "airtable.com", "canva.com", "dribbble.com",
            "behance.net", "medium.com", "dev.to", "hashnode.dev", "leetcode.com", "hackerrank.com", "regex101.com",
            "sentry.io", "datadoghq.com", "grafana.com", "posthog.com", "stripe.com", "supabase.com", "firebase.google.com",
            "cloudflare.com", "digitalocean.com", "heroku.com", "render.com", "fly.io", "tailwindcss.com", "react.dev"
        ]
        let neutral = [
            "mail.google.com", "calendar.google.com", "outlook.live.com", "outlook.office.com", "wikipedia.org",
            "google.com", "bing.com", "duckduckgo.com", "maps.google.com", "linkedin.com", "slack.com", "zoom.us",
            "meet.google.com", "teams.microsoft.com", "amazon.com", "apple.com", "icloud.com", "drive.google.com",
            "dropbox.com", "weather.com", "spotify.com", "open.spotify.com", "music.apple.com", "whatsapp.com",
            "web.whatsapp.com", "messenger.com", "paypal.com", "wise.com", "bbc.com", "nytimes.com", "theguardian.com"
        ]
        let distracting = [
            "youtube.com", "youtu.be", "netflix.com", "tiktok.com", "instagram.com", "x.com", "twitter.com", "reddit.com",
            "facebook.com", "twitch.tv", "news.ycombinator.com", "9gag.com", "buzzfeed.com", "primevideo.com",
            "disneyplus.com", "hulu.com", "max.com", "store.steampowered.com", "steampowered.com", "pinterest.com",
            "tumblr.com", "imgur.com", "kick.com", "crunchyroll.com", "vimeo.com", "dailymotion.com", "snapchat.com",
            "threads.net", "bsky.app", "mastodon.social", "lobste.rs", "slashdot.org", "ign.com", "gamespot.com",
            "polygon.com", "kotaku.com", "espn.com", "cricbuzz.com", "tmz.com", "dailymail.co.uk", "foxnews.com",
            "cnn.com", "vice.com", "boredpanda.com", "ifunny.co", "quora.com", "discord.com", "roblox.com", "epicgames.com"
        ]
        productive.forEach { d[$0] = .productive }
        neutral.forEach { d[$0] = .neutral }
        distracting.forEach { d[$0] = .distracting }
        return d
    }()

    /// Role templates tweak defaults (spec C2).
    static func roleOverrides(_ role: Role) -> [String: ActivityCategory] {
        switch role {
        case .student: ["youtube.com": .neutral, "youtu.be": .neutral, "khanacademy.org": .productive, "quora.com": .neutral]
        case .designer: ["pinterest.com": .productive, "dribbble.com": .productive, "behance.net": .productive, "youtube.com": .neutral]
        case .writer: ["wikipedia.org": .productive, "medium.com": .productive, "nytimes.com": .neutral]
        case .developer: ["youtube.com": .distracting, "hnrss.org": .neutral]
        case .generic: [:]
        }
    }

    public static func appCategory(_ bundleID: String, role: Role) -> ActivityCategory? {
        apps[bundleID]
    }

    public static func hostCategory(_ host: String, role: Role) -> ActivityCategory? {
        if let c = Classifier.match(host: host, in: roleOverrides(role)) { return c }
        return Classifier.match(host: host, in: hosts)
    }

    /// Friendly names for common apps, used before the installed app's own name so lists read the same everywhere.
    public static let displayNames: [String: String] = [
        "com.apple.dt.Xcode": "Xcode", "com.microsoft.VSCode": "Visual Studio Code", "com.microsoft.VSCodeInsiders": "Visual Studio Code – Insiders",
        "com.apple.Terminal": "Terminal", "com.googlecode.iterm2": "iTerm", "com.figma.Desktop": "Figma", "com.bohemiancoding.sketch3": "Sketch",
        "notion.id": "Notion", "md.obsidian": "Obsidian", "com.tinyspeck.slackmacgap": "Slack", "com.apple.MobileSMS": "Messages",
        "com.spotify.client": "Spotify", "com.hnc.Discord": "Discord", "com.discord.Discord": "Discord", "com.valvesoftware.steam": "Steam",
        "com.apple.finder": "Finder", "com.apple.systempreferences": "System Settings", "com.apple.mail": "Mail", "com.apple.iCal": "Calendar",
        "com.apple.Safari": "Safari", "com.google.Chrome": "Google Chrome", "org.mozilla.firefox": "Firefox", "company.thebrowser.Browser": "Arc",
        "com.brave.Browser": "Brave", "com.microsoft.edgemac": "Microsoft Edge", "us.zoom.xos": "zoom.us", "com.microsoft.teams2": "Microsoft Teams",
        "com.apple.Notes": "Notes", "com.apple.reminders": "Reminders", "com.apple.Music": "Music", "com.apple.TV": "TV",
        "com.apple.iWork.Pages": "Pages", "com.apple.iWork.Numbers": "Numbers", "com.apple.iWork.Keynote": "Keynote",
        "com.microsoft.Word": "Microsoft Word", "com.microsoft.Excel": "Microsoft Excel", "com.microsoft.Powerpoint": "Microsoft PowerPoint",
        "com.todesktop.230313mzl4w4u92": "Cursor", "dev.zed.Zed": "Zed", "com.jetbrains.intellij": "IntelliJ IDEA", "com.apple.Preview": "Preview",
        "com.anthropic.claudefordesktop": "Claude", "com.1password.1password": "1Password", "net.whatsapp.WhatsApp": "WhatsApp"
    ]

    /// Ten apps shown in onboarding for review (spec 6.2 step 5).
    public static let onboardingSuggestions: [(bundleID: String, name: String)] = [
        ("com.apple.dt.Xcode", "Xcode"), ("com.microsoft.VSCode", "Visual Studio Code"), ("com.apple.Terminal", "Terminal"),
        ("com.figma.Desktop", "Figma"), ("notion.id", "Notion"), ("com.tinyspeck.slackmacgap", "Slack"),
        ("com.apple.MobileSMS", "Messages"), ("com.spotify.client", "Spotify"), ("com.hnc.Discord", "Discord"),
        ("com.valvesoftware.steam", "Steam")
    ]
}
