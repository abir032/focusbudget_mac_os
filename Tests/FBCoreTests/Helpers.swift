import Foundation
@testable import FBCore

enum T {
    static var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/London")!
        return c
    }()
    static var dc: DayCalendar { DayCalendar(calendar: cal, startHour: 4) }
    /// 4 Nov 2026 at hh:mm in the test time zone (a Wednesday).
    static func at(_ h: Int, _ m: Int = 0, day: Int = 4, month: Int = 11) -> Date {
        cal.date(from: DateComponents(year: 2026, month: month, day: day, hour: h, minute: m))!
    }
    static func slice(_ a: Date, _ b: Date, _ c: ActivityCategory, bundle: String = "app", host: String? = nil) -> TimeSlice {
        TimeSlice(start: a, end: b, bundleID: bundle, host: host, category: c)
    }
}
