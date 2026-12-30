import XCTest
import UserNotifications
@testable import Tokn

final class UsageLimitTests: XCTestCase {
    private func limit(_ u: Double, in seconds: TimeInterval = 3600) -> UsageLimit {
        UsageLimit(utilization: u, resetAt: Date().addingTimeInterval(seconds))
    }

    func testStatusBoundaries() {
        XCTAssertEqual(limit(0).status, .safe)
        XCTAssertEqual(limit(49.9).status, .safe)
        XCTAssertEqual(limit(50).status, .warning)
        XCTAssertEqual(limit(79.9).status, .warning)
        XCTAssertEqual(limit(80).status, .critical)
        XCTAssertEqual(limit(100).status, .critical)
    }

    func testIsExceeded() {
        XCTAssertFalse(limit(99.9).isExceeded)
        XCTAssertTrue(limit(100).isExceeded)
        XCTAssertTrue(limit(120).isExceeded)
    }

    func testCountdown() {
        let now = Date()
        func at(_ s: TimeInterval) -> UsageLimit { UsageLimit(utilization: 10, resetAt: now.addingTimeInterval(s)) }
        XCTAssertEqual(at(2 * 3600 + 14 * 60 - 5).countdownDescription(now: now), "resets in 2h 14m")
        XCTAssertEqual(at(3 * 86400 + 4 * 3600 - 5).countdownDescription(now: now), "resets in 3d 4h")
        XCTAssertEqual(at(2 * 86400).countdownDescription(now: now), "resets in 2d")
        XCTAssertEqual(at(9 * 60 - 5).countdownDescription(now: now), "resets in 9m")
        XCTAssertEqual(at(-1).countdownDescription(now: now), "resets now")
    }

    // No active window: never invent a reset time.
    func testNoResetTime() {
        let l = UsageLimit(utilization: 0, resetAt: nil)
        XCTAssertEqual(l.countdownDescription(), "window starts with your next message")
        XCTAssertNil(l.resetClockDescription())
        XCTAssertFalse(l.hasReset())
    }

    func testElapsedFraction() {
        let now = Date()
        func at(_ s: TimeInterval) -> UsageLimit { UsageLimit(utilization: 10, resetAt: now.addingTimeInterval(s)) }
        XCTAssertEqual(at(2.5 * 3600).elapsedFraction(windowLength: UsageLimit.sessionWindow, now: now)!, 0.5, accuracy: 1e-9)
        XCTAssertEqual(at(3.5 * 86400).elapsedFraction(windowLength: UsageLimit.weeklyWindow, now: now)!, 0.5, accuracy: 1e-9)
        XCTAssertEqual(at(5 * 3600).elapsedFraction(windowLength: UsageLimit.sessionWindow, now: now), 0)
        XCTAssertEqual(at(-60).elapsedFraction(windowLength: UsageLimit.sessionWindow, now: now), 1)        // clamped
        XCTAssertEqual(at(9 * 3600).elapsedFraction(windowLength: UsageLimit.sessionWindow, now: now), 0)  // clamped
        XCTAssertNil(UsageLimit(utilization: 0, resetAt: nil).elapsedFraction(windowLength: UsageLimit.sessionWindow))
    }

    func testHasReset() {
        XCTAssertTrue(limit(50, in: -1).hasReset())
        XCTAssertFalse(limit(50, in: 60).hasReset())
        XCTAssertNil(limit(50, in: -1).resetClockDescription())
    }
}

final class SessionKeyTests: XCTestCase {
    func testBareToken() throws {
        let raw = "sk-ant-sid01-abcdefghijklmnopqrstuvwxyz"
        XCTAssertEqual(try SessionKey("  \(raw)\n").value, raw)
    }

    func testCookieString() throws {
        let raw = "sk-ant-sid01-abcdefghijklmnopqrstuvwxyz"
        XCTAssertEqual(try SessionKey("foo=bar; sessionKey=\(raw); other=1").value, raw)
    }

    func testRejectsEmptyAndShort() {
        XCTAssertThrowsError(try SessionKey("   "))
        XCTAssertThrowsError(try SessionKey("short"))
        XCTAssertThrowsError(try SessionKey("foo=bar"))
    }
}

final class UsageAPIResponseTests: XCTestCase {
    func testDecodesAndMaps() throws {
        let json = """
        {"five_hour":{"utilization":42.5,"resets_at":"2026-10-08T12:00:00.000Z"},
         "seven_day":{"utilization":100,"resets_at":null}}
        """.data(using: .utf8)!
        let data = try JSONDecoder().decode(UsageAPIResponse.self, from: json).toUsageData()
        XCTAssertEqual(data.sessionUsage.utilization, 42.5)
        XCTAssertTrue(data.weeklyUsage.isExceeded)
        // Missing resets_at falls back to roughly a week from now.
        XCTAssertNil(data.weeklyUsage.resetAt)
        XCTAssertEqual(data.sessionUsage.resetAt, Date(timeIntervalSince1970: 1_791_460_800))
    }

    func testParsesTimestampsWithAndWithoutFractions() {
        let expected = Date(timeIntervalSince1970: 1_791_460_800)   // 2026-10-08T12:00:00Z
        XCTAssertEqual(UsageAPIResponse.parseDate("2026-10-08T12:00:00Z"), expected)
        XCTAssertEqual(UsageAPIResponse.parseDate("2026-10-08T12:00:00+00:00"), expected)
        XCTAssertEqual(UsageAPIResponse.parseDate("2026-10-08T14:00:00+02:00"), expected)
        XCTAssertEqual(UsageAPIResponse.parseDate("2026-10-08T12:00:00.000Z"), expected)
        XCTAssertEqual(UsageAPIResponse.parseDate("2026-10-08T12:00:00.000000+00:00"), expected)
        XCTAssertNil(UsageAPIResponse.parseDate("tomorrow"))
    }

    // A response with no limits at all means the format changed — don't show a fake 0%.
    func testEmptyResponseFails() throws {
        let r = try JSONDecoder().decode(UsageAPIResponse.self, from: Data("{}".utf8))
        XCTAssertThrowsError(try r.toUsageData())
    }

    // Null utilization or one missing limit means "nothing used yet", not a broken response.
    func testLenientDecoding() throws {
        let json = #"{"five_hour":{"utilization":null,"resets_at":null},"seven_day_opus":null}"#
        let data = try JSONDecoder().decode(UsageAPIResponse.self, from: Data(json.utf8)).toUsageData()
        XCTAssertEqual(data.sessionUsage.utilization, 0)
        XCTAssertEqual(data.weeklyUsage.utilization, 0)
        XCTAssertNil(data.sessionUsage.resetAt)
    }
}

final class AppSettingsTests: XCTestCase {
    func testMissingFieldsGetDefaults() throws {
        let s = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        XCTAssertEqual(s, AppSettings.default)
        XCTAssertFalse(s.autoInstallUpdates)
    }

    func testLegacySettingsDecodeWithoutAccounts() throws {
        let json = #"{"refreshInterval":120,"cachedOrganizationId":"org-1","notificationsEnabled":false}"#
        let s = try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
        XCTAssertEqual(s.cachedOrganizationId, "org-1")
        XCTAssertEqual(s.refreshInterval, 120)
        XCTAssertTrue(s.accounts.isEmpty)
        XCTAssertNil(s.selectedAccount)
    }

    // Guards against new fields missing from CodingKeys (the encoder would silently drop them).
    func testAccountsRoundTrip() throws {
        var s = AppSettings.default
        let a = Account(label: "work", organizationId: "org-a")
        let b = Account(label: "personal")
        s.accounts = [a, b]
        s.selectedAccountId = b.id
        let decoded = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(decoded, s)
        XCTAssertEqual(decoded.selectedAccount, b)
    }

    func testSelectedAccountFallsBackToFirst() {
        var s = AppSettings.default
        let a = Account(label: "a")
        s.accounts = [a, Account(label: "b")]
        s.selectedAccountId = UUID()
        XCTAssertEqual(s.selectedAccount, a)
    }

    func testRefreshIntervalClamped() {
        var s = AppSettings.default
        s.setRefreshInterval(5);    XCTAssertEqual(s.refreshInterval, 60)
        s.setRefreshInterval(9999); XCTAssertEqual(s.refreshInterval, 600)
    }
}

extension AppSettingsTests {
    // Existing installs have a menuBarStyle but no menuBarLimits: they should get both limits.
    func testExistingSettingsGainBothLimits() throws {
        let json = #"{"menuBarStyle":"% only","accounts":[]}"#
        let s = try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
        XCTAssertEqual(s.menuBarStyle, .percentOnly)
        XCTAssertEqual(s.menuBarLimits, .both)
    }

    // An unknown enum value must not throw — that would reset settings and drop every account.
    func testUnknownMenuBarValuesKeepAccounts() throws {
        let a = Account(label: "work")
        var s = AppSettings.default
        s.accounts = [a]
        var obj = try JSONSerialization.jsonObject(with: JSONEncoder().encode(s)) as! [String: Any]
        obj["menuBarStyle"] = "sparkle"
        obj["menuBarLimits"] = "30d"
        let decoded = try JSONDecoder().decode(AppSettings.self,
                                               from: JSONSerialization.data(withJSONObject: obj))
        XCTAssertEqual(decoded.accounts, [a])
        XCTAssertEqual(decoded.menuBarStyle, .dotAndPercent)
        XCTAssertEqual(decoded.menuBarLimits, .both)
    }
}

final class MenuBarDisplayTests: XCTestCase {
    private func data(_ session: Double, _ weekly: Double) -> UsageData {
        UsageData(sessionUsage: UsageLimit(utilization: session, resetAt: Date().addingTimeInterval(3600)),
                  weeklyUsage:  UsageLimit(utilization: weekly,  resetAt: Date().addingTimeInterval(86400)),
                  lastUpdated: Date())
    }

    func testBothShowsSessionThenWeekly() {
        let d = MenuBarDisplay(data: data(42.7, 18), limits: .both, style: .dotAndPercent)
        XCTAssertEqual(d.items.map(\.tag), ["5h", "7d"])
        XCTAssertEqual(d.items.map(\.text), ["42%", "18%"])
        XCTAssertTrue(d.isStacked)
        XCTAssertFalse(d.gameOver)
        XCTAssertEqual(d.accessibilityLabel, "Claude usage: session 42 percent, weekly 18 percent")
    }

    func testSingleLimits() {
        XCTAssertEqual(MenuBarDisplay(data: data(42, 18), limits: .session, style: .percentOnly).items.map(\.text), ["42%"])
        let weekly = MenuBarDisplay(data: data(42, 18), limits: .weekly, style: .percentOnly)
        XCTAssertEqual(weekly.items.map(\.text), ["18%"])
        XCTAssertFalse(weekly.isStacked)
    }

    func testDotTakesWorstStatus() {
        XCTAssertEqual(MenuBarDisplay(data: data(10, 85), limits: .both, style: .dotAndPercent).dotStatus, .critical)
        XCTAssertEqual(MenuBarDisplay(data: data(60, 10), limits: .both, style: .dotAndPercent).dotStatus, .warning)
        // Hidden limits don't color the dot.
        XCTAssertEqual(MenuBarDisplay(data: data(10, 85), limits: .session, style: .dotAndPercent).dotStatus, .safe)
    }

    func testStaleWhenRefreshFailsOrWindowPassed() {
        XCTAssertFalse(MenuBarDisplay(data: data(42, 18), limits: .both, style: .dotAndPercent).isStale)
        let failed = MenuBarDisplay(data: data(42, 18), limits: .both, style: .dotAndPercent, refreshFailed: true)
        XCTAssertTrue(failed.isStale)
        XCTAssertTrue(failed.accessibilityLabel.hasSuffix("(out of date)"))
        // Two hours later the 5h window (resets in 1 h) is over; the shown numbers are stale.
        let later = Date().addingTimeInterval(2 * 3600)
        XCTAssertTrue(MenuBarDisplay(data: data(42, 18), limits: .session, style: .dotAndPercent, now: later).isStale)
        XCTAssertFalse(MenuBarDisplay(data: data(42, 18), limits: .weekly, style: .dotAndPercent, now: later).isStale)
    }

    func testGameOverEndsWhenWeeklyWindowPasses() {
        let later = Date().addingTimeInterval(2 * 86400)
        XCTAssertFalse(MenuBarDisplay(data: data(10, 100), limits: .both, style: .dotAndPercent, now: later).gameOver)
    }

    func testClampsAndGameOver() {
        let d = MenuBarDisplay(data: data(-3, 120), limits: .both, style: .percentOnly)
        XCTAssertEqual(d.items.map(\.percent), [0, 100])
        XCTAssertTrue(d.gameOver)
        XCTAssertEqual(d.accessibilityLabel, "Claude weekly limit reached")
    }
}

final class RefreshScheduleTests: XCTestCase {
    func testRefreshesRightAfterReset() {
        let now = Date()
        XCTAssertEqual(AppModel.nextRefreshDelay(interval: 300, resets: [], now: now), 300)
        XCTAssertEqual(AppModel.nextRefreshDelay(interval: 300, resets: [now.addingTimeInterval(60), nil], now: now), 65)
        // Already-passed resets (server hasn't rolled over yet) don't cause a tight loop.
        XCTAssertEqual(AppModel.nextRefreshDelay(interval: 300, resets: [now.addingTimeInterval(-10)], now: now), 300)
        XCTAssertEqual(AppModel.nextRefreshDelay(interval: 60, resets: [now.addingTimeInterval(3600)], now: now), 60)
    }
}

final class HistoryTests: XCTestCase {
    private let now = Date()
    private func pt(minutesAgo m: Double, _ pct: Double = 1) -> UsagePoint {
        UsagePoint(date: now.addingTimeInterval(-m * 60), sessionPct: pct, weeklyPct: pct)
    }

    func testPruneKeepsRecentThinsOlderDropsAncient() {
        var pts: [UsagePoint] = []
        for m in stride(from: 0.0, through: 9 * 24 * 60, by: 1) { pts.append(pt(minutesAgo: m)) }
        let pruned = UsageHistoryService.pruned(pts, now: now)
        let recent = pruned.filter { now.timeIntervalSince($0.date) <= 6 * 3600 }
        XCTAssertEqual(recent.count, 361)                                    // every minute of the last 6 h
        XCTAssertFalse(pruned.contains { now.timeIntervalSince($0.date) > 8 * 86400 })
        XCTAssertLessThan(pruned.count, 361 + 8 * 24 * 4 + 2)                // ≤ one per 15 min before that
        XCTAssertEqual(pruned.map(\.date), pruned.map(\.date).sorted())
        // The weekly window is actually covered now (the old cap kept 48 points ≈ 48 minutes).
        XCTAssertGreaterThan(now.timeIntervalSince(pruned.first!.date), 7 * 86400)
    }

    func testWindowExcludesPreviousWindow() {
        let pts = [pt(minutesAgo: 400, 90), pt(minutesAgo: 200, 10), pt(minutesAgo: 10, 20)]
        let limit = UsageLimit(utilization: 20, resetAt: now.addingTimeInterval(60 * 60))  // window began 4 h ago
        XCTAssertEqual(pts.inWindow(of: limit, length: 5 * 3600).map(\.sessionPct), [10, 20])
        XCTAssertTrue(pts.inWindow(of: UsageLimit(utilization: 0, resetAt: nil), length: 5 * 3600).isEmpty)
    }

    func testRecordUsesInjectedDefaults() throws {
        let suite = "tokn.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let service = UsageHistoryService(defaults: defaults)
        let id = UUID()
        let data = UsageData(sessionUsage: UsageLimit(utilization: 5, resetAt: nil),
                             weeklyUsage: UsageLimit(utilization: 6, resetAt: nil), lastUpdated: now)
        service.record(data, for: id)
        XCTAssertEqual(service.load(for: id).map(\.weeklyPct), [6])
        XCTAssertTrue(UsageHistoryService().load(for: id).isEmpty)
    }
}

@MainActor
final class NotificationStateTests: XCTestCase {
    func testAlertStateSurvivesRelaunchAndResetIsAnnounced() throws {
        let suite = "tokn.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var posted: [String] = []
        let record: (UNNotificationRequest) -> Void = { posted.append($0.content.title) }
        let account = Account(label: "a")
        func usage(_ pct: Double) -> UsageData {
            UsageData(sessionUsage: UsageLimit(utilization: pct, resetAt: nil),
                      weeklyUsage: UsageLimit(utilization: 1, resetAt: nil), lastUpdated: Date())
        }
        func check(_ s: NotificationService, _ pct: Double) {
            s.check(usage(pct), account: account, accountLabel: nil, enabled: true, threshold: 80)
        }

        check(NotificationService(defaults: defaults, post: record), 85)
        XCTAssertEqual(posted, ["Claude usage at 80%"])

        // Relaunch: still at 85% → no repeat.
        let relaunched = NotificationService(defaults: defaults, post: record)
        check(relaunched, 85)
        XCTAssertEqual(posted.count, 1)

        // Hit the limit, then the window resets → "limit reset" once.
        check(relaunched, 100)
        check(relaunched, 2)
        check(relaunched, 3)
        XCTAssertEqual(posted, ["Claude usage at 80%", "Claude limit reached", "Claude limit reset"])

        relaunched.forget(account.id)
        XCTAssertEqual((defaults.dictionary(forKey: "com.tokn.notifiedAt") as? [String: Int])?.count, 0)
    }
}

final class KeychainErrorTests: XCTestCase {
    func testDeniedReadHasHelpfulMessage() {
        XCTAssertTrue(KeychainError.readFailed(errSecUserCanceled).localizedDescription.contains("denied"))
        XCTAssertFalse(KeychainError.readFailed(errSecUserCanceled).localizedDescription.contains("save"))
    }
}

final class ForecastTests: XCTestCase {
    private let now = Date()

    private func points(_ pcts: [Double], everyMinutes step: Double) -> [UsagePoint] {
        pcts.enumerated().map { i, p in
            UsagePoint(date: now.addingTimeInterval(-Double(pcts.count - 1 - i) * step * 60),
                       sessionPct: p, weeklyPct: 5)
        }
    }

    func testBurnRate() throws {
        // +2pp every 5 min = 24 %/h
        let rate = try XCTUnwrap(points([10, 12, 14, 16], everyMinutes: 5).burnRatePerHour(pct: \.sessionPct, now: now))
        XCTAssertEqual(rate, 24, accuracy: 0.001)
    }

    func testETAOnlyWhenLimitHitBeforeReset() {
        let pts = points([40, 45, 50, 55, 60], everyMinutes: 5)          // 60 %/h → 40 min left
        let soonReset  = UsageLimit(utilization: 60, resetAt: now.addingTimeInterval(20 * 60))
        let lateReset  = UsageLimit(utilization: 60, resetAt: now.addingTimeInterval(3 * 3600))
        XCTAssertNil(pts.etaDescription(for: soonReset, pct: \.sessionPct, now: now))
        XCTAssertEqual(pts.etaDescription(for: lateReset, pct: \.sessionPct, now: now), "~40m at this pace")
    }

    func testNoETAWithoutResetTime() {
        let pts = points([40, 45, 50, 55, 60], everyMinutes: 5)
        XCTAssertNil(pts.etaDescription(for: UsageLimit(utilization: 60, resetAt: nil), pct: \.sessionPct, now: now))
    }

    func testNoETAWhenFlatOrTooFewPoints() {
        let limit = UsageLimit(utilization: 50, resetAt: now.addingTimeInterval(3 * 3600))
        XCTAssertNil(points([50, 50, 50, 50], everyMinutes: 5).etaDescription(for: limit, pct: \.sessionPct, now: now))
        XCTAssertNil(points([40, 50], everyMinutes: 5).etaDescription(for: limit, pct: \.sessionPct, now: now))
    }
}

final class AccountTests: XCTestCase {
    func testKeychainSlotsAreDistinctPerAccount() {
        let a = Account(label: "a"), b = Account(label: "b")
        XCTAssertNotEqual(a.keychainAccount, b.keychainAccount)
        XCTAssertNotEqual(a.keychainAccount, KeychainRepository.legacyAccount)
    }

    @MainActor
    func testNotificationIdentifiersUniquePerAccount() {
        let a = UUID(), b = UUID()
        XCTAssertNotEqual(NotificationService.identifier(accountId: a, name: "Session", threshold: 80),
                          NotificationService.identifier(accountId: b, name: "Session", threshold: 80))
    }

    func testDefaultLabel() {
        XCTAssertEqual(AppModel.defaultLabel(organizationName: "me@x.com's Organization", index: 1), "me@x.com")
        XCTAssertEqual(AppModel.defaultLabel(organizationName: "Acme", index: 2), "Acme")
        XCTAssertEqual(AppModel.defaultLabel(organizationName: nil, index: 3), "Account 3")
        XCTAssertEqual(AppModel.defaultLabel(organizationName: "  ", index: 4), "Account 4")
    }
}

final class UpdateCheckerTests: XCTestCase {
    func testVersionComparison() {
        XCTAssertTrue(UpdateChecker.isNewer("1.0.49", than: "1.0.48"))
        XCTAssertTrue(UpdateChecker.isNewer("1.1", than: "1.0.48"))
        XCTAssertTrue(UpdateChecker.isNewer("1.0.10", than: "1.0.9"))
        XCTAssertFalse(UpdateChecker.isNewer("1.0.48", than: "1.0.48"))
        XCTAssertFalse(UpdateChecker.isNewer("1.0.47", than: "1.0.48"))
    }

    func testParsePicksDMGAndDigest() throws {
        let json = """
        {"tag_name":"v1.0.49","assets":[
          {"name":"notes.txt","browser_download_url":"https://github.com/x/notes.txt"},
          {"name":"Tokn-1.0.49.dmg","browser_download_url":"https://github.com/x/Tokn.dmg","digest":"sha256:abc123"}]}
        """.data(using: .utf8)!
        let u = try XCTUnwrap(UpdateChecker.parse(json, current: "1.0.48"))
        XCTAssertEqual(u.version, "1.0.49")
        XCTAssertEqual(u.downloadURL?.absoluteString, "https://github.com/x/Tokn.dmg")
        XCTAssertEqual(u.sha256, "abc123")
    }

    func testParseWithoutDigestHasNoChecksum() throws {
        let json = """
        {"tag_name":"v2.0","assets":[{"name":"a.dmg","browser_download_url":"https://github.com/a.dmg"}]}
        """.data(using: .utf8)!
        XCTAssertNil(try XCTUnwrap(UpdateChecker.parse(json, current: "1.0")).sha256)
    }

    func testParseIgnoresOlderRelease() {
        let json = #"{"tag_name":"v1.0.1","assets":[]}"#.data(using: .utf8)!
        XCTAssertNil(UpdateChecker.parse(json, current: "1.0.48"))
    }

    func testTrustedHosts() {
        XCTAssertTrue(UpdateInfo.isTrusted(URL(string: "https://github.com/a/b.dmg")!))
        XCTAssertTrue(UpdateInfo.isTrusted(URL(string: "https://objects.githubusercontent.com/x")!))
        XCTAssertFalse(UpdateInfo.isTrusted(URL(string: "http://github.com/a.dmg")!))
        XCTAssertFalse(UpdateInfo.isTrusted(URL(string: "https://evil.com/github.com")!))
        XCTAssertFalse(UpdateInfo.isTrusted(URL(string: "https://githubusercontent.com.evil.com/a")!))
    }
}

final class InstallerTests: XCTestCase {
    func testSHA256() throws {
        let f = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data("abc".utf8).write(to: f)
        defer { try? FileManager.default.removeItem(at: f) }
        XCTAssertEqual(try Installer.sha256Hex(of: f),
                       "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }

    func testChecksumMismatchRejected() throws {
        let f = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).dmg")
        try Data("not a dmg".utf8).write(to: f)
        let result = Installer.install(dmg: f, expectedSHA256: "deadbeef",
                                       expectedBundleID: "com.tokn.app",
                                       replacing: URL(fileURLWithPath: "/nonexistent/Tokn.app"))
        guard case .failure(let e) = result else { return XCTFail("should reject") }
        XCTAssertTrue(e.message.contains("Checksum"))
    }

    // Full install path with a real (ad-hoc signed) fake app inside a real DMG.
    func testInstallsValidDMGAndReplacesTarget() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("tokn-it-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: root) }

        func makeApp(at url: URL, marker: String) throws {
            let macOS = url.appendingPathComponent("Contents/MacOS")
            try fm.createDirectory(at: macOS, withIntermediateDirectories: true)
            let plist: [String: Any] = ["CFBundleIdentifier": "com.tokn.app", "CFBundleExecutable": "Tokn",
                                        "CFBundlePackageType": "APPL", "CFBundleName": "Tokn", "Marker": marker]
            try (plist as NSDictionary).write(to: url.appendingPathComponent("Contents/Info.plist"))
            try Data("#!/bin/sh\n".utf8).write(to: macOS.appendingPathComponent("Tokn"))
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: macOS.appendingPathComponent("Tokn").path)
        }
        // Read the plist directly: Bundle caches Info.plist contents per path.
        func marker(of app: URL) -> String? {
            (NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist")))?["Marker"] as? String
        }
        func sh(_ exe: String, _ args: [String]) throws {
            let p = Process(); p.executableURL = URL(fileURLWithPath: exe); p.arguments = args
            p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
            try p.run(); p.waitUntilExit()
            XCTAssertEqual(p.terminationStatus, 0, "\(exe) \(args)")
        }

        let dmgSrc = root.appendingPathComponent("dmgsrc")
        try makeApp(at: dmgSrc.appendingPathComponent("Tokn.app"), marker: "new")
        try sh("/usr/bin/codesign", ["--force", "--deep", "--sign", "-", dmgSrc.appendingPathComponent("Tokn.app").path])
        let dmg = root.appendingPathComponent("t.dmg")
        try sh("/usr/bin/hdiutil", ["create", "-quiet", "-srcfolder", dmgSrc.path, "-format", "UDZO", dmg.path])

        let installDir = root.appendingPathComponent("Applications")
        let target = installDir.appendingPathComponent("Tokn.app")
        try makeApp(at: target, marker: "old")

        // Installer deletes the dmg it is given, so hand it a copy.
        let copy = root.appendingPathComponent("copy.dmg")
        try fm.copyItem(at: dmg, to: copy)
        let sha = try Installer.sha256Hex(of: copy)

        // Wrong bundle ID is rejected and leaves the old app in place.
        let wrongID = Installer.install(dmg: copy, expectedSHA256: sha, expectedBundleID: "com.evil.app", replacing: target)
        guard case .failure = wrongID else { return XCTFail("wrong bundle id must fail") }
        XCTAssertEqual(marker(of: target), "old")

        try fm.copyItem(at: dmg, to: copy)
        let ok = Installer.install(dmg: copy, expectedSHA256: sha, expectedBundleID: "com.tokn.app", replacing: target)
        guard case .success = ok else { return XCTFail("install should succeed: \(ok)") }
        XCTAssertEqual(marker(of: target), "new")
        // No staging leftovers next to the app.
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: installDir.path), ["Tokn.app"])
    }
}
