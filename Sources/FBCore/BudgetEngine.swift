import Foundation

public enum BudgetLevel: String, Sendable, Equatable {
    case healthy, warning, exceeded
}

public struct BudgetState: Sendable, Equatable {
    public var budgetSec: TimeInterval
    public var usedSec: TimeInterval

    public init(budgetSec: TimeInterval, usedSec: TimeInterval) {
        self.budgetSec = budgetSec
        self.usedSec = usedSec
    }

    /// `budget − distractingInScope`, floored at 0 (spec 4).
    public var remainingSec: TimeInterval { max(0, budgetSec - usedSec) }
    public var overBySec: TimeInterval { max(0, usedSec - budgetSec) }
    public var fraction: Double { budgetSec > 0 ? usedSec / budgetSec : (usedSec > 0 ? 1 : 0) }

    public var level: BudgetLevel {
        if fraction >= 1 { return .exceeded }
        if fraction >= 0.8 { return .warning }
        return .healthy
    }

    public var remainingMinutes: Int { Int(remainingSec / 60) }
    public var budgetMinutes: Int { Int((budgetSec / 60).rounded()) }
    public var usedMinutes: Int { Int((usedSec / 60).rounded(.down)) }
}

public enum BudgetThreshold: Int, CaseIterable, Sendable {
    case fifty = 50, eighty = 80, hundred = 100
    public var fraction: Double { Double(rawValue) / 100 }
}

public enum BudgetEngine {
    public static func state(budgetMin: Int, usedSec: TimeInterval) -> BudgetState {
        BudgetState(budgetSec: Double(budgetMin) * 60, usedSec: usedSec)
    }

    /// Thresholds crossed when moving from one fraction to another.
    public static func crossed(from old: Double, to new: Double) -> [BudgetThreshold] {
        BudgetThreshold.allCases.filter { old < $0.fraction && new >= $0.fraction }
    }

    /// Meeting-aware budget (spec W11, Appendix E):
    /// `max(50% × base, base × free ÷ work)`, rounded to 5 minutes.
    public static func meetingAwareBudget(baseMin: Int, workMinutes: Int, meetingMinutes: Int) -> Int {
        guard workMinutes > 0 else { return baseMin }
        let free = Double(max(0, workMinutes - meetingMinutes))
        let scaled = Double(baseMin) * free / Double(workMinutes)
        let value = max(Double(baseMin) * 0.5, scaled)
        return Int((value / 5).rounded()) * 5
    }
}
