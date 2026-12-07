import NaqshViews
import SwiftUI

// MARK: - General

struct GeneralSettingsTab: View {
  @ObservedObject private var settings = SettingsStore.shared
  @ObservedObject private var updates = UpdateManager.shared
  @State private var browserOptions = BrowserOption.availableOptions()
  private let launchAtLoginManager = LaunchAtLoginManager()

  static let pollingOptions: [(value: TimeInterval, label: String)] =
    [(10, "10 s"), (15, "15 s"), (30, "30 s"), (60, "1 min"), (300, "5 min")]
  private let logLineOptions = [50, 100, 200]

  var body: some View {
    Form {
      Section {
        Toggle("Launch at login", isOn: $settings.launchAtLogin)
          .onChange(of: settings.launchAtLogin) { _, newValue in
            if !launchAtLoginManager.setEnabled(newValue) {
              settings.launchAtLogin = launchAtLoginManager.isEnabled()
            }
          }
      }

      Section {
        LabeledContent {
          AppearanceSwitch(style: .labels)
        } label: {
          DetailLabel("Appearance", "Follow the system, or keep Deploymentbar light or dark")
        }
      } header: {
        SettingsHeader("Appearance")
      }

      Section {
        LabeledContent("Polling interval") {
          PopUpMenu(title: "Polling interval", options: Self.pollingOptions, selection: $settings.pollingInterval)
        }
        LabeledContent("Open links in") {
          PopUpMenu(title: "Open links in", options: browserOptions.map { ($0.id, $0.displayName) }, selection: $settings.browserBundleId)
        }
        LabeledContent {
          PopUpMenu(title: "Default log lines", options: logLineOptions.map { ($0, "\($0)") }, selection: $settings.defaultLogLines)
        } label: {
          DetailLabel("Default log lines", "Lines loaded when a build log opens")
        }
      } header: {
        SettingsHeader("Updates", "How often Deploymentbar checks Vercel, and where links open.")
      }

      Section {
        LabeledContent {
          HStack(spacing: NaqshSpace.s) {
            if updates.status == .upToDate { Chip("Latest") }
            Button("Check for Updates") { UpdateWindowController.shared.show() }
              .buttonStyle(.naqshBordered)
              .naqshDisabled(updates.isChecking)
          }
        } label: {
          DetailLabel("Version \(appVersion)", updateText)
        }
        LabeledContent {
          Button("Replay Setup Guide") { OnboardingWindowController.shared.show() }
            .buttonStyle(.naqshBordered)
        } label: {
          DetailLabel("Setup guide", "Walk through setup again")
        }
      } header: {
        SettingsHeader("About")
      }
    }
    .settingsForm()
    .onAppear {
      browserOptions = BrowserOption.availableOptions()
      // Snap non-standard polling values to 30 s.
      if !Self.pollingOptions.contains(where: { $0.value == settings.pollingInterval }) {
        settings.pollingInterval = 30
      }
    }
  }

  private var updateText: String {
    switch updates.status {
    case .idle: return "Not checked yet"
    case .checking: return "Checking…"
    case .upToDate: return "Up to date"
    case .updateInitiated: return "An update is available"
    case .failed: return "Update check failed"
    }
  }

  private var appVersion: String {
    (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "–"
  }
}

// MARK: - Accounts

struct AccountsSettingsTab: View {
  @ObservedObject private var auth = AuthSession.shared
  @ObservedObject private var github = GitHubAccount.shared
  @State private var vercelInput = ""
  @State private var githubInput = ""
  @State private var showSignOutConfirmation = false

  var body: some View {
    Form {
      Section {
        if auth.status == .signedIn {
          LabeledContent {
            Button("Clear Token") { auth.signOut() }
              .buttonStyle(.naqshBordered)
          } label: {
            DetailLabel(auth.connectedAs.map { "Connected as \($0)" } ?? "Connected", "Token saved in Keychain")
          }
        } else {
          TokenEntry(
            placeholder: "Paste Vercel personal access token",
            text: $vercelInput,
            isValidating: auth.isConnecting,
            error: auth.connectError,
            linkTitle: "Create one on Vercel",
            linkURL: VercelEndpoints.accountTokensPage,
            save: { auth.connect(token: vercelInput) }
          )
        }
      } header: {
        SettingsHeader("Vercel", "Deploymentbar reads your deployments with one personal access token. It stays on this Mac.")
      }

      Section {
        if github.hasToken {
          LabeledContent {
            Button("Clear Token") { github.clear() }
              .buttonStyle(.naqshBordered)
          } label: {
            DetailLabel(github.login.map { "Connected as @\($0)" } ?? "Token saved", "Token saved in Keychain")
          }
        } else {
          TokenEntry(
            placeholder: "Paste GitHub personal access token",
            text: $githubInput,
            isValidating: github.isValidating,
            error: github.error,
            linkTitle: "Create one on GitHub",
            linkURL: GitHubEndpoints.newTokenPage,
            save: { github.connect(token: githubInput) }
          )
        }
      } header: {
        SettingsHeader("GitHub CI checks", "Optional. Shows lint, test and build status on each deployment. Needs the repo scope.")
      }

      if auth.status == .signedIn {
        Section {
          LabeledContent {
            Button("Sign Out") { showSignOutConfirmation = true }
              .buttonStyle(.naqshBordered)
          } label: {
            DetailLabel("Sign out", "Removes both tokens from this Mac")
          }
        } header: {
          SettingsHeader("Account")
        }
      }
    }
    .settingsForm()
    .onAppear { github.loadIfNeeded() }
    .onChange(of: auth.status) { _, newValue in
      if newValue == .signedIn { vercelInput = "" }
    }
    .onChange(of: github.hasToken) { _, hasToken in
      if hasToken { githubInput = "" }
    }
    .alert("Sign Out", isPresented: $showSignOutConfirmation) {
      Button("Cancel", role: .cancel) {}
      Button("Sign Out", role: .destructive) {
        github.clear()
        auth.signOut()
      }
    } message: {
      Text("Both tokens will be removed from this Mac.")
    }
  }
}

/// Secure field with a save button, an error line and a link to create a token.
private struct TokenEntry: View {
  let placeholder: String
  @Binding var text: String
  let isValidating: Bool
  let error: String?
  let linkTitle: String
  let linkURL: URL
  let save: () -> Void

  private var isEmpty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

  var body: some View {
    HStack(spacing: NaqshSpace.s) {
      SecureField(placeholder, text: $text, prompt: Text(placeholder))
        .labelsHidden()
        .textFieldStyle(.roundedBorder)
        .onSubmit { if !isEmpty { save() } }
      Button(isValidating ? "Verifying…" : "Save Token", action: save)
        .buttonStyle(.naqshProminent)
        .naqshDisabled(isValidating || isEmpty)
    }
    if let error {
      HStack(alignment: .firstTextBaseline, spacing: NaqshSpace.s) {
        StatusDot(.failed)
        Text(error).naqshText(.small).fixedSize(horizontal: false, vertical: true)
      }
    }
    HStack(spacing: 0) {
      Text("Need a token? ").naqshText(.small)
      Button {
        BrowserLauncher().open(url: linkURL)
      } label: {
        Text("\(linkTitle) ↗").naqshText(.small).underline()
      }
      .buttonStyle(.plain)
      .onHover { inside in inside ? NSCursor.pointingHand.push() : NSCursor.pop() }
    }
  }
}

// MARK: - Projects

struct ProjectsSettingsTab: View {
  @ObservedObject private var projectStore = ProjectStore.shared
  @ObservedObject private var settings = SettingsStore.shared

  var body: some View {
    Form {
      Section {
        if projectStore.isLoading {
          HStack(spacing: NaqshSpace.s) {
            ProgressView().controlSize(.small)
            Text("Loading projects…").naqshText(.small)
          }
        } else if let error = projectStore.error {
          HStack(spacing: NaqshSpace.s) {
            StatusDot(.failed)
            Text(error).naqshText(.small)
          }
        } else if projectStore.projects.isEmpty {
          Text("No projects found").naqshText(.small)
        } else {
          ForEach(projectStore.projects) { project in
            Toggle(isOn: binding(for: project.id)) {
              Text(project.name).naqshText(.body)
            }
            .toggleStyle(.checkbox)
          }
        }
      } header: {
        HStack(alignment: .top) {
          SettingsHeader("Monitor projects", "Leave everything unchecked to monitor every project.")
          Spacer()
          IconButton("arrow.clockwise", label: "Reload projects") { projectStore.refresh() }
        }
      }
    }
    .formStyle(.grouped)
    .frame(width: 480, height: min(560, 150 + CGFloat(max(projectStore.projects.count, 1)) * 38))
    .onAppear {
      if projectStore.projects.isEmpty { projectStore.refresh() }
    }
  }

  private func binding(for projectId: String) -> Binding<Bool> {
    Binding(
      get: { settings.selectedProjectIds.contains(projectId) },
      set: { isOn in
        if isOn { settings.selectedProjectIds.insert(projectId) } else { settings.selectedProjectIds.remove(projectId) }
      }
    )
  }
}

// MARK: - Notifications

struct NotificationsSettingsTab: View {
  @ObservedObject private var settings = SettingsStore.shared
  @ObservedObject private var github = GitHubAccount.shared

  var body: some View {
    Form {
      Section {
        Toggle("Notify on ready", isOn: $settings.notifyOnReady)
        Toggle("Notify on failed", isOn: $settings.notifyOnFailed)
      } header: {
        SettingsHeader("Deployments", "Choose which events show a notification.")
      }

      Section {
        Toggle("Notify on checks passed", isOn: $settings.notifyOnChecksPassed)
          .naqshDisabled(!github.hasToken)
        Toggle("Notify on checks failed", isOn: $settings.notifyOnChecksFailed)
          .naqshDisabled(!github.hasToken)
      } header: {
        SettingsHeader("CI checks", "Needs a GitHub token in Accounts.")
      }
    }
    .settingsForm()
    .onAppear { github.loadIfNeeded() }
  }
}

// MARK: - Shared pieces

/// Section header: title over a one-line subtitle, both ink.
struct SettingsHeader: View {
  let title: String
  let subtitle: String?

  init(_ title: String, _ subtitle: String? = nil) {
    self.title = title
    self.subtitle = subtitle
  }

  var body: some View {
    VStack(alignment: .leading, spacing: NaqshSpace.xs) {
      Text(title).naqshText(.title)
      if let subtitle {
        Text(subtitle).naqshText(.small).fixedSize(horizontal: false, vertical: true)
      }
    }
  }
}

/// Row label with a small detail line under it.
struct DetailLabel: View {
  let title: String
  let detail: String

  init(_ title: String, _ detail: String) {
    self.title = title
    self.detail = detail
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(title).naqshText(.body)
      Text(detail).naqshText(.small)
    }
  }
}

extension View {
  /// Grouped form sized to its content, 480 wide, switches for toggles.
  func settingsForm() -> some View {
    formStyle(.grouped)
      .toggleStyle(.switch)
      .scrollDisabled(true)
      .frame(width: 480)
      .fixedSize(horizontal: false, vertical: true)
  }
}
