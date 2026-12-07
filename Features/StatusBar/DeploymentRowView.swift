import AppKit
import NaqshViews
import SwiftUI

/// One deployment: dot, project, state and time, then "commit · branch". Tap expands to a meta
/// line and a grid of action tiles. Right-click keeps the native menu.
struct DeploymentRowView: View {
  let deployment: Deployment
  let checkStatus: AggregateCheckStatus?
  let failingChecks: [FailingCheckInfo]
  let ciSteps: [CIStep]
  let isExpanded: Bool
  let isFocused: Bool
  let onToggleExpand: () -> Void
  let openURL: (URL) -> Void
  let onRefresh: () -> Void

  @State private var isHovered = false
  @State private var copiedURL = false
  @State private var showRedeployAlert = false
  @State private var showRollbackAlert = false
  @State private var isRedeploying = false
  @State private var isRollingBack = false
  @State private var actionError: String?
  @State private var isCopyingError = false
  @State private var didCopyError = false

  private static let indent = NaqshSpace.s * 2
  private static let gridColumns = Array(repeating: GridItem(.flexible(), spacing: NaqshSpace.s), count: 3)

  private var canCopyError: Bool {
    deployment.state == .error || checkStatus == .failed
  }

  var body: some View {
    VStack(alignment: .leading, spacing: NaqshSpace.xs) {
      collapsedContent
      if isExpanded {
        expandedContent
          .padding(.top, NaqshSpace.xs)
          .transition(.opacity)
      }
    }
    .padding(.vertical, 6)
    .padding(.horizontal, NaqshSpace.s)
    .background(
      RoundedRectangle(cornerRadius: NaqshSpace.innerRadius)
        .fill((isHovered || isFocused) && !isExpanded ? NaqshColor.well : .clear)
    )
    .padding(.horizontal, -NaqshSpace.s)
    .contentShape(Rectangle())
    .onTapGesture(perform: onToggleExpand)
    .onHover { isHovered = $0 }
    .accessibilityElement(children: .contain)
    .accessibilityAddTraits(.isButton)
    .contextMenu { contextMenu }
    .alert("Redeploy", isPresented: $showRedeployAlert) {
      Button("Cancel", role: .cancel) {}
      Button("Redeploy") { performRedeploy() }
    } message: {
      Text("Are you sure you want to redeploy \(deployment.projectName)?")
    }
    .alert("Rollback", isPresented: $showRollbackAlert) {
      Button("Cancel", role: .cancel) {}
      Button("Rollback", role: .destructive) { performRollback() }
    } message: {
      Text("Are you sure you want to rollback \(deployment.projectName) to this deployment?")
    }
    .alert("Error", isPresented: Binding(get: { actionError != nil }, set: { if !$0 { actionError = nil } })) {
      Button("OK") { actionError = nil }
    } message: {
      Text(actionError ?? "")
    }
  }

  // MARK: - Collapsed

  private var collapsedContent: some View {
    VStack(alignment: .leading, spacing: 2) {
      HStack(spacing: NaqshSpace.s) {
        StatusDot(dotStatus)
        Text(deployment.projectName).naqshText(.body).lineLimit(1).layoutPriority(1)
        Text(stateLabel).naqshText(.meta).lineLimit(1)
        Spacer(minLength: NaqshSpace.s)
        TimelineView(.periodic(from: .now, by: 30)) { context in
          Text(RelativeTimeFormatter.ago(deployment.createdAt, now: context.date))
            .naqshText(.small)
            .monospacedDigit()
            .lineLimit(1)
        }
        .fixedSize()
      }
      Text(subtitle)
        .naqshText(.meta)
        .lineLimit(isExpanded ? 3 : 1)
        .padding(.leading, Self.indent)
    }
  }

  private var dotStatus: NaqshStatus {
    switch deployment.state {
    case .building, .queued: return .warning
    case .ready: return .ok
    case .error: return .failed
    case .canceled: return .idle
    }
  }

  private var stateLabel: String {
    switch deployment.state {
    case .building: return "Building"
    case .queued: return "Queued"
    case .error: return "Error"
    case .canceled: return "Canceled"
    case .ready: return targetLabel
    }
  }

  private var targetLabel: String {
    let target = deployment.target?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
    if target.isEmpty || target == "preview" { return "Preview" }
    return target.capitalized
  }

  private var subtitle: String {
    let message = deployment.commitMessage?
      .components(separatedBy: .newlines).first?
      .trimmingCharacters(in: .whitespaces)
    return [message?.isEmpty == false ? message : "No commit message", deployment.branch]
      .compactMap { $0 }
      .joined(separator: " · ")
  }

  // MARK: - Expanded

  private var expandedContent: some View {
    VStack(alignment: .leading, spacing: NaqshSpace.s) {
      Text(detailLine).naqshText(.meta).lineLimit(2)
      LazyVGrid(columns: Self.gridColumns, spacing: NaqshSpace.s) {
        if canCopyError {
          ActionTile(
            symbol: didCopyError ? "checkmark" : "exclamationmark.triangle",
            title: didCopyError ? "Copied" : (isCopyingError ? "Copying…" : "Copy Error"),
            action: copyError
          )
        }
        ActionTile(symbol: copiedURL ? "checkmark" : "doc.on.doc", title: copiedURL ? "Copied" : "Copy URL", action: copyDeploymentURL)
          .naqshDisabled(deployment.url == nil)
        if let url = previewURL {
          ActionTile(symbol: "globe", title: "Browser") { openURL(url) }
        }
        if let url = vercelDashboardURL {
          ActionTile(symbol: "arrow.up.right", title: "Vercel") { openURL(url) }
        }
        if let prURL = deployment.prURL, let prId = deployment.prId {
          ActionTile(symbol: "arrow.triangle.pull", title: "PR #\(prId)") { openURL(prURL) }
        }
        ActionTile(symbol: "arrow.clockwise", title: isRedeploying ? "Deploying…" : "Redeploy") {
          showRedeployAlert = true
        }
        .naqshDisabled(isRedeploying)
      }
    }
  }

  /// "Production · release · by ali · built in 48 s", plus CI state when GitHub checks exist.
  private var detailLine: String {
    var parts: [String] = [targetLabel]
    if let branch = deployment.branch { parts.append(branch) }
    if let author = deployment.commitAuthor { parts.append("by \(author)") }
    if let duration = deployment.buildDuration { parts.append("built in \(RelativeTimeFormatter.duration(duration))") }
    if let checks = checksText { parts.append(checks) }
    return parts.joined(separator: " · ")
  }

  private var checksText: String? {
    if let running = ciSteps.first(where: { $0.status == .running }), running.id != "deploy" {
      return "\(stepVerb(running.name))…"
    }
    switch checkStatus {
    case .running: return "checks running"
    case .passed: return "checks passed"
    case .failed: return "checks failed"
    case .some(.none), nil: return nil
    }
  }

  /// Human verb for a check name (lint → "Linting", test → "Testing", …).
  private func stepVerb(_ name: String) -> String {
    let n = name.lowercased()
    if n.contains("lint") { return "Linting" }
    if n.contains("type") || n.contains("tsc") { return "Type-checking" }
    if n.contains("test") { return "Testing" }
    if n.contains("build") { return "Building" }
    return name
  }

  // MARK: - Context menu (native)

  @ViewBuilder
  private var contextMenu: some View {
    Button("Copy Deploy URL", action: copyDeploymentURL)
    if let sha = deployment.shortCommitSha {
      Button("Copy Commit Hash (\(sha))", action: copyCommitHash)
    }
    Divider()
    if let url = vercelDashboardURL {
      Button("Open in Vercel") { openURL(url) }
    }
    if let url = previewURL {
      Button("Open Preview URL") { openURL(url) }
    }
    if let prURL = deployment.prURL {
      Button("Open PR in GitHub") { openURL(prURL) }
    }
    Divider()
    if canCopyError {
      Button(isCopyingError ? "Copying…" : "Copy Error", action: copyError)
        .disabled(isCopyingError)
    }
    Button("View Build Log", action: viewBuildLog)
    Divider()
    Button("Redeploy…") { showRedeployAlert = true }
      .disabled(isRedeploying)
    if deployment.target == "production" && deployment.state == .ready {
      Button("Rollback to Previous…", role: .destructive) { showRollbackAlert = true }
        .disabled(isRollingBack)
    }
  }

  private func viewBuildLog() {
    BuildLogWindowController.shared.showLogs(for: deployment, openURL: openURL)
  }

  // MARK: - Helpers

  private var vercelDashboardURL: URL? {
    guard let urlString = deployment.inspectorUrl, !urlString.isEmpty else { return nil }
    return URL(string: urlString)
  }

  private var previewURL: URL? {
    guard let urlString = deployment.url, !urlString.isEmpty else { return nil }
    return URL(string: urlString.hasPrefix("http") ? urlString : "https://\(urlString)")
  }

  private func copyDeploymentURL() {
    guard let url = previewURL else { return }
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(url.absoluteString, forType: .string)
    copiedURL = true
    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { copiedURL = false }
  }

  private func copyCommitHash() {
    guard let sha = deployment.commitSha else { return }
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(sha, forType: .string)
  }

  // MARK: - Copy Error

  private func copyError() {
    guard !isCopyingError else { return }
    isCopyingError = true
    actionError = nil

    Task { @MainActor in
      var buildLogTail: [LogLine]?
      var buildLogError: String?

      if deployment.state == .error {
        do {
          let (client, teamId) = try APIClientFactory.create()
          let allLines = try await client.fetchDeploymentEvents(
            deploymentId: deployment.id,
            teamId: teamId
          )
          let limit = SettingsStore.shared.defaultLogLines
          buildLogTail = Array(allLines.suffix(limit))
        } catch let apiError as APIError {
          buildLogError = apiError.userMessage
        } catch {
          buildLogError = "Failed to fetch logs"
        }
      }

      let prompt = ErrorPromptBuilder.build(
        deployment: deployment,
        buildLogTail: buildLogTail,
        buildLogError: buildLogError,
        failingChecks: failingChecks
      )

      NSPasteboard.general.clearContents()
      NSPasteboard.general.setString(prompt, forType: .string)

      isCopyingError = false
      didCopyError = true
      DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
        didCopyError = false
      }
    }
  }

  // MARK: - Redeploy / Rollback

  private func performRedeploy() {
    guard !isRedeploying else { return }
    isRedeploying = true
    actionError = nil

    Task {
      do {
        let (client, teamId) = try APIClientFactory.create()

        guard let branch = deployment.branch else {
          throw APIError.invalidResponse
        }

        let gitSource = GitDeploymentSource(
          type: "github",
          ref: branch,
          repoId: ""
        )

        _ = try await client.createDeployment(
          name: deployment.projectName,
          target: deployment.target,
          gitSource: gitSource,
          teamId: teamId
        )

        await MainActor.run {
          isRedeploying = false
          onRefresh()
        }
      } catch let error as APIError {
        await MainActor.run {
          isRedeploying = false
          actionError = error.userMessage
        }
      } catch {
        await MainActor.run {
          isRedeploying = false
          actionError = "Redeploy failed"
        }
      }
    }
  }

  private func performRollback() {
    guard !isRollingBack else { return }
    guard let projectId = deployment.projectId else { return }
    isRollingBack = true
    actionError = nil

    Task {
      do {
        let (client, teamId) = try APIClientFactory.create()

        try await client.rollbackProject(
          projectId: projectId,
          deploymentId: deployment.id,
          teamId: teamId
        )

        await MainActor.run {
          isRollingBack = false
          onRefresh()
        }
      } catch let error as APIError {
        await MainActor.run {
          isRollingBack = false
          actionError = error.userMessage
        }
      } catch {
        await MainActor.run {
          isRollingBack = false
          actionError = "Rollback failed"
        }
      }
    }
  }
}

// MARK: - Action tile

/// Grid tile in the expanded row: SF Symbol over a meta label on a well.
private struct ActionTile: View {
  let symbol: String
  let title: String
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      VStack(spacing: NaqshSpace.xs) {
        Image(systemName: symbol)
          .font(.system(size: 14, weight: .semibold))
          .contentTransition(.symbolEffect(.replace))
        Text(title).naqshText(.meta).lineLimit(1)
      }
      .foregroundStyle(NaqshColor.ink)
      .frame(maxWidth: .infinity, minHeight: 56)
      .background(RoundedRectangle(cornerRadius: NaqshSpace.innerRadius).fill(NaqshColor.well))
      .contentShape(RoundedRectangle(cornerRadius: NaqshSpace.innerRadius))
    }
    .buttonStyle(.plain)
    .accessibilityLabel(title)
  }
}
