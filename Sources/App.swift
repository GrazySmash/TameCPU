// TameCPU, an unofficial fork of AppPolice
// Copyright (c) 2026 GrazySmash
// SPDX-License-Identifier: GPL-2.0-only

import SwiftUI
import Combine

@main
enum Main {
	@MainActor static func main() {
		let app = NSApplication.shared
		let delegate = AppDelegate()
		app.delegate = delegate
		withExtendedLifetime(delegate) { app.run() }
	}
}

/// Controls react to the first click even when the panel is not focused
final class PanelHostingView<Content: View>: NSHostingView<Content> {
	override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class GlassPanel: NSPanel {
	var onCancel: (() -> Void)?

	init(content: some View) {
		super.init(contentRect: NSRect(origin: .zero, size: PanelView.windowSize),
		           styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
		isOpaque = false
		backgroundColor = .clear
		hasShadow = false		// the glass has its own; a window shadow adds a dark outline
		level = .popUpMenu
		collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
		isReleasedWhenClosed = false
		hidesOnDeactivate = false
		animationBehavior = .utilityWindow
		let host = PanelHostingView(rootView: content)
		host.sizingOptions = []
		host.frame = NSRect(origin: .zero, size: PanelView.windowSize)
		contentView = host
	}

	// Borderless windows refuse keyboard focus by default; the search field needs it
	override var canBecomeKey: Bool { true }
	override func cancelOperation(_ sender: Any?) { onCancel?() }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
	private var store: ProcessStore!
	private let ui = PanelState()
	private var panel: GlassPanel!
	private var statusItem: NSStatusItem!
	private var clickMonitor: Any?
	/// When the panel was last shown or hidden, in system uptime
	private var lastToggle: TimeInterval = 0
	private var signalSources: [DispatchSourceSignal] = []
	private var subscription: AnyCancellable?

	func applicationDidFinishLaunching(_ notification: Notification) {
		store = ProcessStore()
		installSignalHandlers()
		installEditMenu()

		panel = GlassPanel(content: PanelView().environmentObject(store).environmentObject(ui))
		panel.onCancel = { [weak self] in self?.hidePanel() }

		statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
		if let button = statusItem.button {
			let image = NSImage(named: "status_icon")
			image?.isTemplate = true
			button.image = image
			button.toolTip = "TameCPU"
			button.target = self
			button.action = #selector(togglePanel)
			button.sendAction(on: [.leftMouseDown, .rightMouseDown])
		}
		// Dim the icon while limits are paused
		subscription = store.$paused.sink { [weak self] in self?.statusItem.button?.appearsDisabled = $0 }

		NSWorkspace.shared.notificationCenter.addObserver(
			self, selector: #selector(hidePanel), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
	}

	func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
		showPanel()
		return false
	}

	func applicationWillTerminate(_ notification: Notification) { store.releaseAll() }

	@objc private func togglePanel() {
		guard !justToggled else { return }
		panel.isVisible ? hidePanel() : showPanel()
	}

	/// macOS draws menu bar items in another process, so one click on our icon can
	/// arrive twice: as the button action and as a click "outside" the app.
	/// The order is not guaranteed; whichever comes second must be ignored.
	private var justToggled: Bool { ProcessInfo.processInfo.systemUptime - lastToggle < 0.25 }

	private func handleOutsideClick() {
		// The icon handles its own clicks
		if let frame = statusItem.button?.window?.frame, frame.contains(NSEvent.mouseLocation) { return }
		guard !justToggled else { return }
		hidePanel()
	}

	private func showPanel() {
		guard !panel.isVisible, let button = statusItem.button, let anchor = button.window else { return }
		let frame = anchor.frame
		let screen = (anchor.screen ?? NSScreen.main)?.visibleFrame ?? .zero
		let size = PanelView.windowSize
		let x = min(max(frame.midX - size.width / 2, screen.minX + 8), screen.maxX - size.width - 8)
		panel.setFrame(NSRect(x: x, y: min(frame.minY, screen.maxY) - 6 - size.height, width: size.width, height: size.height), display: true)

		lastToggle = ProcessInfo.processInfo.systemUptime
		ui.reset()
		store.isPanelVisible = true
		panel.makeKeyAndOrderFront(nil)
		// AppKit clears the highlight on mouse up, so set it once the click is over
		DispatchQueue.main.async { button.highlight(true) }
		clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
			self?.handleOutsideClick()
		}
	}

	@objc private func hidePanel() {
		guard panel.isVisible else { return }
		lastToggle = ProcessInfo.processInfo.systemUptime
		panel.orderOut(nil)
		store.isPanelVisible = false
		statusItem.button?.highlight(false)
		clickMonitor.map(NSEvent.removeMonitor)
		clickMonitor = nil
	}

	/// Gives the search field its standard shortcuts (⌘C, ⌘V, ⌘A) and ⌘Q
	private func installEditMenu() {
		let menu = NSMenu()
		for (title, action, key) in [("Cut", #selector(NSText.cut), "x"), ("Copy", #selector(NSText.copy(_:)), "c"),
		                             ("Paste", #selector(NSText.paste), "v"), ("Select All", #selector(NSText.selectAll), "a"),
		                             ("Quit", #selector(NSApplication.terminate), "q")] {
			menu.addItem(withTitle: title, action: action, keyEquivalent: key)
		}
		let root = NSMenuItem()
		root.submenu = menu
		NSApp.mainMenu = NSMenu()
		NSApp.mainMenu?.addItem(root)
	}

	/// Whatever ends or suspends TameCPU must first wake the processes it holds
	private func installSignalHandlers() {
		func handle(_ number: Int32, _ action: @escaping @MainActor () -> Void) {
			signal(number, SIG_IGN)
			let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
			source.setEventHandler { MainActor.assumeIsolated(action) }
			source.resume()
			signalSources.append(source)
		}
		for number in [SIGINT, SIGTERM, SIGHUP] { handle(number) { NSApp.terminate(nil) } }
		handle(SIGTSTP) { [weak self] in
			self?.store.releaseAll()
			kill(getpid(), SIGSTOP)		// limits come back with the store's timer after SIGCONT
		}
	}
}
