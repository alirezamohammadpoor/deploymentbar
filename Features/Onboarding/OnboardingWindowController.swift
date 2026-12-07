import AppKit
import SwiftUI

@MainActor
final class OnboardingWindowController {
  static let shared = OnboardingWindowController()

  private(set) var window: NSWindow?

  private init() {}

  func show(step: OnboardingView.Step = .welcome) {
    if let window {
      window.makeKeyAndOrderFront(nil)
      NSApp.activate(ignoringOtherApps: true)
      return
    }

    let view = OnboardingView(
      step: step,
      onClose: { [weak self] in self?.close() },
      openSettings: { SettingsWindowController.shared.show() }
    )
    let hosting = NSHostingController(rootView: view)
    let window = NSWindow(contentViewController: hosting)
    window.title = "Welcome to Deploymentbar"
    window.styleMask = [.titled, .closable]
    window.setContentSize(NSSize(width: OnboardingView.width, height: OnboardingView.height))
    window.isReleasedWhenClosed = false
    window.center()
    self.window = window

    NotificationCenter.default.addObserver(
      forName: NSWindow.willCloseNotification,
      object: window,
      queue: .main
    ) { [weak self] _ in
      Task { @MainActor in self?.window = nil }
    }

    window.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }

  private func close() {
    window?.close()
    window = nil
  }
}
