import AppKit
import Combine
import SwiftUI

struct WindowPresentationRouter: Sendable, Equatable {
    enum WakeTarget: Sendable, Equatable {
        case focusSettings
        case toggleMainPanel
    }

    enum ReopenTarget: Sendable, Equatable {
        case focusSettings
        case showMainPanel
    }

    private(set) var shouldRestoreMainPanelOnSettingsClose = false

    mutating func openSettings(fromMainPanel: Bool, isSettingsVisible: Bool) {
        if !isSettingsVisible {
            shouldRestoreMainPanelOnSettingsClose = fromMainPanel
        } else if fromMainPanel {
            shouldRestoreMainPanelOnSettingsClose = true
        }
    }

    func wakeTarget(isSettingsVisible: Bool) -> WakeTarget {
        isSettingsVisible ? .focusSettings : .toggleMainPanel
    }

    func reopenTarget(isSettingsVisible: Bool) -> ReopenTarget {
        isSettingsVisible ? .focusSettings : .showMainPanel
    }

    mutating func settingsDidClose() -> Bool {
        defer { shouldRestoreMainPanelOnSettingsClose = false }
        return shouldRestoreMainPanelOnSettingsClose
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let reopenNotificationName = Notification.Name("com.xhorn.miro.reopenPanel")

    private var statusItem: NSStatusItem?
    private let settings = AppSettings.shared
    private let viewModel = TranslationViewModel()
    private lazy var panelController = FloatingPanelController(viewModel: viewModel)
    private let settingsWindowController = SettingsWindowController()
    private let updateWindowController = UpdateWindowController()
    private let updateManager = UpdateManager.shared
    private var windowRouter = WindowPresentationRouter()
    private var hotKeyManager: HotKeyManager?
    private var selectionManager: SelectionCaptureManager?
    private var selectionOrbController: SelectionOrbController?
    private var hiddenPrefsMenuItem: NSMenuItem?
    private var hiddenQuitMenuItem: NSMenuItem?
    private var cancellables = Set<AnyCancellable>()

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
        observeLanguageChanges()
        reconcileAccessibilityPermissionsOnLaunch()
        updateManager.startAutomaticChecks()

        // 首次安装启动时轻柔展示一次空态极光搜索胶囊；此后每次启动均静默驻留状态栏
        if !settings.hasLaunchedBefore {
            settings.hasLaunchedBefore = true
            panelController.showQuickLookupWithText("", focusInput: true)
        }
    }

    private func reconcileAccessibilityPermissionsOnLaunch() {
        let hasAX = SelectionCaptureManager.hasAccessibilityPermission(prompt: false)
        let pendingCheck = settings.pendingPostUpdatePermissionCheck
        if pendingCheck {
            settings.pendingPostUpdatePermissionCheck = false
        }

        let result = AccessibilityPermissionReconciler.reconcile(
            hasAccessibility: hasAX,
            currentSelectionOrbEnabled: settings.selectionOrbEnabled,
            pendingPostUpdateCheck: pendingCheck,
            existingNotice: settings.needsAccessibilityReenableNotice
        )

        if settings.selectionOrbEnabled != result.nextSelectionOrbEnabled {
            settings.selectionOrbEnabled = result.nextSelectionOrbEnabled
        }
        if settings.needsAccessibilityReenableNotice != result.nextNeedsReenableNotice {
            settings.needsAccessibilityReenableNotice = result.nextNeedsReenableNotice
        }
        if !result.nextSelectionOrbEnabled {
            selectionOrbController?.hide()
        }
        if result.shouldOpenShortcutsSettings {
            settingsWindowController.show(tab: .gestures)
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
                self?.handleReopenRequest()
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        handleReopenRequest()
        return false
    }

    private func handleReopenRequest() {
        selectionOrbController?.hide()
        if updateWindowController.isVisible {
            updateWindowController.show()
            return
        }
        switch windowRouter.reopenTarget(isSettingsVisible: settingsWindowController.isVisible) {
        case .focusSettings:
            settingsWindowController.show()
        case .showMainPanel:
            panelController.showQuickLookupWithText("", focusInput: true)
        }
    }

    private func handleWakeOrTogglePanel() {
        selectionOrbController?.hide()
        if updateWindowController.isVisible {
            updateWindowController.show()
            return
        }
        switch windowRouter.wakeTarget(isSettingsVisible: settingsWindowController.isVisible) {
        case .focusSettings:
            settingsWindowController.show()
        case .toggleMainPanel:
            panelController.toggleQuickLookup()
        }
    }

    private func presentSettings(fromMainPanel: Bool, tab: SettingsView.SettingsTab? = nil) {
        windowRouter.openSettings(
            fromMainPanel: fromMainPanel,
            isSettingsVisible: settingsWindowController.isVisible
        )
        selectionOrbController?.hide()
        panelController.hide()
        settingsWindowController.show(tab: tab)
    }

    private func setupControllers() {
        panelController.onOpenSettings = { [weak self] in
            self?.presentSettings(fromMainPanel: true)
        }

        settingsWindowController.onWindowWillClose = { [weak self] in
            guard let self else { return }
            guard self.windowRouter.settingsDidClose() else { return }
            Task { @MainActor [weak self] in
                guard let self, !self.settingsWindowController.isVisible else { return }
                self.panelController.restoreAfterSettings()
            }
        }

        settingsWindowController.onOpenUpdateWindow = { [weak self] in
            self?.presentUpdateWindow()
        }

        updateManager.onUpdateAvailable = { [weak self] _ in
            self?.presentUpdateWindow()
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
                self.handleWakeOrTogglePanel()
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
            handleWakeOrTogglePanel()
            return
        }
        if event.type == .rightMouseUp {
            showStatusMenu(for: sender)
        } else {
            handleWakeOrTogglePanel()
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

        let updateTitle: String
        if let candidate = updateManager.availableCandidate {
            updateTitle = "\(L10n.t(.menuUpdateAvailable)) v\(candidate.version)…"
        } else {
            updateTitle = L10n.t(.menuCheckUpdates)
        }
        let updateItem = NSMenuItem(title: updateTitle, action: #selector(checkForUpdatesFromMenu), keyEquivalent: "")
        updateItem.target = self
        menu.addItem(updateItem)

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
        handleWakeOrTogglePanel()
    }

    @objc private func translateClipboard() {
        let text = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        panelController.showQuickLookupWithText(text, focusInput: text.isEmpty)
    }

    @objc private func toggleSelectionOrb() {
        if !settings.selectionOrbEnabled {
            let hasAX = SelectionCaptureManager.hasAccessibilityPermission(prompt: false)
            guard hasAX else {
                _ = SelectionCaptureManager.hasAccessibilityPermission(prompt: true)
                SelectionCaptureManager.openAccessibilitySettings()
                presentSettings(fromMainPanel: panelController.isVisible, tab: .gestures)
                return
            }
            settings.needsAccessibilityReenableNotice = false
            settings.selectionOrbEnabled = true
        } else {
            settings.selectionOrbEnabled = false
            selectionOrbController?.hide()
        }
    }

    @objc private func checkForUpdatesFromMenu() {
        presentUpdateWindow()
        if updateManager.availableCandidate == nil && !updateManager.state.isBusy {
            Task { await updateManager.checkForUpdates(userInitiated: true) }
        }
    }

    private func presentUpdateWindow() {
        selectionOrbController?.hide()
        panelController.hide()
        updateWindowController.show()
    }

    @objc private func openSettings() {
        presentSettings(fromMainPanel: panelController.isVisible)
    }

    @objc private func closeActiveWindow() {
        if let keyWindow = NSApp.keyWindow {
            if keyWindow is LiquidGlassPanel {
                panelController.hide(restorePreviousApp: true)
            } else {
                keyWindow.performClose(nil)
            }
        }
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }

    private func observeLanguageChanges() {
        settings.$appLanguage
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.refreshLocalizedChrome()
            }
            .store(in: &cancellables)
    }

    private func refreshLocalizedChrome() {
        statusItem?.button?.toolTip = L10n.t(.menuTooltip)
        hiddenPrefsMenuItem?.title = L10n.t(.menuPreferences)
        hiddenQuitMenuItem?.title = L10n.t(.menuQuit)
    }

    // MARK: - Hidden Main Menu (Cmd+C/V/X/A/Z, Cmd+,, Cmd+W, Cmd+Q)

    private func setupHiddenMainMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu()
        let prefsItem = NSMenuItem(title: L10n.t(.menuPreferences), action: #selector(openSettings), keyEquivalent: ",")
        prefsItem.target = self
        appMenu.addItem(prefsItem)
        hiddenPrefsMenuItem = prefsItem
        appMenu.addItem(.separator())
        let quitItem = NSMenuItem(title: L10n.t(.menuQuit), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenu.addItem(quitItem)
        hiddenQuitMenuItem = quitItem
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
