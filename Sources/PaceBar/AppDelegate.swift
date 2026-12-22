import AppKit
import Combine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var statusItem: NSStatusItem!
    private var popover: NSPopover?
    private var storeCancellable: AnyCancellable?
    private let store = QuotaStore()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.imagePosition = .imageOnly
            button.action = #selector(togglePopover(_:))
            button.target = self
        }

        updateStatusBarImage()

        // Re-render menu bar image only when store changes
        storeCancellable = store.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.updateStatusBarImage()
                }
            }
    }

    private func updateStatusBarImage() {
        guard let button = statusItem.button else { return }
        button.image = StatusBarRenderer.renderImage(
            provider: store.activeProvider,
            deepSeekBalance: store.deepSeekBalance
        )
        button.toolTip = StatusBarRenderer.tooltip(
            provider: store.activeProvider,
            deepSeekBalance: store.deepSeekBalance
        )
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem.button else { return }

        if let existing = popover, existing.isShown {
            existing.performClose(sender)
            return
        }

        // Lazy-create popover + SwiftUI view only when opened
        let hostingController = NSHostingController(rootView: PopoverView(store: store))
        hostingController.sizingOptions = [.preferredContentSize]

        let newPopover = NSPopover()
        newPopover.behavior = .transient
        newPopover.animates = true
        newPopover.delegate = self
        newPopover.contentViewController = hostingController
        newPopover.contentSize = hostingController.view.fittingSize

        self.popover = newPopover
        newPopover.show(relativeTo: button.bounds, of: button, preferredEdge: .maxY)
        hostingController.view.window?.makeKey()
        store.refreshIfStale()
    }

    func popoverDidClose(_ notification: Notification) {
        // Release SwiftUI popover hierarchy when closed
        popover?.contentViewController = nil
        popover = nil
    }
}
