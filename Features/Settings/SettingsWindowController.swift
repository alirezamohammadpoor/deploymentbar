import AppKit
import NaqshViews
import SwiftUI

/// Settings window with toolbar tabs: General, Accounts, Projects, Notifications.
@MainActor
final class SettingsWindowController {
  static let shared = SettingsWindowController()

  enum Tab: Int, CaseIterable {
    case general, accounts, projects, notifications
  }

  private(set) var window: NSWindow?

  private init() {}

  func show(tab: Tab? = nil) {
    if window == nil {
      let tabs = NSTabViewController()
      tabs.tabStyle = .toolbar
      tabs.addTabViewItem(item("General", icon: "gearshape", GeneralSettingsTab()))
      tabs.addTabViewItem(item("Accounts", icon: "person.crop.circle", AccountsSettingsTab()))
      tabs.addTabViewItem(item("Projects", icon: "folder", ProjectsSettingsTab()))
      tabs.addTabViewItem(item("Notifications", icon: "bell", NotificationsSettingsTab()))
      let window = NSWindow(contentViewController: tabs)
      window.styleMask = [.titled, .closable]
      window.isReleasedWhenClosed = false
      window.center()
      self.window = window
    }
    if let tab {
      (window?.contentViewController as? NSTabViewController)?.selectedTabViewItemIndex = tab.rawValue
    }
    NSApp.activate(ignoringOtherApps: true)
    window?.makeKeyAndOrderFront(nil)
  }

  private func item<V: View>(_ title: String, icon: String, _ view: V) -> NSTabViewItem {
    let controller = NSHostingController(rootView: view.naqshStyle())
    controller.sizingOptions = .preferredContentSize
    controller.title = title
    let item = NSTabViewItem(viewController: controller)
    item.label = title
    // Palette colour makes the symbol non-template, so the selected tab isn't tinted with the accent.
    item.image = NSImage(systemSymbolName: icon, accessibilityDescription: title)?
      .withSymbolConfiguration(NSImage.SymbolConfiguration(paletteColors: [.labelColor]))
    return item
  }
}
