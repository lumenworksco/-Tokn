import SwiftUI
import ServiceManagement

// MARK: - SettingsPanel

struct SettingsPanel: View {
    let appModel: AppModel
    @Binding var showSettings: Bool
    @State private var selectedInterval: TimeInterval = 60
    @State private var confirmRemoveId: UUID?
    @State private var removeError: String?
    @State private var loginItemMessage: String?

    private let intervals: [(label: String, value: TimeInterval)] = [
        ("1 min",  60),
        ("2 min",  120),
        ("5 min",  300),
        ("10 min", 600)
    ]

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text("Settings")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color(white: 0.8))
                HStack {
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.88)) { showSettings = false }
                    } label: {
                        HStack(spacing: 2) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 10, weight: .semibold))
                            Text("back")
                                .font(.system(size: 11, design: .monospaced))
                        }
                        .foregroundStyle(Color(white: 0.42))
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut("[")
                    .help("Back (⌘[)")
                    Spacer()
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)

            ThemeDivider()

            VStack(alignment: .leading, spacing: 0) {
                SectionLabel("Refresh")
                Picker("", selection: $selectedInterval) {
                    ForEach(intervals, id: \.value) { Text($0.label).tag($0.value) }
                }
                .pickerStyle(.segmented)
                .padding(.bottom, 14)

                ThemeDivider().padding(.bottom, 12)

                SectionLabel("Menu Bar")
                Picker("", selection: Binding(
                    get: { appModel.settings.menuBarLimits },
                    set: { appModel.settings.menuBarLimits = $0 }
                )) {
                    ForEach(MenuBarLimits.allCases, id: \.self) { limits in
                        Text(limits.rawValue).tag(limits)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.bottom, 6)
                Picker("", selection: Binding(
                    get: { appModel.settings.menuBarStyle },
                    set: { appModel.settings.menuBarStyle = $0 }
                )) {
                    ForEach(MenuBarStyle.allCases, id: \.self) { style in
                        Text(style.rawValue).tag(style)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.bottom, 14)

                ThemeDivider().padding(.bottom, 12)

                SectionLabel("Notifications")
                Toggle(isOn: Binding(
                    get: { appModel.settings.notificationsEnabled },
                    set: { appModel.settings.notificationsEnabled = $0 }
                )) {
                    Text("Alert at \(appModel.settings.notificationThreshold)% and 100%")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Color(white: 0.55))
                }
                .toggleStyle(.switch)
                .controlSize(.mini)
                .padding(.bottom, appModel.settings.notificationsEnabled ? 8 : 14)

                if appModel.settings.notificationsEnabled {
                    Picker("", selection: Binding(
                        get: { appModel.settings.notificationThreshold },
                        set: { appModel.settings.notificationThreshold = $0 }
                    )) {
                        ForEach([50, 60, 70, 80, 90], id: \.self) { t in
                            Text("\(t)%").tag(t)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.bottom, 14)
                }

                SectionLabel("Updates")
                Toggle(isOn: Binding(
                    get: { appModel.settings.autoInstallUpdates },
                    set: { appModel.settings.autoInstallUpdates = $0 }
                )) {
                    Text("Install updates automatically")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Color(white: 0.55))
                }
                .toggleStyle(.switch)
                .controlSize(.mini)
                .padding(.bottom, 8)

                HStack(spacing: 8) {
                    Button("check for updates") { Task { await appModel.checkForUpdates(manual: true) } }
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Color(white: 0.55))
                        .buttonStyle(.plain)
                        .disabled(appModel.isCheckingForUpdates)
                    if appModel.isCheckingForUpdates {
                        ProgressView().controlSize(.mini)
                    } else if let msg = appModel.updateCheckMessage {
                        Text(msg)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(Color(white: 0.42))
                    }
                }
                .padding(.bottom, 14)

                ThemeDivider().padding(.bottom, 12)

                SectionLabel("Startup")
                Toggle(isOn: Binding(
                    get: { appModel.settings.launchAtLogin },
                    set: { setLaunchAtLogin($0) }
                )) {
                    Text("Launch at login")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Color(white: 0.55))
                }
                .toggleStyle(.switch)
                .controlSize(.mini)
                .padding(.bottom, loginItemMessage == nil ? 14 : 6)

                if let msg = loginItemMessage {
                    HStack(spacing: 8) {
                        Text(msg)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                        if SMAppService.mainApp.status == .requiresApproval {
                            Button("open") { SMAppService.openSystemSettingsLoginItems() }
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .foregroundStyle(Theme.accent)
                                .buttonStyle(.plain)
                        }
                    }
                    .padding(.bottom, 14)
                }

                ThemeDivider().padding(.bottom, 12)

                SectionLabel("Accounts")
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(appModel.accounts) { account in
                        AccountSettingsRow(appModel: appModel, account: account,
                                           confirmRemoveId: $confirmRemoveId,
                                           removeError: $removeError,
                                           showSettings: $showSettings)
                    }
                }
                .padding(.bottom, 8)

                if let error = removeError {
                    Text(error)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.red)
                        .padding(.bottom, 8)
                }

                Button {
                    showSettings = false
                    appModel.setupMode = .add
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "plus").font(.system(size: 10, weight: .semibold))
                        Text("add account")
                            .font(.system(size: 11, design: .monospaced))
                    }
                    .foregroundStyle(Theme.accent)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity, alignment: .leading)

            ThemeDivider()

            HStack {
                Text("v\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?")")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(Color(white: 0.42))
                Spacer()
                Button("quit") { NSApplication.shared.terminate(nil) }
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Color(white: 0.42))
                    .buttonStyle(.plain)
                    .keyboardShortcut("q")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
        }
        .onAppear {
            selectedInterval = appModel.settings.refreshInterval
            syncLaunchAtLogin()
        }
        .onChange(of: selectedInterval) { appModel.settings.setRefreshInterval(selectedInterval) }
    }

    // The system owns this state: show what SMAppService reports, never what we hoped for.
    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginItemMessage = nil
        } catch {
            loginItemMessage = "Couldn't change login item: \(error.localizedDescription)"
        }
        syncLaunchAtLogin()
    }

    private func syncLaunchAtLogin() {
        let status = SMAppService.mainApp.status
        if status == .requiresApproval {
            loginItemMessage = "Approve Tokn in System Settings → Login Items"
        }
        let enabled = status == .enabled || status == .requiresApproval
        if appModel.settings.launchAtLogin != enabled { appModel.settings.launchAtLogin = enabled }
    }

}

// MARK: - AccountSettingsRow

// Rename in place (commits on return or when focus leaves), replace the key, or remove.
struct AccountSettingsRow: View {
    let appModel: AppModel
    let account: Account
    @Binding var confirmRemoveId: UUID?
    @Binding var removeError: String?
    @Binding var showSettings: Bool
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        // confirmationDialog doesn't work in MenuBarExtra NSPanel —
        // use inline confirmation instead.
        if confirmRemoveId == account.id {
            HStack(spacing: 10) {
                Text("remove \(account.label)?")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Color(white: 0.55))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Button("confirm") {
                    confirmRemoveId = nil
                    do {
                        try appModel.removeAccount(account.id)
                        removeError = nil
                        if !appModel.isSetupComplete { showSettings = false }
                    } catch {
                        removeError = error.localizedDescription
                    }
                }
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Theme.red.opacity(0.85))
                .buttonStyle(.plain)
                Button("cancel") { confirmRemoveId = nil }
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Color(white: 0.42))
                    .buttonStyle(.plain)
            }
        } else {
            HStack(spacing: 10) {
                TextField("name", text: $draft)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Color(white: 0.7))
                    .focused($focused)
                    .onSubmit(commit)
                    .onChange(of: focused) { _, isFocused in if !isFocused { commit() } }
                Button {
                    showSettings = false
                    appModel.setupMode = .replaceKey(account.id)
                } label: {
                    Image(systemName: "key").font(.system(size: 11))
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color(white: 0.45))
                .help("Replace session key")
                Button { confirmRemoveId = account.id } label: {
                    Image(systemName: "trash").font(.system(size: 11))
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.red.opacity(0.85))
                .help("Remove account")
            }
            .onAppear { draft = account.label }
            // Closing the popover removes the row without a focus change; don't drop the edit.
            .onDisappear(perform: commit)
            .onChange(of: account.label) { _, newValue in draft = newValue }
        }
    }

    private func commit() {
        appModel.renameAccount(account.id, to: draft)
        draft = appModel.accounts.first { $0.id == account.id }?.label ?? draft
    }
}
