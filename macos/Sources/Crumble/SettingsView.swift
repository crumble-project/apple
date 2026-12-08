import AppKit
import apfelkern
import BotAvatar
import SwiftUI

struct ConnectionSettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Form {
            SheetError()
            themeSection
            notificationsSection
            serverSection
        }
        .formStyle(.grouped)
        .frame(maxWidth: 620)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var themeSection: some View {
        Section {
            Picker(
                "Theme",
                selection: Binding(get: { model.themeBoard.theme }, set: { model.chooseTheme($0) })
            ) {
                ForEach(AppTheme.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
            }
        }
    }

    private var notificationsSection: some View {
        Section {
            Toggle(
                "Notifications",
                isOn: Binding(
                    get: { model.notifier.enabled }, set: { model.notifier.enabled = $0 }))
            Text(model.notifier.status).font(.caption).foregroundStyle(.secondary)
            Button("Open Notification Settings") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
                    NSWorkspace.shared.open(url)
                }
            }
        } header: {
            Text("Notifications")
        }
    }

    @ViewBuilder private var serverSection: some View {
        if model.isSignedIn {
            accountSection
            connectedServerSection
        } else {
            signInSection
        }
    }

    private var accountSection: some View {
        let account = model.serverAccountBoard.account
        return Section("Account") {
            LabeledContent(
                account.flatMap { $0.name.isEmpty ? nil : $0.name } ?? "Signed in", value: account?.email ?? "")
            HStack {
                Button("Sign Out") { model.signOut() }
                    .disabled(model.accountBoard.isSigningOut || model.savingConnection)
                if model.accountBoard.isSigningOut {
                    ProgressView().controlSize(.small)
                    Text("Signing out…").foregroundStyle(.secondary)
                }
            }
        }
    }

    private var connectedServerSection: some View {
        @Bindable var model = model
        return Section {
            TextField("Server URL", text: $model.serverURL, prompt: Text("http://127.0.0.1:7337"))
            HStack {
                Button("Connect") { model.saveSettings() }
                    .disabled(model.savingConnection || model.accountBoard.isSigningOut)
                if model.savingConnection {
                    ProgressView().controlSize(.small)
                    Text("Connecting…").foregroundStyle(.secondary)
                }
                Spacer()
                if let url = model.client?.webSettingsURL() {
                    Link("Server Settings on the Web", destination: url)
                }
            }
        } header: {
            Text("Server")
        } footer: {
            Text(
                """
                Providers, connected services, and users are set up in Crumble on the web. Your session stays in the \
                macOS Keychain; it is never written to the project.
                """
            ).foregroundStyle(.secondary)
        }
    }

    private var signInSection: some View {
        @Bindable var model = model
        return Section {
            TextField("Server URL", text: $model.serverURL, prompt: Text("http://127.0.0.1:7337"))
                .disabled(model.savingConnection)
            HStack {
                Button("Sign in with Authentik") { model.saveSettings() }
                    .disabled(model.savingConnection || model.accountBoard.isSigningOut)
                if model.savingConnection {
                    ProgressView().controlSize(.small)
                    Text("Signing in…").foregroundStyle(.secondary)
                }
                Spacer()
            }
        } header: {
            Text("Server")
        } footer: {
            Text(
                """
                Your session stays in the macOS Keychain; it is \
                never written to the project.
                """
            ).foregroundStyle(.secondary)
        }
    }
}
