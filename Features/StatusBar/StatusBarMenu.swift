import AppKit
import NaqshViews
import SwiftUI

enum EnvironmentFilter: String, CaseIterable {
  case all
  case production
  case preview

  var title: String {
    switch self {
    case .all: return "All"
    case .production: return "Production"
    case .preview: return "Preview"
    }
  }
}

/// Popover root on the Naqsh scaffold: building count, filters, deployment rows, menu footer.
struct StatusBarMenu: View {
  @ObservedObject var store: DeploymentStore
  @ObservedObject var refreshStatusStore: RefreshStatusStore
  let openURL: (URL) -> Void
  let refreshNow: () -> Void
  let openSettings: () -> Void
  /// Offscreen snapshots can't lay out ScrollView children; true renders the
  /// row list unscrolled. Never set in the app itself.
  var renderWithoutScroll = false

  @ObservedObject private var authSession = AuthSession.shared
  @ObservedObject private var networkMonitor = NetworkMonitor.shared
  @ObservedObject private var projectStore = ProjectStore.shared
  @ObservedObject private var settings = SettingsStore.shared
  @State private var filter: EnvironmentFilter = .all
  @State private var selectedMenuProjectIds: Set<String> = []
  @State private var expandedDeploymentId: String?
  @State private var focusedDeploymentId: String?

  init(
    store: DeploymentStore,
    refreshStatusStore: RefreshStatusStore,
    openURL: @escaping (URL) -> Void,
    refreshNow: @escaping () -> Void,
    openSettings: @escaping () -> Void,
    renderWithoutScroll: Bool = false,
    expandedDeploymentId: String? = nil
  ) {
    self.store = store
    self.refreshStatusStore = refreshStatusStore
    self.openURL = openURL
    self.refreshNow = refreshNow
    self.openSettings = openSettings
    self.renderWithoutScroll = renderWithoutScroll
    self._expandedDeploymentId = State(initialValue: expandedDeploymentId)
  }

  private var isSignedIn: Bool { authSession.status == .signedIn }
  private var status: RefreshStatus { refreshStatusStore.status }
  private var isLoading: Bool { store.deployments.isEmpty && status.lastRefresh == nil && !status.isStale }
  private var hasFailed: Bool { store.deployments.isEmpty && status.isStale && status.lastRefresh == nil }

  var body: some View {
    Group {
      if isSignedIn {
        PopoverScaffold {
          header
        } content: {
          content
        } footer: {
          footer
        }
      } else {
        VStack(alignment: .leading, spacing: 0) {
          signedOutView
          SectionDivider()
          footer
        }
        .padding(NaqshSpace.popoverPadding)
        .frame(width: NaqshSpace.popoverWidth, alignment: .leading)
        .naqshStyle()
      }
    }
    .naqshAnimation(value: expandedDeploymentId)
    .naqshAnimation(value: filter)
    .onKeyPress(keys: [.upArrow]) { _ in navigate(by: -1); return .handled }
    .onKeyPress(keys: [.downArrow]) { _ in navigate(by: 1); return .handled }
    .onKeyPress(keys: [.return, .space]) { _ in toggleExpandFocused(); return .handled }
    .onKeyPress(keys: [.escape]) { _ in handleEscape() }
  }

  // MARK: - Header

  private var header: some View {
    VStack(alignment: .leading, spacing: NaqshSpace.m) {
      VStack(alignment: .leading, spacing: NaqshSpace.s) {
        Readout(readoutValue, unit: "building", caption: "Vercel") {
          IconButton("arrow.clockwise", label: "Refresh", action: performRefresh)
        }
        TimelineView(.periodic(from: .now, by: 30)) { context in
          Text(metaText(now: context.date)).naqshText(.meta)
        }
      }

      NaqshSegmented(EnvironmentFilter.allCases, selection: $filter) { .text($0.title) }
        .accessibilityLabel("Environment")

      if !availableProjects.isEmpty {
        Row("Project") {
          projectMenu
        }
      }
    }
  }

  private var readoutValue: String {
    if isLoading || hasFailed { return "–" }
    return String(store.deployments.filter { $0.state == .building || $0.state == .queued }.count)
  }

  private func metaText(now: Date) -> String {
    if isLoading { return "Waiting for first refresh" }
    if !networkMonitor.isConnected {
      let updated = status.lastRefresh.map { RelativeTimeFormatter.ago($0, now: now) } ?? "a while ago"
      return "Updated \(updated), showing last known state"
    }
    if status.isStale {
      let failed = status.lastFailure.map { " " + RelativeTimeFormatter.ago($0, now: now) } ?? ""
      return "Update failed\(failed)"
    }
    if let production = store.deployments.first(where: { $0.target == "production" && $0.state == .ready }) {
      return "Last production deploy \(RelativeTimeFormatter.ago(production.readyAt ?? production.createdAt, now: now))"
    }
    return "Updated \(status.lastRefresh.map { RelativeTimeFormatter.ago($0, now: now) } ?? "just now")"
  }

  private var projectMenu: some View {
    Menu {
      Toggle("All Projects", isOn: Binding(
        get: { selectedMenuProjectIds.isEmpty },
        set: { if $0 { selectedMenuProjectIds = [] } }
      ))
      Divider()
      ForEach(availableProjects) { project in
        Toggle(project.name, isOn: Binding(
          get: { selectedMenuProjectIds.contains(project.id) },
          set: { isOn in
            if isOn { selectedMenuProjectIds.insert(project.id) } else { selectedMenuProjectIds.remove(project.id) }
          }
        ))
      }
    } label: {
      PopUpLabel(projectFilterLabel)
    }
    .menuStyle(.button)
    .buttonStyle(.plain)
    .menuIndicator(.hidden)
    .fixedSize()
    .accessibilityLabel("Project")
  }

  // MARK: - Content

  @ViewBuilder
  private var content: some View {
    if isLoading {
      skeleton
    } else if hasFailed {
      errorState
    } else {
      VStack(alignment: .leading, spacing: NaqshSpace.s) {
        if !networkMonitor.isConnected { offlineBanner }
        if filteredDeployments.isEmpty {
          emptyState
        } else if renderWithoutScroll {
          rowList
        } else {
          ViewThatFits(in: .vertical) {
            rowList
            ScrollView { rowList }.scrollIndicators(.automatic)
          }
          .frame(maxHeight: 420)
        }
      }
    }
  }

  private var rowList: some View {
    VStack(alignment: .leading, spacing: 0) {
      ForEach(filteredDeployments) { deployment in
        DeploymentRowView(
          deployment: deployment,
          checkStatus: store.checkStatuses[deployment.id],
          failingChecks: store.failingChecks[deployment.id] ?? [],
          ciSteps: CIStep.pipeline(
            checks: store.checkRuns[deployment.id] ?? [],
            deployState: deployment.state
          ),
          isExpanded: expandedDeploymentId == deployment.id,
          isFocused: focusedDeploymentId == deployment.id,
          onToggleExpand: { toggleExpand(for: deployment.id) },
          openURL: openURL,
          onRefresh: performRefresh
        )
      }
    }
  }

  private var skeleton: some View {
    VStack(alignment: .leading, spacing: 0) {
      ForEach(0..<4, id: \.self) { _ in SkeletonRowView() }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Loading deployments")
  }

  private var offlineBanner: some View {
    HStack(spacing: NaqshSpace.s) {
      Image(systemName: "wifi.slash").font(.system(size: 11, weight: .semibold))
      Text("No internet connection").naqshText(.small)
      Spacer(minLength: 0)
    }
    .foregroundStyle(NaqshColor.ink)
    .padding(.horizontal, NaqshSpace.s)
    .frame(minHeight: NaqshSpace.rowHeight)
    .background(RoundedRectangle(cornerRadius: NaqshSpace.innerRadius).fill(NaqshColor.well))
  }

  private var emptyState: some View {
    VStack(spacing: NaqshSpace.xs) {
      Image(systemName: "folder")
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(NaqshColor.ink)
        .padding(.bottom, NaqshSpace.xs)
        .accessibilityHidden(true)
      Text("No deployments found").naqshText(.body)
      Text("Deploy a project to see it here").naqshText(.small)
    }
    .multilineTextAlignment(.center)
    .frame(maxWidth: .infinity)
    .padding(.vertical, NaqshSpace.l)
  }

  private var errorState: some View {
    VStack(spacing: NaqshSpace.xs) {
      HStack(spacing: NaqshSpace.s) {
        StatusDot(.failed)
        Text("Couldn't reach Vercel").naqshText(.body)
      }
      Text(status.error ?? "Something went wrong").naqshText(.small).lineLimit(3)
      Button("Retry", action: performRefresh)
        .buttonStyle(.naqshBordered)
        .padding(.top, NaqshSpace.s)
    }
    .multilineTextAlignment(.center)
    .frame(maxWidth: .infinity)
    .padding(.vertical, NaqshSpace.l)
  }

  private var signedOutView: some View {
    VStack(spacing: NaqshSpace.xs) {
      Image(systemName: "key")
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(NaqshColor.ink)
        .padding(.bottom, NaqshSpace.xs)
        .accessibilityHidden(true)
      Text("Connect your Vercel account").naqshText(.title)
      Text("Add a personal access token to start monitoring your deployments.")
        .naqshText(.small)
        .fixedSize(horizontal: false, vertical: true)
      Button("Open Setup") { OnboardingWindowController.shared.show() }
        .buttonStyle(.naqshProminent)
        .padding(.top, NaqshSpace.s)
    }
    .multilineTextAlignment(.center)
    .frame(maxWidth: .infinity)
    .padding(.vertical, NaqshSpace.s)
  }

  // MARK: - Footer

  private var footer: some View {
    VStack(alignment: .leading, spacing: 0) {
      AppearanceRow()
      FooterRow("Refresh", shortcut: "⌘R", action: performRefresh)
        .keyboardShortcut("r")
        .naqshDisabled(!isSignedIn)
      FooterRow("Settings…", shortcut: "⌘,", action: openSettings)
        .keyboardShortcut(",")
      FooterRow("Quit Deploymentbar", shortcut: "⌘Q") { NSApp.terminate(nil) }
        .keyboardShortcut("q")
    }
  }

  // MARK: - Filtering

  private var filteredDeployments: [Deployment] {
    var deployments: [Deployment]
    switch filter {
    case .all: deployments = store.deployments
    case .production: deployments = store.deployments.filter { $0.target == "production" }
    case .preview: deployments = store.deployments.filter { $0.target != "production" }
    }
    if !selectedMenuProjectIds.isEmpty {
      deployments = deployments.filter { d in
        guard let pid = d.projectId else { return true }
        return selectedMenuProjectIds.contains(pid)
      }
    }
    return deployments
  }

  private var availableProjects: [Project] {
    // Monitored projects only; all of them when none are picked (or the picks no longer exist).
    let monitored = projectStore.projects.filter { settings.selectedProjectIds.contains($0.id) }
    return monitored.isEmpty ? projectStore.projects : monitored
  }

  private var projectFilterLabel: String {
    if selectedMenuProjectIds.isEmpty { return "All projects" }
    if selectedMenuProjectIds.count == 1,
       let pid = selectedMenuProjectIds.first,
       let project = projectStore.projects.first(where: { $0.id == pid }) {
      return project.name
    }
    return "\(selectedMenuProjectIds.count) projects"
  }

  // MARK: - Actions

  private func performRefresh() {
    guard !refreshStatusStore.status.isRefreshing else { return }
    refreshNow()
  }

  private func toggleExpand(for id: String) {
    expandedDeploymentId = expandedDeploymentId == id ? nil : id
  }

  private func navigate(by step: Int) {
    let deployments = filteredDeployments
    guard !deployments.isEmpty else { return }
    if let current = focusedDeploymentId,
       let index = deployments.firstIndex(where: { $0.id == current }),
       deployments.indices.contains(index + step) {
      focusedDeploymentId = deployments[index + step].id
    } else {
      focusedDeploymentId = step > 0 ? deployments.first?.id : deployments.last?.id
    }
  }

  private func toggleExpandFocused() {
    guard let focused = focusedDeploymentId else {
      focusedDeploymentId = filteredDeployments.first?.id
      return
    }
    toggleExpand(for: focused)
  }

  /// First escape collapses, second clears focus, third closes the popover.
  private func handleEscape() -> KeyPress.Result {
    if expandedDeploymentId != nil {
      expandedDeploymentId = nil
      return .handled
    }
    if focusedDeploymentId != nil {
      focusedDeploymentId = nil
      return .handled
    }
    return .ignored
  }
}
