import Foundation
import Observation
import FBCore

@MainActor
@Observable
final class EntitlementsService {
    private(set) var trial: TrialState
    private(set) var purchased = false
    private(set) var displayPrice: String?
    var purchaseMessage: String?
    private let provider: PurchaseProvider
    private let clock: Clock

    private let persistent: Bool

    init(provider: PurchaseProvider, clock: Clock, demoTrialStart: Date? = nil) {
        self.provider = provider
        self.clock = clock
        self.persistent = demoTrialStart == nil
        if let start = demoTrialStart {
            trial = EntitlementLogic.advance(EntitlementLogic.start(TrialState(), now: start), now: clock.now())
        } else if let d = KeychainStore.read("trial"), let t = try? JSONDecoder().decode(TrialState.self, from: d) {
            trial = EntitlementLogic.advance(t, now: clock.now())
        } else {
            trial = TrialState()
        }
        purchased = provider.isPurchased
        provider.onChange = { [weak self] in
            guard let self else { return }
            self.purchased = self.provider.isPurchased
            self.displayPrice = self.provider.displayPrice
        }
        persist()
    }

    var status: ProStatus { EntitlementLogic.status(trial: trial, purchased: purchased) }
    var isPro: Bool { EntitlementLogic.isProUnlocked(trial: trial, purchased: purchased) }

    func refresh() async {
        await provider.refresh()
        purchased = provider.isPurchased
        displayPrice = provider.displayPrice
        tick()
    }

    /// Called about once a minute. Moves the trial forward; a clock set back changes nothing.
    func tick() {
        let next = EntitlementLogic.advance(trial, now: clock.now())
        if next != trial { trial = next; persist() }
    }

    /// The trial starts the first time a Pro feature is turned on, and the app says so first (P2).
    func startTrialIfNeeded() {
        guard trial.started == nil, !purchased else { return }
        trial = EntitlementLogic.start(trial, now: clock.now())
        persist()
    }

    func buy() async {
        let r = await provider.purchase()
        purchased = provider.isPurchased
        switch r {
        case .purchased: purchaseMessage = "Pro is unlocked. Thank you."
        case .cancelled: purchaseMessage = nil
        case .pending: purchaseMessage = "The purchase is waiting for approval."
        case .unavailable(let m): purchaseMessage = m
        }
    }

    func restore() async {
        await provider.restore()
        purchased = provider.isPurchased
        purchaseMessage = purchased ? "Purchase restored." : "No earlier purchase was found for this Apple ID."
    }

    var endedNoticePending: Bool { status == .trialEnded && !trial.endedNoticeShown }
    func markEndedNoticeShown() { trial.endedNoticeShown = true; persist() }

    func noteNotified(days: Int) { trial.lastDaysNotified = days; persist() }

    private func persist() {
        guard persistent else { return }
        if let d = try? JSONEncoder().encode(trial) { KeychainStore.write(d, account: "trial") }
    }
}
