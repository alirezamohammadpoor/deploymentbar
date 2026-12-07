import NaqshViews
import SwiftUI

/// Custom update screen (Figma "Update" flow) in Naqsh.
/// Presentational only — Sparkle still performs the actual download/install.
struct UpdateView: View {
  let onSeeWhatsNew: () -> Void

  @ObservedObject private var updateManager = UpdateManager.shared

  var body: some View {
    VStack(spacing: NaqshSpace.l) {
      Spacer()
      indicator
      VStack(spacing: NaqshSpace.xs) {
        Text(title).naqshText(.title)
        Text(subtitle).naqshText(.small).multilineTextAlignment(.center)
      }
      actions
      Spacer()
      Text("Version \(appVersion)").naqshText(.meta)
    }
    .padding(NaqshSpace.xl)
    .frame(width: 560, height: 440)
    .background(NaqshColor.paper)
    .naqshStyle()
    .onAppear { Task { await updateManager.checkForUpdates() } }
  }

  // MARK: - Indicator

  @ViewBuilder
  private var indicator: some View {
    switch updateManager.status {
    case .idle, .checking:
      RingSpinner(animated: true)
    case .updateInitiated:
      RingSpinner(animated: false)
    case .upToDate:
      Image(systemName: "checkmark.circle.fill")
        .font(.system(size: 40)).foregroundStyle(NaqshStatus.ok.color)
    case .failed:
      Image(systemName: "exclamationmark.triangle.fill")
        .font(.system(size: 36)).foregroundStyle(NaqshStatus.warning.color)
    }
  }

  // MARK: - Actions

  @ViewBuilder
  private var actions: some View {
    switch updateManager.status {
    case .updateInitiated:
      HStack(spacing: NaqshSpace.s) {
        Button("See what's new") { onSeeWhatsNew() }
          .buttonStyle(.naqshBordered)
        Button("Install Update") { Task { await updateManager.checkForUpdates() } }
          .buttonStyle(.naqshProminent)
      }
    case .failed:
      Button("Retry") { Task { await updateManager.checkForUpdates() } }
        .buttonStyle(.naqshProminent)
    case .idle, .checking, .upToDate:
      EmptyView()
    }
  }

  // MARK: - Copy

  private var title: String {
    switch updateManager.status {
    case .idle, .checking: return "Checking for updates"
    case .updateInitiated: return "Update ready to install"
    case .upToDate: return "You're up to date"
    case .failed: return "Update check failed"
    }
  }

  private var subtitle: String {
    switch updateManager.status {
    case .idle, .checking: return "Looking for a new version of Deploymentbar…"
    case .updateInitiated: return "A new version is ready. Follow the prompts to install."
    case .upToDate: return "You're running the latest version of Deploymentbar."
    case .failed: return updateManager.statusText ?? "Something went wrong. Try again."
    }
  }

  private var appVersion: String {
    let info = Bundle.main.infoDictionary ?? [:]
    return (info["CFBundleShortVersionString"] as? String) ?? "unknown"
  }
}

/// Ink ring; spins continuously when `animated`.
struct RingSpinner: View {
  var animated: Bool
  @State private var rotate = false

  var body: some View {
    Circle()
      .trim(from: 0, to: 0.78)
      .stroke(NaqshColor.ink, style: StrokeStyle(lineWidth: 3, lineCap: .round))
      .frame(width: 36, height: 36)
      .rotationEffect(.degrees(rotate ? 360 : 0))
      .onAppear {
        guard animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        withAnimation(.linear(duration: 1).repeatForever(autoreverses: false)) { rotate = true }
      }
  }
}
