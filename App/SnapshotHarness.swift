import AppKit
import NaqshViews
import SwiftUI

/// Dev-only screenshot harness. Renders one surface with fixture data, writes an opaque 2x PNG
/// and quits. Never reads or writes Keychain, never starts polling.
///
///   DEPLOYMENTBAR_SNAPSHOT=out.png            panel (DEPLOYMENTBAR_SNAPSHOT_STATE=list|loading|empty|error|offline|signedout)
///   DEPLOYMENTBAR_SETTINGS_SNAPSHOT=out.png   settings (DEPLOYMENTBAR_SETTINGS_TAB=general|accounts|projects|notifications)
///   DEPLOYMENTBAR_SETUP_SNAPSHOT=out.png      setup guide (DEPLOYMENTBAR_SETUP_STEP=1…6)
///   DEPLOYMENTBAR_BUILDLOG_SNAPSHOT=out.png   build log (DEPLOYMENTBAR_BUILDLOG_SEARCH=text)
///   DEPLOYMENTBAR_SNAPSHOT_GITHUB=handle      treat GitHub as connected
enum SnapshotHarness {
  private static var environment: [String: String] { ProcessInfo.processInfo.environment }

  static var isActive: Bool {
    #if DEBUG
    let keys = ["DEPLOYMENTBAR_SNAPSHOT", "DEPLOYMENTBAR_SETTINGS_SNAPSHOT", "DEPLOYMENTBAR_SETUP_SNAPSHOT", "DEPLOYMENTBAR_BUILDLOG_SNAPSHOT"]
    return keys.contains { environment[$0] != nil }
    #else
    return false
    #endif
  }

  #if DEBUG
  /// Keeps the fixture store alive while the panel renders.
  @MainActor private static var retained: [AnyObject] = []

  @MainActor
  static func run() async {
    let env = environment
    GitHubAccount.shared.setPreviewState(login: env["DEPLOYMENTBAR_SNAPSHOT_GITHUB"])
    ProjectStore.shared.setPreviewProjects(Fixtures.projects)

    if let path = env["DEPLOYMENTBAR_SNAPSHOT"] {
      writePanel(state: env["DEPLOYMENTBAR_SNAPSHOT_STATE"] ?? "list", to: path)
    } else if let path = env["DEPLOYMENTBAR_SETTINGS_SNAPSHOT"] {
      AuthSession.shared.setPreviewState(.signedIn, connectedAs: "ali")
      let tabs: [String: SettingsWindowController.Tab] = [
        "general": .general, "accounts": .accounts, "projects": .projects, "notifications": .notifications,
      ]
      SettingsWindowController.shared.show(tab: tabs[env["DEPLOYMENTBAR_SETTINGS_TAB"] ?? "general"] ?? .general)
      await capture(SettingsWindowController.shared.window, to: path)
    } else if let path = env["DEPLOYMENTBAR_SETUP_SNAPSHOT"] {
      AuthSession.shared.setPreviewState(.signedOut, connectedAs: nil)
      let number = Int(env["DEPLOYMENTBAR_SETUP_STEP"] ?? "1") ?? 1
      OnboardingWindowController.shared.show(step: OnboardingView.Step(rawValue: number - 1) ?? .welcome)
      await capture(OnboardingWindowController.shared.window, to: path)
    } else if let path = env["DEPLOYMENTBAR_BUILDLOG_SNAPSHOT"] {
      let deployment = Fixtures.deployments[2]
      let view = BuildLogWindow(
        deploymentId: deployment.id,
        projectName: deployment.projectName,
        commitSha: deployment.shortCommitSha,
        openURL: { _ in },
        previewLines: Fixtures.logLines,
        initialSearch: env["DEPLOYMENTBAR_BUILDLOG_SEARCH"] ?? ""
      )
      let window = NSWindow(contentViewController: NSHostingController(rootView: view))
      window.title = "\(deployment.projectName) — Build Log"
      window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
      window.setContentSize(NSSize(width: 640, height: 520))
      window.center()
      window.makeKeyAndOrderFront(nil)
      NSApp.activate(ignoringOtherApps: true)
      await capture(window, to: path)
    }
    NSApp.terminate(nil)
  }

  @MainActor
  private static func writePanel(state: String, to path: String) {
    let store = DeploymentStore()
    let status = RefreshStatusStore()
    retained = [store, status]
    let now = Date()

    switch state {
    case "signedout":
      AuthSession.shared.setPreviewState(.signedOut, connectedAs: nil)
    case "loading":
      AuthSession.shared.setPreviewState(.signedIn, connectedAs: "ali")
    case "empty":
      AuthSession.shared.setPreviewState(.signedIn, connectedAs: "ali")
      status.status.lastRefresh = now
    case "error":
      AuthSession.shared.setPreviewState(.signedIn, connectedAs: "ali")
      status.status = RefreshStatus(lastRefresh: nil, nextRefresh: nil, isStale: true, isRefreshing: false,
                                    error: "The request timed out.", lastFailure: now.addingTimeInterval(-120))
    default:
      AuthSession.shared.setPreviewState(.signedIn, connectedAs: "ali")
      store.apply(deployments: Fixtures.deployments)
      let failing = Fixtures.deployments[2]
      store.applyCheckStatus(.failed, failingChecks: [], checkRuns: [], for: failing.id)
      status.status.lastRefresh = now
    }

    let view = StatusBarMenu(
      store: store,
      refreshStatusStore: status,
      openURL: { _ in },
      refreshNow: {},
      openSettings: {},
      renderWithoutScroll: true,
      expandedDeploymentId: state == "list" ? Fixtures.deployments[2].id : nil
    )
    Snapshot.write(view, to: path)
  }

  @MainActor
  private static func capture(_ window: NSWindow?, to path: String) async {
    try? await Task.sleep(for: .milliseconds(900))
    guard let frameView = window?.contentView?.superview else { return }
    Snapshot.write(view: frameView, to: path)
  }
  #else
  /// Release builds have no snapshot harness; isActive is always false there.
  @MainActor
  static func run() async {}
  #endif
}

#if DEBUG
/// Renders a view offscreen, or an on-screen view, to an opaque 2x PNG in the app's appearance.
enum Snapshot {
  @MainActor
  static func write<V: View>(_ view: V, to path: String) {
    let appearance = NSApp.effectiveAppearance
    let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    var background = NSColor.windowBackgroundColor
    appearance.performAsCurrentDrawingAppearance {
      background = NSColor.windowBackgroundColor.usingColorSpace(.sRGB) ?? .windowBackgroundColor
    }
    let host = NSHostingView(
      rootView: view
        .background(Color(nsColor: background))
        .environment(\.colorScheme, dark ? .dark : .light))
    host.appearance = appearance
    host.frame = NSRect(origin: .zero, size: host.fittingSize)
    let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
    window.contentView = host
    host.layoutSubtreeIfNeeded()
    host.displayIfNeeded()
    write(view: host, to: path)
  }

  @MainActor
  static func write(view host: NSView, to path: String) {
    let size = host.bounds.size
    guard let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2),
      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
    else { return }
    rep.size = size
    host.cacheDisplay(in: host.bounds, to: rep)
    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
  }
}

/// Fixture data for screenshots.
private enum Fixtures {
  static let projects = [
    Project(id: "prj_portfolio", name: "portfolio"),
    Project(id: "prj_zone2run", name: "zone2run"),
    Project(id: "prj_maurten", name: "maurten-web"),
    Project(id: "prj_dbar", name: "deploymentbar-web"),
    Project(id: "prj_docs", name: "naqsh-docs"),
  ]

  static let deployments: [Deployment] = {
    let now = Date()
    func make(
      _ id: String, project: String, projectId: String, state: DeploymentState, target: String?,
      branch: String, message: String, ago: TimeInterval, built: TimeInterval? = nil, pr: Int? = nil
    ) -> Deployment {
      let created = now.addingTimeInterval(-ago)
      return Deployment(
        id: id, projectId: projectId, projectName: project, branch: branch, target: target, state: state,
        url: "\(project)-\(id).vercel.app", createdAt: created, readyAt: built.map { created.addingTimeInterval($0) },
        inspectorUrl: "https://vercel.com/ali/\(project)/\(id)",
        commitMessage: message, commitAuthor: "ali", commitSha: "abc1234def5678\(id)",
        githubOrg: "ali", githubRepo: project, prId: pr
      )
    }
    return [
      make("dpl1", project: "portfolio", projectId: "prj_portfolio", state: .building, target: nil,
           branch: "feat/case-studies", message: "Add case study header", ago: 40),
      make("dpl2", project: "zone2run", projectId: "prj_zone2run", state: .ready, target: "production",
           branch: "release", message: "Stop the fake-locale crawl loop", ago: 12 * 60, built: 48),
      make("dpl3", project: "maurten-web", projectId: "prj_maurten", state: .error, target: nil,
           branch: "feat/web-build", message: "Bump Expo to 54", ago: 34 * 60, pr: 42),
      make("dpl4", project: "deploymentbar-web", projectId: "prj_dbar", state: .ready, target: nil,
           branch: "fix/og", message: "Generate OG images at build time", ago: 2 * 3600, built: 63),
      make("dpl5", project: "naqsh-docs", projectId: "prj_docs", state: .canceled, target: nil,
           branch: "main", message: "Draft tokens page", ago: 26 * 3600),
    ]
  }()

  static let logLines: [LogLine] = {
    let lines: [(String, Bool)] = [
      ("Running build in Washington, D.C., USA (East) – iad1", false),
      ("Cloning github.com/ali/maurten-web (Branch: feat/web-build, Commit: abc1234)", false),
      ("Cloning completed: 412.000ms", false),
      ("Restored build cache from previous deployment", false),
      ("Running \"vercel build\"", false),
      ("Vercel CLI 44.2.0", false),
      ("Installing dependencies...", false),
      ("bun install v1.2.19", false),
      ("+ expo@54.0.0", false),
      ("1284 packages installed [6.42s]", false),
      ("Running \"bun run build:web\"", false),
      ("$ expo export --platform web", false),
      ("Starting Metro Bundler", false),
      ("Web Bundling failed 2841ms (node_modules/expo-router/entry.js)", true),
      ("Unable to resolve \"expo-health\" from \"src/health/index.ts\"", true),
      ("  1 | import { HealthStore } from 'expo-health';", false),
      ("    |                          ^", false),
      ("  2 | export const health = new HealthStore();", false),
      ("Error: Command \"bun run build:web\" exited with 1", true),
      ("Exiting build container", false),
    ]
    return lines.enumerated().map { LogLine(lineNumber: $0.offset + 1, text: $0.element.0, isError: $0.element.1) }
  }()
}
#endif
