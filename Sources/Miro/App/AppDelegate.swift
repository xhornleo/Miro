import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let reopenNotificationName = Notification.Name("com.xhorn.miro.reopenPanel")

    private var statusItem: NSStatusItem?
    private let settings = AppSettings.shared
    private let viewModel = TranslationViewModel()
    private lazy var panelController = FloatingPanelController(viewModel: viewModel)
    private let settingsWindowController = SettingsWindowController()
    private var hotKeyManager: HotKeyManager?
    private var selectionManager: SelectionCaptureManager?
    private var selectionOrbController: SelectionOrbController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 单实例互斥：若已有 Miro 进程在运行，唤醒已有实例并退出当前重复进程
        if terminateIfAnotherInstanceRunning() {
            return
        }

        NSApp.setActivationPolicy(.accessory)
        NSApp.appearance = settings.colorMode.nsAppearance
        setupHiddenMainMenu()
        setupStatusBarItem()
        setupControllers()
        observeReopenNotification()

        // 首次安装启动时轻柔展示一次空态极光搜索胶囊；此后每次启动均静默驻留状态栏
        if !settings.hasLaunchedBefore {
            settings.hasLaunchedBefore = true
            panelController.showQuickLookupWithText("", focusInput: true)
        }
    }

    private func terminateIfAnotherInstanceRunning() -> Bool {
        guard let bundleID = Bundle.main.bundleIdentifier else { return false }
        let currentPID = ProcessInfo.processInfo.processIdentifier
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .filter { $0.processIdentifier != currentPID }

        guard !others.isEmpty else { return false }
        DistributedNotificationCenter.default().postNotificationName(
            Self.reopenNotificationName,
            object: nil,
            userInfo: nil,
            deliverImmediately: true
        )
        NSApp.terminate(nil)
        return true
    }

    private func observeReopenNotification() {
        DistributedNotificationCenter.default().addObserver(
            forName: Self.reopenNotificationName,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.panelController.showQuickLookupWithText("", focusInput: true)
            }
        }
    }

    private func setupControllers() {
        panelController.onOpenSettings = { [weak self] in
            self?.selectionOrbController?.hide()
            self?.panelController.hide()
            self?.settingsWindowController.show()
        }

        let captureManager = SelectionCaptureManager()
        selectionManager = captureManager

        selectionOrbController = SelectionOrbController(
            settings: settings,
            selectionManager: captureManager
        ) { [weak self] verifiedText in
            self?.panelController.showNearCursorAndTranslate(text: verifiedText, showAccessibilityHint: false)
        }

        hotKeyManager = HotKeyManager(settings: settings) { [weak self] action in
            guard let self else { return }
            self.selectionOrbController?.hide()
            switch action {
            case .selectionTranslate:
                self.handleCaptureAndTranslate()
            case .togglePanel:
                self.panelController.toggleQuickLookup()
            }
        }
    }

    private func handleCaptureAndTranslate() {
        Task { @MainActor [weak self] in
            guard let self, let selectionManager = self.selectionManager else { return }
            let result = await selectionManager.captureSelectedText()
            switch result {
            case .captured(let text):
                self.panelController.showNearCursorAndTranslate(text: text, showAccessibilityHint: false)
            case .fallbackClipboard(let text, let needsPermission):
                self.panelController.showNearCursorAndTranslate(text: text, showAccessibilityHint: needsPermission)
            case .empty(let needsPermission):
                self.panelController.showQuickLookupWithText("", focusInput: true, showAccessibilityHint: needsPermission)
            }
        }
    }

    // MARK: - Status Bar

    private func setupStatusBarItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = BrandIcons.makeMenuBarIcon()
            button.toolTip = L10n.t(.menuTooltip)
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        statusItem = item
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else {
            panelController.toggleQuickLookup()
            return
        }
        if event.type == .rightMouseUp {
            showStatusMenu(for: sender)
        } else {
            panelController.toggleQuickLookup()
        }
    }

    private func showStatusMenu(for button: NSStatusBarButton) {
        let menu = NSMenu()

        let toggleHint = settings.togglePanelShortcut.compactLabel
        let quickItem = NSMenuItem(title: "\(L10n.t(.menuTogglePanel)) (\(toggleHint))", action: #selector(openQuickLookup), keyEquivalent: "")
        quickItem.target = self
        menu.addItem(quickItem)

        let clipItem = NSMenuItem(title: L10n.t(.menuTranslateClipboard), action: #selector(translateClipboard), keyEquivalent: "")
        clipItem.target = self
        menu.addItem(clipItem)

        menu.addItem(.separator())

        let orbItem = NSMenuItem(title: L10n.t(.menuEnableOrb), action: #selector(toggleSelectionOrb), keyEquivalent: "")
        orbItem.target = self
        orbItem.state = settings.selectionOrbEnabled ? .on : .off
        menu.addItem(orbItem)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: L10n.t(.menuPreferences), action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: L10n.t(.menuQuit), action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem?.menu = menu
        button.performClick(nil)
        statusItem?.menu = nil
    }

    @objc private func openQuickLookup() {
        panelController.toggleQuickLookup()
    }

    @objc private func translateClipboard() {
        let text = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        panelController.showQuickLookupWithText(text, focusInput: text.isEmpty)
    }

    @objc private func toggleSelectionOrb() {
        settings.selectionOrbEnabled.toggle()
        if !settings.selectionOrbEnabled {
            selectionOrbController?.hide()
        }
    }

    @objc private func openSettings() {
        selectionOrbController?.hide()
        panelController.hide()
        settingsWindowController.show()
    }

    @objc private func closeActiveWindow() {
        if let keyWindow = NSApp.keyWindow {
            if keyWindow is LiquidGlassPanel {
                panelController.hide()
            } else {
                keyWindow.performClose(nil)
            }
        }
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }

    // MARK: - Hidden Main Menu (Cmd+C/V/X/A/Z, Cmd+,, Cmd+W, Cmd+Q)

    private func setupHiddenMainMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu()
        let prefsItem = NSMenuItem(title: "偏好设置…", action: #selector(openSettings), keyEquivalent: ",")
        prefsItem.target = self
        appMenu.addItem(prefsItem)
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "退出 Miro", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu

        let editMenuItem = NSMenuItem()
        mainMenu.addItem(editMenuItem)
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu

        let windowMenuItem = NSMenuItem()
        mainMenu.addItem(windowMenuItem)
        let windowMenu = NSMenu(title: "Window")
        let closeItem = NSMenuItem(title: "Close Window", action: #selector(closeActiveWindow), keyEquivalent: "w")
        closeItem.target = self
        windowMenu.addItem(closeItem)
        windowMenuItem.submenu = windowMenu

        NSApp.mainMenu = mainMenu
    }
}
