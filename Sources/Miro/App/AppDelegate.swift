import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private let settings = AppSettings.shared
    private let viewModel = TranslationViewModel()
    private lazy var panelController = FloatingPanelController(viewModel: viewModel)
    private let settingsWindowController = SettingsWindowController()
    private var hotKeyManager: HotKeyManager?
    private var selectionManager: SelectionCaptureManager?
    private var selectionOrbController: SelectionOrbController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        NSApp.appearance = settings.colorMode.nsAppearance
        setupHiddenEditMenu()
        setupStatusBarItem()
        setupControllers()

        // 首次启动展示一个优雅的单词海报态，呈现 Liquid Prism 三岛质感
        panelController.showQuickLookupWithText("Serendipity", focusInput: false)
    }

    private func setupControllers() {
        panelController.onOpenSettings = { [weak self] in
            self?.selectionOrbController?.hide()
            self?.panelController.hide()
            self?.settingsWindowController.show()
        }

        selectionManager = SelectionCaptureManager()

        selectionOrbController = SelectionOrbController(settings: settings) { [weak self] in
            self?.handleCaptureAndTranslate()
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
            button.toolTip = "Miro · 液态玻璃翻译"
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
        let quickItem = NSMenuItem(title: "唤出 / 隐藏查词窗 (\(toggleHint))", action: #selector(openQuickLookup), keyEquivalent: "")
        quickItem.target = self
        menu.addItem(quickItem)

        let clipItem = NSMenuItem(title: "翻译当前剪贴板", action: #selector(translateClipboard), keyEquivalent: "")
        clipItem.target = self
        menu.addItem(clipItem)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "偏好设置与模型…", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "退出 Miro", action: #selector(quitApp), keyEquivalent: "q")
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

    @objc private func openSettings() {
        selectionOrbController?.hide()
        panelController.hide()
        settingsWindowController.show()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }

    // MARK: - Hidden Edit Menu for Cmd+C/V/X/A/Z

    private func setupHiddenEditMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu()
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

        NSApp.mainMenu = mainMenu
    }
}
