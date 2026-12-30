import SwiftUI

struct UsageView: View {
    let appModel: AppModel
    @State private var showSettings = false
    @State private var easterEggActive = false
    @State private var history: [UsagePoint] = []

    var body: some View {
        Group {
            if showSettings {
                SettingsPanel(appModel: appModel, showSettings: $showSettings)
                    .transition(.push(from: .trailing))
            } else {
                mainView
                    .transition(.push(from: .leading))
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.9), value: showSettings)
        .frame(width: 300)
        .background(Theme.bg)
        .clipped()
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in showSettings = false }
        // The panel's view stays alive between openings, so onAppear only fires once;
        // becoming key is the reliable "popover opened" signal.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            appModel.refreshIfStale()
        }
        .onAppear {
            reloadHistory()
            appModel.refreshIfStale()
        }
        .onChange(of: appModel.usageData) { _, _ in reloadHistory() }
        .onChange(of: appModel.settings.selectedAccountId) { _, _ in reloadHistory() }
    }

    private func reloadHistory() {
        history = appModel.selectedAccount.map { appModel.historyService.load(for: $0.id) } ?? []
    }

    // MARK: Main

    private var mainView: some View {
        VStack(spacing: 0) {
            header
            ThemeDivider()
            if appModel.updateChecker.availableVersion != nil {
                updateBanner
                ThemeDivider()
            }
            if appModel.accounts.count > 1 {
                AccountSwitcher(appModel: appModel)
                ThemeDivider()
            }
            if appModel.usageData != nil, let error = appModel.errorMessage {
                staleBanner(error)
                ThemeDivider()
            }
            content
            ThemeDivider()
            footer
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                // Triple-tap the title for the easter egg
                Text(easterEggActive ? "made with ♥" : "Tokn")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(easterEggActive ? Theme.accent : .white)
                    .animation(.spring(response: 0.3, dampingFraction: 0.7), value: easterEggActive)
                    .onTapGesture(count: 3) {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.65)) {
                            easterEggActive = true
                        }
                        Task {
                            try? await Task.sleep(for: .seconds(2))
                            withAnimation(.easeOut(duration: 0.4)) { easterEggActive = false }
                        }
                    }
                if let data = appModel.usageData {
                    TimelineView(.periodic(from: .now, by: 30)) { _ in
                        Text(subtitle(data))
                            .font(Theme.mono(10))
                            .foregroundStyle(Color(white: 0.42))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
            }

            Spacer()

            // Native ProgressView when loading — always centred, never wobbles
            Button { Task { await appModel.refresh() } } label: {
                Group {
                    if appModel.isRefreshing {
                        ProgressView().controlSize(.mini)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color(white: 0.45))
                    }
                }
                .frame(width: 16, height: 16)
            }
            .buttonStyle(.plain)
            .disabled(appModel.isRefreshing)
            .keyboardShortcut("r")
            .help("Refresh (⌘R)")
            .accessibilityLabel("Refresh")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    // Account name only when there's more than one to tell apart.
    private func subtitle(_ data: UsageData) -> String {
        // On failure the banner below carries the timing; don't claim a fresh update here.
        let updated = appModel.errorMessage == nil ? "updated \(data.freshnessDescription)" : "refresh failed"
        guard appModel.accounts.count > 1, let label = appModel.selectedAccount?.label else { return updated }
        return "\(label) · \(updated)"
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        if appModel.isLoading && appModel.usageData == nil {
            loadingView
        } else if let error = appModel.errorMessage, appModel.usageData == nil {
            errorView(error)
        } else if let data = appModel.usageData {
            VStack(spacing: 8) {
                UsageCard(icon: "timer",    title: "5-hour session", limit: data.sessionUsage,
                          windowLength: UsageLimit.sessionWindow,
                          history: history.inWindow(of: data.sessionUsage, length: UsageLimit.sessionWindow),
                          pct: \.sessionPct)
                UsageCard(icon: "calendar", title: "Weekly",         limit: data.weeklyUsage,
                          windowLength: UsageLimit.weeklyWindow,
                          history: history.inWindow(of: data.weeklyUsage, length: UsageLimit.weeklyWindow),
                          pct: \.weeklyPct)
            }
            .padding(10)
            // Fresh card state (expanded chart, animations) per account
            .id(appModel.selectedAccount?.id)
        } else {
            loadingView
        }
    }

    private var loadingView: some View {
        HStack(spacing: 6) {
            ProgressView().controlSize(.small)
            Text("loading…")
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(Color(white: 0.42))
        }
        .frame(maxWidth: .infinity)
        .padding(20)
    }

    private func errorView(_ msg: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 7) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
                Text(msg)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Color(white: 0.55))
                    .fixedSize(horizontal: false, vertical: true)
            }
            newKeyButton
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
    }

    // Shown when a refresh fails but older numbers are still on screen.
    private func staleBanner(_ error: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 10))
                .foregroundStyle(.orange)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(error)
                    .foregroundStyle(Color(white: 0.6))
                    .fixedSize(horizontal: false, vertical: true)
                Text("last updated \(appModel.usageData?.freshnessDescription ?? "earlier")")
                    .foregroundStyle(Color(white: 0.42))
            }
            .font(.system(size: 10, design: .monospaced))
            Spacer(minLength: 4)
            newKeyButton
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Color.orange.opacity(0.07))
    }

    // Only when the key itself was rejected — other failures (network, rate limit) fix themselves.
    @ViewBuilder
    private var newKeyButton: some View {
        if appModel.selectedNeedsNewKey, let id = appModel.selectedAccount?.id {
            Button("new key") { appModel.setupMode = .replaceKey(id) }
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(Theme.accent)
                .buttonStyle(.plain)
        }
    }

    // MARK: Update banner

    private var updateBanner: some View {
        HStack(spacing: 8) {
            Circle().fill(Theme.accent).frame(width: 6, height: 6)
            Text("v\(appModel.updateChecker.availableVersion ?? "") available")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Color(white: 0.65))
            Spacer()
            updateAction
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Theme.accent.opacity(0.07))
    }

    @ViewBuilder
    private var updateAction: some View {
        switch appModel.autoUpdater.phase {
        case .idle:
            Button("update") {
                if let update = appModel.updateChecker.available {
                    appModel.autoUpdater.startUpdate(update)
                }
            }
            .font(.system(size: 11, weight: .medium, design: .monospaced))
            .foregroundStyle(Theme.accent)
            .buttonStyle(.plain)
        case .downloading(let p):
            HStack(spacing: 5) {
                ProgressView(value: p).progressViewStyle(.linear).frame(width: 48).tint(Theme.accent)
                Text("\(Int(p * 100))%")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Color(white: 0.42))
            }
        case .installing:
            Text("installing…")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Color(white: 0.42))
        case .failed(let msg):
            VStack(alignment: .trailing, spacing: 3) {
                Text(msg)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Color(white: 0.42))
                    .multilineTextAlignment(.trailing)
                Button("retry") {
                    if let update = appModel.updateChecker.available {
                        appModel.autoUpdater.reset()
                        appModel.autoUpdater.startUpdate(update)
                    }
                }
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(.orange)
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack {
            Button("settings") {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.88)) { showSettings = true }
            }
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(Color(white: 0.42))
            .buttonStyle(.plain)
            .keyboardShortcut(",")
            .help("Settings (⌘,)")
            Spacer()
            Button("quit") { NSApplication.shared.terminate(nil) }
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Color(white: 0.42))
                .buttonStyle(.plain)
                .keyboardShortcut("q")
                .help("Quit Tokn (⌘Q)")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }
}

// MARK: - AccountSwitcher

// One row per account with both limits, so every account is visible at a glance.
// Tapping a row selects it for the cards below and the menu bar.
private struct AccountSwitcher: View {
    let appModel: AppModel

    var body: some View {
        VStack(spacing: 2) {
            ForEach(Array(appModel.accounts.enumerated()), id: \.element.id) { i, account in
                row(account, index: i)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 6)
    }

    private func row(_ account: Account, index: Int) -> some View {
        let data = appModel.accountUsage[account.id]
        let failed = appModel.accountErrors[account.id] != nil
        let selected = appModel.selectedAccount?.id == account.id
        // Same rule as the menu bar dot: whichever limit is closer to running out.
        let dotColor = data.map { max($0.sessionUsage.status, $0.weeklyUsage.status).color }
            ?? Color(white: 0.3)

        return Button { appModel.selectAccount(account.id) } label: {
            HStack(spacing: 6) {
                Circle().fill(dotColor).frame(width: 6, height: 6)
                Text(account.label)
                    .font(.system(size: 11, weight: selected ? .semibold : .regular, design: .monospaced))
                    .foregroundStyle(Color(white: selected ? 0.85 : 0.5))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 4)
                if failed {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 9))
                        .foregroundStyle(.orange)
                        .help(appModel.accountErrors[account.id] ?? "")
                }
                if let data {
                    pct("5h", data.sessionUsage)
                    pct("7d", data.weeklyUsage)
                } else if appModel.loadingAccounts.contains(account.id) {
                    ProgressView().controlSize(.mini)
                } else if !failed {
                    Text("—")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(Color(white: 0.42))
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(selected ? Theme.cardBg : .clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accountShortcut(index)
        .accessibilityLabel(accessibilityLabel(account, data: data, selected: selected))
    }

    private func accessibilityLabel(_ account: Account, data: UsageData?, selected: Bool) -> String {
        var parts = [account.label]
        if let data {
            parts.append("session \(Int(data.sessionUsage.utilization)) percent")
            parts.append("weekly \(Int(data.weeklyUsage.utilization)) percent")
        }
        if appModel.accountErrors[account.id] != nil { parts.append("refresh failed") }
        if selected { parts.append("selected") }
        return parts.joined(separator: ", ")
    }

    private func pct(_ tag: String, _ limit: UsageLimit) -> some View {
        HStack(spacing: 3) {
            Text(tag)
                .foregroundStyle(Color(white: 0.42))
            Text("\(Int(limit.utilization))%")
                .foregroundStyle(limit.status.color)
                .frame(minWidth: 30, alignment: .trailing)
        }
        .font(.system(size: 10, weight: .medium, design: .monospaced))
    }
}

private extension View {
    /// ⌘1…⌘9 select the first nine accounts.
    @ViewBuilder
    func accountShortcut(_ index: Int) -> some View {
        if index < 9 {
            keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                .help("⌘\(index + 1)")
        } else {
            self
        }
    }
}
