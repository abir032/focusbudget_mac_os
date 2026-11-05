import Foundation
import AppKit

/// Reads the host (never the full URL) of the active tab through Automation (spec T4, 8.4).
/// Needs a per-browser permission prompt. Anything unreadable falls back to the browser's app-level category.
enum BrowserHost {
    static let scripts: [String: String] = [
        "com.apple.Safari": "tell application \"Safari\" to if (count of windows) > 0 then return URL of current tab of front window",
        "com.google.Chrome": "tell application \"Google Chrome\" to if (count of windows) > 0 then return URL of active tab of front window",
        "com.google.Chrome.canary": "tell application \"Google Chrome Canary\" to if (count of windows) > 0 then return URL of active tab of front window",
        "com.brave.Browser": "tell application \"Brave Browser\" to if (count of windows) > 0 then return URL of active tab of front window",
        "com.microsoft.edgemac": "tell application \"Microsoft Edge\" to if (count of windows) > 0 then return URL of active tab of front window",
        "company.thebrowser.Browser": "tell application \"Arc\" to if (count of windows) > 0 then return URL of active tab of front window",
        "com.vivaldi.Vivaldi": "tell application \"Vivaldi\" to if (count of windows) > 0 then return URL of active tab of front window"
    ]

    static func supports(_ bundleID: String) -> Bool { scripts[bundleID] != nil }

    enum Result: Equatable { case host(String), unreadable(denied: Bool), noWindow }

    /// Runs off the main thread. Only the host of the URL leaves this function.
    static func currentHost(bundleID: String) async -> Result {
        guard let source = scripts[bundleID] else { return .unreadable(denied: false) }
        return await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .utility).async {
                var err: NSDictionary?
                guard let script = NSAppleScript(source: source) else { cont.resume(returning: .unreadable(denied: false)); return }
                let out = script.executeAndReturnError(&err)
                if let err {
                    let code = (err[NSAppleScript.errorNumber] as? Int) ?? 0
                    cont.resume(returning: .unreadable(denied: code == -1743))   // -1743: not authorised
                    return
                }
                guard let s = out.stringValue, !s.isEmpty else { cont.resume(returning: .noWindow); return }
                cont.resume(returning: hostOnly(s).map { .host($0) } ?? .unreadable(denied: false))
            }
        }
    }

    static func hostOnly(_ urlString: String) -> String? {
        guard let host = URLComponents(string: urlString)?.host?.lowercased(), !host.isEmpty else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}
