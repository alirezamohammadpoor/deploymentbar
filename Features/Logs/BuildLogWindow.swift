import AppKit
import NaqshViews
import SwiftUI

/// Build log for one deployment: header, search and tools, then Geist Mono lines.
struct BuildLogWindow: View {
  let projectName: String
  let commitSha: String?
  let openURL: (URL) -> Void

  @StateObject private var viewModel: BuildLogViewModel

  @State private var searchText = ""
  @State private var currentMatch = 0
  @State private var autoScroll = true
  @State private var scrollTarget: LogLine.ID?

  init(
    deploymentId: String,
    projectName: String,
    commitSha: String? = nil,
    openURL: @escaping (URL) -> Void,
    previewLines: [LogLine]? = nil,
    initialSearch: String = ""
  ) {
    self._searchText = State(initialValue: initialSearch)
    self.projectName = projectName
    self.commitSha = commitSha
    self.openURL = openURL
    self._viewModel = StateObject(wrappedValue: BuildLogViewModel(deploymentId: deploymentId, previewLines: previewLines))
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      VStack(alignment: .leading, spacing: NaqshSpace.m) {
        header
        toolbar
      }
      .padding(NaqshSpace.m)

      Divider()

      Group {
        if viewModel.isLoading && viewModel.logLines.isEmpty {
          loadingView
        } else if let error = viewModel.error {
          errorView(error)
        } else if viewModel.logLines.isEmpty {
          emptyView
        } else {
          logContentView
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .frame(minWidth: 480, idealWidth: 640, minHeight: 320, idealHeight: 520)
    .background(NaqshColor.paper)
    .naqshStyle()
    .task { await viewModel.fetchLogsIfNeeded() }
  }

  // MARK: - Header and toolbar

  private var header: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(projectName).naqshText(.body)
      Text(commitSha.map { "Build log · \($0)" } ?? "Build log").naqshText(.meta)
    }
  }

  private var toolbar: some View {
    HStack(spacing: NaqshSpace.s) {
      searchField

      if !searchText.isEmpty {
        Text(matches.isEmpty ? "No results" : "\(currentMatch + 1) of \(matches.count)")
          .naqshText(.meta)
          .monospacedDigit()
          .fixedSize()
      }

      Spacer(minLength: NaqshSpace.s)

      if viewModel.hasErrors {
        Button(action: jumpToFirstError) {
          Label("First Error", systemImage: "exclamationmark.triangle")
        }
        .buttonStyle(.naqshBordered)
      }

      Button { autoScroll.toggle() } label: {
        Label("Auto-scroll", systemImage: "arrow.down.to.line")
      }
      .buttonStyle(NaqshButtonStyle(autoScroll ? .prominent : .bordered))
      .accessibilityAddTraits(autoScroll ? .isSelected : [])

      IconButton("doc.on.doc", label: "Copy log", action: copyAllLogs)
      IconButton("arrow.clockwise", label: "Reload log") {
        Task { await viewModel.fetchLogs() }
      }
      .naqshDisabled(viewModel.isLoading)
    }
  }

  private var searchField: some View {
    HStack(spacing: NaqshSpace.xs) {
      Image(systemName: "magnifyingglass")
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(NaqshColor.ink)
      TextField("Search logs", text: $searchText, prompt: Text("Search logs"))
        .textFieldStyle(.plain)
        .font(NaqshType.small.font)
        .onSubmit(nextMatch)
      if !searchText.isEmpty {
        Button { searchText = "" } label: {
          Image(systemName: "xmark.circle.fill").foregroundStyle(NaqshColor.dim)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Clear search")
      }
    }
    .padding(.horizontal, NaqshSpace.s)
    .frame(width: 200, height: NaqshSpace.iconButton)
    .background(Capsule().fill(NaqshColor.well))
    .onChange(of: searchText) { _, _ in
      currentMatch = 0
      scrollToCurrentMatch()
    }
  }

  // MARK: - Lines

  private var logContentView: some View {
    ScrollViewReader { proxy in
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 0) {
          ForEach(viewModel.logLines) { line in
            LogLineView(line: line, isCurrentMatch: line.id == currentMatchId)
              .id(line.id)
          }
        }
        .padding(.vertical, NaqshSpace.xs)
      }
      .onChange(of: viewModel.logLines.count) { _, _ in
        if autoScroll, let last = viewModel.logLines.last {
          proxy.scrollTo(last.id, anchor: .bottom)
        }
      }
      .onChange(of: scrollTarget) { _, target in
        guard let target else { return }
        withAnimation(NaqshMotion.current) { proxy.scrollTo(target, anchor: .center) }
        scrollTarget = nil
      }
    }
  }

  private var matches: [LogLine] {
    guard !searchText.isEmpty else { return [] }
    return viewModel.logLines.filter { $0.text.localizedCaseInsensitiveContains(searchText) }
  }

  private var currentMatchId: LogLine.ID? {
    let matches = matches
    return matches.indices.contains(currentMatch) ? matches[currentMatch].id : nil
  }

  private var loadingView: some View {
    VStack(spacing: NaqshSpace.s) {
      Image(systemName: "ellipsis")
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(NaqshColor.ink)
        .symbolEffect(.variableColor.iterative, isActive: true)
        .accessibilityHidden(true)
      Text("Loading build logs…").naqshText(.body)
    }
  }

  private func errorView(_ error: String) -> some View {
    VStack(spacing: NaqshSpace.xs) {
      HStack(spacing: NaqshSpace.s) {
        StatusDot(.failed)
        Text("Failed to load logs").naqshText(.body)
      }
      Text(error).naqshText(.small).multilineTextAlignment(.center)
      Button("Retry") { Task { await viewModel.fetchLogs() } }
        .buttonStyle(.naqshBordered)
        .padding(.top, NaqshSpace.s)
    }
    .padding(NaqshSpace.l)
  }

  private var emptyView: some View {
    VStack(spacing: NaqshSpace.xs) {
      Image(systemName: "doc.text")
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(NaqshColor.ink)
        .padding(.bottom, NaqshSpace.xs)
        .accessibilityHidden(true)
      Text("No build logs available").naqshText(.body)
      Text("This deployment was promoted, not built.").naqshText(.small)
    }
  }

  // MARK: - Actions

  private func nextMatch() {
    guard !matches.isEmpty else { return }
    currentMatch = (currentMatch + 1) % matches.count
    scrollToCurrentMatch()
  }

  private func scrollToCurrentMatch() {
    if let id = currentMatchId {
      autoScroll = false
      scrollTarget = id
    }
  }

  private func jumpToFirstError() {
    if let firstError = viewModel.logLines.first(where: { $0.isError }) {
      autoScroll = false
      scrollTarget = firstError.id
    }
  }

  private func copyAllLogs() {
    let text = viewModel.logLines.map(\.text).joined(separator: "\n")
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
  }
}

// MARK: - Log line

/// Line number at 0.45 ink, text in ink, a 2 pt red bar on errors, a well on the current hit.
struct LogLineView: View {
  let line: LogLine
  let isCurrentMatch: Bool

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 0) {
      Text("\(line.lineNumber)")
        .foregroundStyle(NaqshColor.ink)
        .opacity(NaqshColor.disabledOpacity)
        .frame(width: 40, alignment: .trailing)
        .padding(.trailing, NaqshSpace.m)
      Text(line.text)
        .foregroundStyle(NaqshColor.ink)
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    .font(NaqshFont.mono(11))
    .padding(.vertical, 1)
    .padding(.trailing, NaqshSpace.m)
    .background(isCurrentMatch ? NaqshColor.well : .clear)
    .overlay(alignment: .leading) {
      if line.isError {
        Rectangle().fill(NaqshStatus.failed.color).frame(width: 2)
      }
    }
    .accessibilityElement(children: .combine)
    .accessibilityLabel(line.isError ? "Error, line \(line.lineNumber): \(line.text)" : "Line \(line.lineNumber): \(line.text)")
  }
}

// MARK: - View Model

@MainActor
final class BuildLogViewModel: ObservableObject {
  let deploymentId: String

  @Published var logLines: [LogLine] = []
  @Published var isLoading = false
  @Published var error: String?

  private let isPreview: Bool

  var hasErrors: Bool {
    logLines.contains { $0.isError }
  }

  init(deploymentId: String, previewLines: [LogLine]? = nil) {
    self.deploymentId = deploymentId
    self.isPreview = previewLines != nil
    self.logLines = previewLines ?? []
  }

  func fetchLogsIfNeeded() async {
    guard !isPreview else { return }
    await fetchLogs()
  }

  func fetchLogs() async {
    guard !isPreview else { return }
    isLoading = true
    error = nil

    do {
      let (client, teamId) = try APIClientFactory.create()
      logLines = try await client.fetchDeploymentEvents(deploymentId: deploymentId, teamId: teamId)
      isLoading = false
    } catch let apiError as APIError {
      error = apiError.userMessage
      isLoading = false
    } catch {
      self.error = "Failed to load logs"
      isLoading = false
    }
  }
}
