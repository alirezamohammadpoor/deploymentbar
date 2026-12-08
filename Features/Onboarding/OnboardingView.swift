import AppKit
import NaqshViews
import SwiftUI

/// First-run setup guide: six steps, a step readout at the top, Back and actions at the bottom.
struct OnboardingView: View {
  enum Step: Int, CaseIterable {
    case welcome, connect, github, projects, notifications, done
  }

  let onClose: () -> Void
  let openSettings: () -> Void

  @State private var step: Step
  @ObservedObject private var auth = AuthSession.shared
  @ObservedObject private var github = GitHubAccount.shared
  @ObservedObject private var settings = SettingsStore.shared
  @ObservedObject private var projectStore = ProjectStore.shared

  @State private var patInput = ""
  @State private var githubInput = ""

  init(step: Step = .welcome, onClose: @escaping () -> Void, openSettings: @escaping () -> Void) {
    self._step = State(initialValue: step)
    self.onClose = onClose
    self.openSettings = openSettings
  }

  static let width: CGFloat = 520
  static let height: CGFloat = 500

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      VStack(alignment: .leading, spacing: NaqshSpace.xs) {
        Text("Setup").naqshText(.meta)
        Readout("\(step.rawValue + 1)", unit: "of \(Step.allCases.count)")
      }
      .padding(.bottom, NaqshSpace.xl)

      VStack(alignment: .leading, spacing: NaqshSpace.l) {
        VStack(alignment: .leading, spacing: NaqshSpace.xs) {
          HStack(spacing: NaqshSpace.s) {
            Text(title).naqshText(.title)
            if step == .github { Chip("Optional") }
          }
          if let body = bodyText {
            Text(body).naqshText(.small).fixedSize(horizontal: false, vertical: true)
          }
        }
        content
      }
      .frame(maxWidth: .infinity, alignment: .leading)

      Spacer(minLength: NaqshSpace.l)
      navBar
    }
    .padding(NaqshSpace.xl)
    .frame(width: Self.width, height: Self.height)
    .background(NaqshColor.paper)
    .naqshStyle()
    .naqshAnimation(value: step)
    .onAppear { github.loadIfNeeded() }
    .onChange(of: auth.status) { _, newValue in
      if newValue == .signedIn, step == .connect {
        patInput = ""
        // Let "Connected as …" register before moving on.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
          if step == .connect { advance() }
        }
      }
    }
    .onChange(of: github.hasToken) { _, hasToken in
      if hasToken { githubInput = "" }
    }
  }

  // MARK: - Copy

  private var title: String {
    switch step {
    case .welcome: return "Welcome to Deploymentbar"
    case .connect: return "Add your Vercel token"
    case .github: return "Add a GitHub token for CI checks"
    case .projects: return "Pick projects to monitor"
    case .notifications: return "Notifications and polling"
    case .done: return "You're all set"
    }
  }

  private var bodyText: String? {
    switch step {
    case .welcome: return "Watch every Vercel deployment from your menu bar."
    case .connect: return "Deploymentbar reads your deployments with one personal access token. Create one, paste it below. It stays on this Mac."
    case .github: return "Shows lint, test and build status on each deployment. Skip it and add one later in Settings."
    case .projects: return "Choose which projects appear, or leave them all selected to watch everything."
    case .notifications: return "Get a notification when a deploy finishes, and choose how often Deploymentbar checks."
    case .done: return nil
    }
  }

  // MARK: - Content

  @ViewBuilder
  private var content: some View {
    switch step {
    case .welcome:
      checklist([
        "See what is building, ready or failed",
        "Copy an error or open the build log in one click",
        "Get a notification when a deploy finishes",
      ])
    case .connect:
      tokenStep(
        createTitle: "Create token on Vercel",
        url: VercelEndpoints.accountTokensPage,
        placeholder: "Paste Vercel token",
        text: $patInput,
        connected: auth.status == .signedIn ? (auth.connectedAs.map { "Connected as \($0)" } ?? "Connected") : nil,
        isValidating: auth.isConnecting,
        error: auth.connectError,
        connect: { auth.connect(token: patInput) }
      )
    case .github:
      tokenStep(
        createTitle: "Create token on GitHub",
        url: GitHubEndpoints.newTokenPage,
        placeholder: "Paste GitHub token",
        text: $githubInput,
        connected: github.hasToken ? (github.login.map { "Connected as @\($0)" } ?? "Token saved") : nil,
        isValidating: github.isValidating,
        error: github.error,
        connect: { github.connect(token: githubInput) }
      )
    case .projects:
      projectsCard
    case .notifications:
      card {
        switchRow("Notify on ready", isOn: $settings.notifyOnReady)
        switchRow("Notify on failed", isOn: $settings.notifyOnFailed)
        HStack {
          Text("Polling interval").naqshText(.body)
          Spacer()
          PopUpMenu(title: "Polling interval", options: GeneralSettingsTab.pollingOptions, selection: $settings.pollingInterval)
        }
      }
    case .done:
      checklist([
        "Find Deploymentbar in your menu bar",
        "Right-click a failed deploy, then Copy Error",
        "Open Settings any time to change this",
      ])
    }
  }

  private func checklist(_ items: [String]) -> some View {
    VStack(alignment: .leading, spacing: NaqshSpace.s) {
      ForEach(items, id: \.self) { item in
        HStack(spacing: NaqshSpace.s) {
          Image(systemName: "checkmark")
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(NaqshColor.ink)
            .accessibilityHidden(true)
          Text(item).naqshText(.small)
        }
      }
    }
  }

  @ViewBuilder
  private func tokenStep(
    createTitle: String,
    url: URL,
    placeholder: String,
    text: Binding<String>,
    connected: String?,
    isValidating: Bool,
    error: String?,
    connect: @escaping () -> Void
  ) -> some View {
    if let connected {
      HStack(spacing: NaqshSpace.s) {
        StatusDot(.ok)
        Text(connected).naqshText(.body)
        Spacer(minLength: 0)
      }
      .padding(.horizontal, NaqshSpace.m)
      .frame(minHeight: 36)
      .background(RoundedRectangle(cornerRadius: NaqshSpace.cardRadius).fill(NaqshColor.well))
    } else {
      VStack(alignment: .leading, spacing: NaqshSpace.s) {
        Button(createTitle) { BrowserLauncher().open(url: url) }
          .buttonStyle(.naqshBordered)
        Button {
          NSPasteboard.general.clearContents()
          NSPasteboard.general.setString(url.absoluteString, forType: .string)
        } label: {
          Text("Didn't open? Copy link").naqshText(.small).underline()
        }
        .buttonStyle(.plain)
      }
      let isEmpty = text.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      HStack(spacing: NaqshSpace.s) {
        SecureField(placeholder, text: text, prompt: Text(placeholder))
          .labelsHidden()
          .textFieldStyle(.roundedBorder)
          .onSubmit { if !isEmpty { connect() } }
        Button(isValidating ? "Verifying…" : "Connect", action: connect)
          .buttonStyle(.naqshBordered)
          .naqshDisabled(isValidating || isEmpty)
      }
      if let error {
        HStack(alignment: .firstTextBaseline, spacing: NaqshSpace.s) {
          StatusDot(.failed)
          Text(error).naqshText(.small).fixedSize(horizontal: false, vertical: true)
        }
      }
    }
  }

  private var projectsCard: some View {
    card {
      if projectStore.isLoading {
        HStack(spacing: NaqshSpace.s) {
          ProgressView().controlSize(.small)
          Text("Loading projects…").naqshText(.small)
        }
      } else if projectStore.projects.isEmpty {
        Text(projectStore.error ?? "No projects found").naqshText(.small)
      } else {
        ScrollView {
          VStack(alignment: .leading, spacing: NaqshSpace.s) {
            ForEach(projectStore.projects) { project in
              Toggle(isOn: binding(for: project.id)) {
                Text(project.name).naqshText(.body)
              }
              .toggleStyle(.checkbox)
            }
          }
          .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxHeight: 180)
      }
    }
    .onAppear { if projectStore.projects.isEmpty { projectStore.refresh() } }
  }

  private func switchRow(_ title: String, isOn: Binding<Bool>) -> some View {
    HStack {
      Text(title).naqshText(.body)
      Spacer()
      Toggle(title, isOn: isOn).labelsHidden().toggleStyle(.switch).controlSize(.small)
    }
  }

  private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: NaqshSpace.m) {
      content()
    }
    .padding(NaqshSpace.m)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(RoundedRectangle(cornerRadius: NaqshSpace.cardRadius).fill(NaqshColor.well))
  }

  // MARK: - Nav

  private var navBar: some View {
    HStack(spacing: NaqshSpace.s) {
      if step != .welcome {
        Button("Back", action: back)
          .buttonStyle(.plain)
          .font(NaqshType.body.font)
          .foregroundStyle(NaqshColor.ink)
      }
      Spacer()
      switch step {
      case .welcome:
        Button("Get started", action: advance).buttonStyle(.naqshProminent)
      case .github:
        Button("Skip this step", action: advance).buttonStyle(.naqshBordered)
        Button("Next", action: advance).buttonStyle(.naqshProminent)
      case .done:
        Button("Open Settings", action: openSettings).buttonStyle(.naqshBordered)
        Button("Finish", action: finish).buttonStyle(.naqshProminent)
      default:
        Button("Next", action: advance).buttonStyle(.naqshProminent)
      }
    }
  }

  // MARK: - Actions

  private func advance() {
    guard let next = Step(rawValue: step.rawValue + 1) else { finish(); return }
    step = next
  }

  private func back() {
    guard let prev = Step(rawValue: step.rawValue - 1) else { return }
    step = prev
  }

  private func finish() {
    settings.hasCompletedOnboarding = true
    onClose()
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
