import UserNotifications
import Foundation

@MainActor
final class NotificationService {

    // Per-account, per-type threshold tracking: key = "<account id>.Session" etc.,
    // value = highest notified threshold. Persisted so a relaunch doesn't repeat alerts.
    private var notifiedAt: [String: Int] {
        didSet { defaults.set(notifiedAt, forKey: Self.storageKey) }
    }
    private let defaults: UserDefaults
    private let post: (UNNotificationRequest) -> Void
    private static let storageKey = "com.tokn.notifiedAt"

    /// `post` is swappable so tests never put real alerts on screen.
    init(defaults: UserDefaults = .standard,
         post: @escaping (UNNotificationRequest) -> Void = { UNUserNotificationCenter.current().add($0) }) {
        self.defaults = defaults
        self.post = post
        notifiedAt = defaults.dictionary(forKey: Self.storageKey) as? [String: Int] ?? [:]
    }

    func requestPermission() async {
        _ = try? await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound])
    }

    /// `accountLabel` is shown in the alert only when it's needed to tell accounts apart.
    func check(_ data: UsageData, account: Account, accountLabel: String?, enabled: Bool, threshold: Int) {
        guard enabled else { return }
        checkLimit(data.sessionUsage, name: "Session", account: account, label: accountLabel, threshold: threshold)
        checkLimit(data.weeklyUsage,  name: "Weekly",  account: account, label: accountLabel, threshold: threshold)
    }

    func forget(_ accountId: UUID) {
        notifiedAt = notifiedAt.filter { !$0.key.hasPrefix(accountId.uuidString) }
    }

    private func checkLimit(_ limit: UsageLimit, name: String, account: Account, label: String?, threshold: Int) {
        let pct = Int(limit.utilization)
        let thresholds = [threshold, 100]
        let trackKey = "\(account.id.uuidString).\(name)"

        for t in thresholds where pct >= t {
            if (notifiedAt[trackKey] ?? 0) < t {
                notifiedAt[trackKey] = t
                send(name: name, accountId: account.id, label: label, threshold: t, pct: pct)
            }
        }

        // Reset tracking when usage falls 5pp below the first threshold. If the limit had been
        // hit, that drop means the window reset — tell the user they can carry on.
        if pct < max(threshold - 5, 0), let previous = notifiedAt[trackKey], previous > 0 {
            notifiedAt[trackKey] = 0
            if previous >= 100 { sendReset(name: name, accountId: account.id, label: label) }
        }
    }

    private func sendReset(name: String, accountId: UUID, label: String?) {
        let content = UNMutableNotificationContent()
        let prefix = label.map { "\($0): " } ?? ""
        content.title = "Claude limit reset"
        content.body  = "\(prefix)\(name) limit has reset — you're good to go"
        content.sound = .default
        post(UNNotificationRequest(
            identifier: Self.identifier(accountId: accountId, name: name, threshold: 0),
            content: content, trigger: nil))
    }

    static func identifier(accountId: UUID, name: String, threshold: Int) -> String {
        "tokn.\(accountId.uuidString).\(name.lowercased()).\(threshold)"
    }

    private func send(name: String, accountId: UUID, label: String?, threshold: Int, pct: Int) {
        let content = UNMutableNotificationContent()
        let prefix = label.map { "\($0): " } ?? ""
        if threshold >= 100 {
            content.title = "Claude limit reached"
            content.body  = "\(prefix)\(name) usage is at \(pct)% — you've hit the limit"
        } else {
            content.title = "Claude usage at \(threshold)%"
            content.body  = "\(prefix)\(name) is \(pct)% used"
        }
        content.sound = .default

        let req = UNNotificationRequest(
            identifier: Self.identifier(accountId: accountId, name: name, threshold: threshold),
            content: content,
            trigger: nil
        )
        post(req)
    }
}
