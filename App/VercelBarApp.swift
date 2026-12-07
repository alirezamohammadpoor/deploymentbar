import SwiftUI

@main
struct VercelBarApp: App {
  @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

  init() {
    if !SnapshotHarness.isActive {
      UpdateManager.shared.start()
    }
  }

  var body: some Scene {
    // Settings live in SettingsWindowController (toolbar tabs); SwiftUI needs one scene.
    Settings {
      EmptyView()
    }
  }
}
