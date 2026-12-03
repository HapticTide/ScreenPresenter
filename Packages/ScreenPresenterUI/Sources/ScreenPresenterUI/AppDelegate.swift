//
//  AppDelegate.swift
//  ScreenPresenter
//
//  Created by Sun on 2025/12/22.
//
//  应用程序入口
//  配置主窗口和应用状态
//

import AppKit
import ScreenPresenterCore
import AVFoundation
import Combine

// MARK: - 应用程序委托

public final class AppDelegate: NSObject, NSApplicationDelegate {
    public override init() {
        super.init()
    }

    // MARK: - 窗口

    private var mainWindow: NSWindow?
    private var mainViewController: MainViewController?

    // MARK: - 工具栏

    private var windowToolbar: NSToolbar?
    private var refreshToolbarItem: NSToolbarItem?
    private var toggleBezelToolbarItem: NSToolbarItem?
    private var preventSleepToolbarItem: NSToolbarItem?
    private var swapPanelsToolbarItem: NSToolbarItem?
    private var recordingToolbarItem: NSToolbarItem?
    private var recordingOutputToolbarItem: NSToolbarItem?
    private let recordingLibrary = RecordingLibrary()
    private var recordingHistoryWindowController: NSWindowController?
    /// 已提示过的录制失败消息，避免状态发布器重复触发时反复弹 Toast。
    private var lastRecordingFailureMessage: String?
    private var notesToggleToolbarItem: NSToolbarItem?
    private var isRefreshing: Bool = false
    private var cancellables = Set<AnyCancellable>()

    // MARK: - 菜单项

    private var bezelMenuItem: NSMenuItem?
    private var preventSleepMenuItem: NSMenuItem?
    private var tvEnhanceMenuItem: NSMenuItem?
    private var notesToggleMenuItem: NSMenuItem?
    private let repositoryHomepageURL = URL(string: "https://github.com/HapticTide/ScreenPresenter")!
    private var repositoryIssuesURL: URL { repositoryHomepageURL.appendingPathComponent("issues") }

    // MARK: - 关闭状态

    private var isTerminationCloseApproved = false
    private var isTerminationCleanupInProgress = false
    private var isCaptureQuitConfirmationPresented = false
    private var quitConfirmationShortcutMonitor: Any?
    /// 当前投屏退出确认的结果回调,供快捷键监视器在弹窗展示时直接结算。
    private var pendingCaptureQuitCompletion: ((Bool) -> Void)?

    // MARK: - 应用生命周期

    @MainActor
    public func applicationDidFinishLaunching(_ notification: Notification) {
        AppLogger.app.info("应用启动")

        // 应用用户外观设置（跟随系统 / 亮色 / 暗色）
        applyAppearance()

        // 创建主菜单（纯代码 AppKit 应用必须）
        setupMainMenu()

        // 启用 CoreMediaIO 屏幕捕获设备
        let dalEnabled = IOSScreenMirrorActivator.shared.enableDALDevices()
        AppLogger.app.info("DAL 设备启用结果: \(dalEnabled)")

        // 请求摄像头权限（iOS 设备投屏需要）
        requestCameraPermission()

        // 创建主窗口
        setupMainWindow()

        // 监听语言变更
        setupLanguageObserver()

        // 启动捕获电源协调器（管理防休眠）
        CapturePowerCoordinator.shared.start()

        // 初始化自动更新管理器
        UpdateManager.shared.initialize()

        // 初始化应用状态
        Task {
            AppLogger.app.info("开始异步初始化应用状态...")
            await AppState.shared.initialize()
            AppLogger.app.info("应用状态初始化完成")
        }
    }

    private func setupLanguageObserver() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleLanguageChange),
            name: LocalizationManager.languageDidChangeNotification,
            object: nil
        )

        // 监听 bezel 可见性变化
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleBezelVisibilityChange),
            name: .deviceBezelVisibilityDidChange,
            object: nil
        )

        // 监听防休眠设置变化
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handlePreventSleepSettingChange),
            name: .preventAutoLockSettingDidChange,
            object: nil
        )

        // 监听便签面板可见性变化
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleNotesPanelVisibilityChange),
            name: .notesPanelVisibilityDidChange,
            object: nil
        )

        // 监听电视演示增强开关变化
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleTVEnhanceSettingChange),
            name: .tvPresentationEnhanceDidChange,
            object: nil
        )

        // 监听应用外观模式变化
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleAppearanceSettingChange),
            name: .appAppearanceDidChange,
            object: nil
        )
    }

    @objc private func handleAppearanceSettingChange() {
        applyAppearance()
        mainViewController?.refreshBackgroundAppearance()
    }

    private func applyAppearance() {
        NSApp.appearance = UserPreferences.shared.appAppearance.nsAppearance
    }

    @objc private func handleTVEnhanceSettingChange() {
        tvEnhanceMenuItem?.state = UserPreferences.shared.tvPresentationEnhanceEnabled ? .on : .off
    }

    @objc private func handleNotesPanelVisibilityChange() {
        updateNotesToolbarAndMenu()
    }

    @objc private func handleBezelVisibilityChange() {
        // 更新工具栏按钮图标
        if let item = toggleBezelToolbarItem {
            updateBezelToolbarItemImage(item)
        }
        // 更新菜单项状态
        bezelMenuItem?.state = UserPreferences.shared.showDeviceBezel ? .on : .off
    }

    @objc private func handlePreventSleepSettingChange() {
        // 更新工具栏按钮图标
        if let item = preventSleepToolbarItem {
            updatePreventSleepToolbarItemImage(item)
        }
        // 更新菜单项状态
        preventSleepMenuItem?.state = UserPreferences.shared.preventAutoLockDuringCapture ? .on : .off
    }

    @MainActor
    @objc private func handleLanguageChange() {
        // 重建主菜单
        setupMainMenu()

        // 更新主窗口标题
        mainWindow?.title = L10n.window.main

        // 重建工具栏以更新按钮文字
        if let window = mainWindow {
            rebuildWindowToolbar(for: window)
        }

        // 通知主视图控制器更新本地化文本
        mainViewController?.updateLocalizedTexts()
    }

    @MainActor
    private func rebuildWindowToolbar(for window: NSWindow) {
        // 移除旧工具栏
        window.toolbar = nil
        refreshToolbarItem = nil
        toggleBezelToolbarItem = nil
        preventSleepToolbarItem = nil
        swapPanelsToolbarItem = nil
        recordingToolbarItem = nil
        recordingOutputToolbarItem = nil
        recordingHistoryWindowController?.close()
        recordingHistoryWindowController = nil
        notesToggleToolbarItem = nil

        // 创建新工具栏
        setupWindowToolbar(for: window)
        updateRecordingUI()
    }

    /// 请求摄像头权限
    private func requestCameraPermission() {
        let status = AVCaptureDevice.authorizationStatus(for: .video)

        switch status {
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { _ in }
        case .denied:
            AppLogger.app.warning("摄像头权限已被拒绝，请在系统设置中开启")
        case .authorized, .restricted:
            break
        @unknown default:
            break
        }
    }

    public func applicationWillTerminate(_ notification: Notification) {
        AppLogger.app.info("应用即将退出")

        // 停止捕获电源协调器（释放防休眠 assertion）
        CapturePowerCoordinator.shared.stop()

        // 异步资源清理已在 applicationShouldTerminate 的 terminateLater 阶段完成。
        // 此回调不能等待 Task，不能再把录制收尾放到这里。
    }

    public func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if isTerminationCloseApproved {
            return .terminateNow
        }

        if isTerminationCleanupInProgress {
            return .terminateLater
        }

        // 二次退出请求跳过确认，但仍进入 terminateLater 清理流程。
        // 视频 writer 必须完成 finishWriting，不能直接 terminateNow。
        if isCaptureQuitConfirmationPresented {
            confirmPendingCaptureQuit()
            return .terminateLater
        }

        if hasActiveCaptureSession {
            presentCaptureQuitConfirmation { [weak self] confirmed in
                self?.replyCaptureQuitToTermination(confirmed)
            }
            return .terminateLater
        }

        beginTerminationCleanup()
        return .terminateLater
    }

    private var hasActiveCaptureSession: Bool {
        MainActor.assumeIsolated {
            AppState.shared.iosCapturing || AppState.shared.androidCapturing
        }
    }

    private var activeCaptureSessionCount: Int {
        MainActor.assumeIsolated {
            var count = 0
            if AppState.shared.iosCapturing {
                count += 1
            }
            if AppState.shared.androidCapturing {
                count += 1
            }
            return count
        }
    }

    /// 将投屏退出确认结果结算到 AppKit 终止流程:记录审批结果并回复。
    private func replyCaptureQuitToTermination(_ confirmed: Bool) {
        guard confirmed else {
            NSApp.reply(toApplicationShouldTerminate: false)
            return
        }
        beginTerminationCleanup()
    }

    /// AppKit 不会等待 applicationWillTerminate 中启动的异步 Task。
    /// 因此必须在 terminateLater 阶段完成录制、Helper 和设备清理，再允许进程退出。
    private func beginTerminationCleanup() {
        guard !isTerminationCleanupInProgress else { return }
        isTerminationCleanupInProgress = true

        Task { @MainActor [weak self] in
            guard let self else {
                NSApp.reply(toApplicationShouldTerminate: false)
                return
            }
            await AppState.shared.cleanup()
            self.isTerminationCleanupInProgress = false
            self.isTerminationCloseApproved = true
            NSApp.reply(toApplicationShouldTerminate: true)
        }
    }

    /// 展示"投屏中退出"二次确认。必须在主窗口仍可见时调用,否则 sheet 会贴到已关闭的窗口上。
    /// - Parameter completion: 用户选择结果,true 表示确认退出。
    private func presentCaptureQuitConfirmation(completion: @escaping (Bool) -> Void) {
        guard !isCaptureQuitConfirmationPresented else {
            completion(false)
            return
        }
        isCaptureQuitConfirmationPresented = true

        let alert = NSAlert()
        alert.messageText = L10n.alert.quitConfirmMessage
        let sessionCount = max(activeCaptureSessionCount, 1)
        alert.informativeText = [
            L10n.alert.quitConfirmImpactMessage(sessionCount),
            L10n.alert.quitConfirmShortcutHint,
        ].joined(separator: "\n\n")
        alert.alertStyle = .warning
        alert.icon = NSApp.applicationIconImage
        alert.addButton(withTitle: L10n.alert.quit)
        alert.addButton(withTitle: L10n.alert.cancel)

        startQuitConfirmationShortcutMonitor()

        let complete: (Bool) -> Void = { [weak self] confirmed in
            guard let self else { return }
            self.stopQuitConfirmationShortcutMonitor()
            self.isCaptureQuitConfirmationPresented = false
            self.pendingCaptureQuitCompletion = nil
            completion(confirmed)
        }
        pendingCaptureQuitCompletion = complete

        if let mainWindow, mainWindow.isVisible {
            alert.beginSheetModal(for: mainWindow) { response in
                complete(response == .alertFirstButtonReturn)
            }
        } else {
            complete(alert.runModal() == .alertFirstButtonReturn)
        }
    }

    private func startQuitConfirmationShortcutMonitor() {
        guard quitConfirmationShortcutMonitor == nil else { return }
        quitConfirmationShortcutMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            guard self.isCaptureQuitConfirmationPresented else { return event }
            let key = event.charactersIgnoringModifiers?.lowercased()
            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard modifiers.contains(.command), key == "q" else { return event }

            self.confirmPendingCaptureQuit()
            return nil
        }
    }

    /// 跳过当前投屏退出确认，但仍通过原 terminateLater 回调完成异步资源清理。
    private func confirmPendingCaptureQuit() {
        if let mainWindow, let sheet = mainWindow.attachedSheet {
            mainWindow.endSheet(sheet, returnCode: .alertFirstButtonReturn)
        } else {
            // 无 sheet（极少数窗口不可见的兜底路径）时，直接以“确认”结算当前退出流程。
            pendingCaptureQuitCompletion?(true)
        }
    }

    private func stopQuitConfirmationShortcutMonitor() {
        guard let quitConfirmationShortcutMonitor else { return }
        NSEvent.removeMonitor(quitConfirmationShortcutMonitor)
        self.quitConfirmationShortcutMonitor = nil
    }

    public func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    public func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }

    // MARK: - 主菜单设置

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        // 应用菜单
        let appMenu = NSMenu()
        let appMenuItem = NSMenuItem()
        appMenuItem.submenu = appMenu

        appMenu.addItem(
            withTitle: L10n.menu.about,
            action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
            keyEquivalent: ""
        )
        appMenu.addItem(NSMenuItem.separator())

        // 检查更新
        let checkUpdatesItem = appMenu.addItem(
            withTitle: L10n.menu.checkForUpdates,
            action: #selector(checkForUpdates(_:)),
            keyEquivalent: ""
        )
        checkUpdatesItem.image = NSImage(systemSymbolName: "arrow.triangle.2.circlepath", accessibilityDescription: nil)

        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(
            withTitle: L10n.menu.preferences,
            action: #selector(showPreferences(_:)),
            keyEquivalent: ","
        )
        appMenu.addItem(NSMenuItem.separator())

        let servicesMenu = NSMenu()
        let servicesItem = appMenu.addItem(
            withTitle: L10n.menu.services,
            action: nil,
            keyEquivalent: ""
        )
        servicesItem.submenu = servicesMenu
        NSApp.servicesMenu = servicesMenu

        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(
            withTitle: L10n.menu.hide,
            action: #selector(NSApplication.hide(_:)),
            keyEquivalent: "h"
        )
        let hideOthersItem = appMenu.addItem(
            withTitle: L10n.menu.hideOthers,
            action: #selector(NSApplication.hideOtherApplications(_:)),
            keyEquivalent: "h"
        )
        hideOthersItem.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(
            withTitle: L10n.menu.showAll,
            action: #selector(NSApplication.unhideAllApplications(_:)),
            keyEquivalent: ""
        )
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(
            withTitle: L10n.menu.quit,
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )

        mainMenu.addItem(appMenuItem)

        // 捕获菜单（设备 + 显示）
        let captureMenu = NSMenu(title: L10n.menu.capture)
        let captureMenuItem = NSMenuItem()
        captureMenuItem.submenu = captureMenu

        let refreshItem = captureMenu.addItem(
            withTitle: L10n.menu.refreshDevices,
            action: #selector(refreshDevices(_:)),
            keyEquivalent: "r"
        )
        refreshItem.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: nil)

        captureMenu.addItem(NSMenuItem.separator())

        // 导出日志
        let exportItem = captureMenu.addItem(
            withTitle: L10n.menu.exportLogs,
            action: #selector(exportLogs(_:)),
            keyEquivalent: "E"
        )
        exportItem.keyEquivalentModifierMask = [.command, .shift]
        exportItem.image = NSImage(systemSymbolName: "square.and.arrow.up", accessibilityDescription: nil)

        captureMenu.addItem(NSMenuItem.separator())

        // 显示/隐藏设备边框
        let bezelItem = captureMenu.addItem(
            withTitle: L10n.menu.toggleDeviceBezel,
            action: #selector(toggleDeviceBezel(_:)),
            keyEquivalent: "B"
        )
        bezelItem.keyEquivalentModifierMask = [.command, .shift]
        bezelItem.image = NSImage(systemSymbolName: "iphone", accessibilityDescription: nil)
        bezelItem.state = UserPreferences.shared.showDeviceBezel ? .on : .off
        bezelMenuItem = bezelItem

        // 禁止息屏
        let sleepItem = captureMenu.addItem(
            withTitle: L10n.menu.togglePreventSleep,
            action: #selector(togglePreventSleep(_:)),
            keyEquivalent: "S"
        )
        sleepItem.keyEquivalentModifierMask = [.command, .shift]
        sleepItem.image = NSImage(systemSymbolName: "lock.display", accessibilityDescription: nil)
        sleepItem.state = UserPreferences.shared.preventAutoLockDuringCapture ? .on : .off
        preventSleepMenuItem = sleepItem

        // 电视演示增强
        let tvEnhanceItem = captureMenu.addItem(
            withTitle: L10n.tvEnhance.title,
            action: #selector(toggleTVPresentationEnhance(_:)),
            keyEquivalent: "T"
        )
        tvEnhanceItem.keyEquivalentModifierMask = [.command, .shift]
        tvEnhanceItem.image = NSImage(systemSymbolName: "tv", accessibilityDescription: nil)
        tvEnhanceItem.state = UserPreferences.shared.tvPresentationEnhanceEnabled ? .on : .off
        tvEnhanceMenuItem = tvEnhanceItem

        captureMenu.addItem(NSMenuItem.separator())

        let closeItem = captureMenu.addItem(
            withTitle: L10n.menu.close,
            action: #selector(NSWindow.performClose(_:)),
            keyEquivalent: "w"
        )
        closeItem.target = nil

        // 编辑菜单（支持便签文本的标准复制/粘贴/撤销/全选）
        let editMenu = NSMenu(title: L10n.menu.edit)
        let editMenuItem = NSMenuItem()
        editMenuItem.submenu = editMenu
        setupEditMenuItems(in: editMenu)

        // 便签菜单
        let notesMenu = NSMenu(title: L10n.notes.menu)
        let notesMenuItem = NSMenuItem()
        notesMenuItem.submenu = notesMenu

        let toggleNotesItem = notesMenu.addItem(
            withTitle: L10n.notes.toggle,
            action: #selector(toggleNotesPanel(_:)),
            keyEquivalent: "m"
        )
        toggleNotesItem.keyEquivalentModifierMask = [.command, .shift]
        toggleNotesItem.image = symbolImage("note.text")
        toggleNotesItem.state = UserPreferences.shared.notesPanelVisible ? .on : .off
        notesToggleMenuItem = toggleNotesItem

        let positionMenu = NSMenu(title: L10n.notes.position)
        for position in NotesPanelPosition.allCases {
            let item = positionMenu.addItem(
                withTitle: position.displayName,
                action: #selector(setNotesPanelPosition(_:)),
                keyEquivalent: ""
            )
            item.tag = NotesPanelPosition.allCases.firstIndex(of: position) ?? 0
            item.state = (UserPreferences.shared.notesPanelPosition == position) ? .on : .off
            switch position {
            case .center:
                item.image = symbolImage("rectangle.split.3x1")
            case .left:
                item.image = symbolImage("sidebar.left")
            case .right:
                item.image = symbolImage("sidebar.right")
            }
        }
        let positionMenuItem = notesMenu.addItem(
            withTitle: L10n.notes.position,
            action: nil,
            keyEquivalent: ""
        )
        positionMenuItem.submenu = positionMenu
        positionMenuItem.image = symbolImage("rectangle.split.3x1")

        mainMenu.addItem(editMenuItem)
        mainMenu.addItem(captureMenuItem)
        mainMenu.addItem(notesMenuItem)

        // 窗口菜单
        let windowMenu = NSMenu(title: L10n.menu.window)
        let windowMenuItem = NSMenuItem()
        windowMenuItem.submenu = windowMenu

        windowMenu.addItem(
            withTitle: L10n.menu.minimize,
            action: #selector(NSWindow.performMiniaturize(_:)),
            keyEquivalent: "m"
        )
        windowMenu.addItem(
            withTitle: L10n.menu.zoom,
            action: #selector(NSWindow.performZoom(_:)),
            keyEquivalent: ""
        )
        windowMenu.addItem(NSMenuItem.separator())
        windowMenu.addItem(
            withTitle: L10n.menu.bringAllToFront,
            action: #selector(NSApplication.arrangeInFront(_:)),
            keyEquivalent: ""
        )

        mainMenu.addItem(windowMenuItem)
        NSApp.windowsMenu = windowMenu

        // 帮助菜单
        let helpMenu = NSMenu(title: L10n.menu.help)
        let helpMenuItem = NSMenuItem()
        helpMenuItem.submenu = helpMenu
        let githubHomeItem = helpMenu.addItem(
            withTitle: L10n.menu.githubHomepage,
            action: #selector(openGitHubHomepage(_:)),
            keyEquivalent: ""
        )
        githubHomeItem.target = self
        githubHomeItem.image = symbolImage("house")

        let reportIssueItem = helpMenu.addItem(
            withTitle: L10n.menu.reportIssue,
            action: #selector(reportIssue(_:)),
            keyEquivalent: ""
        )
        reportIssueItem.target = self
        reportIssueItem.image = symbolImage("exclamationmark.bubble")
        mainMenu.addItem(helpMenuItem)
        NSApp.helpMenu = helpMenu

        NSApp.mainMenu = mainMenu
    }

    /// 设置标准编辑菜单项（响应链路自动路由至当前聚焦的文本视图）
    private func setupEditMenuItems(in editMenu: NSMenu) {
        let undoItem = editMenu.addItem(
            withTitle: L10n.menu.undo,
            action: #selector(UndoManager.undo),
            keyEquivalent: "z"
        )
        undoItem.keyEquivalentModifierMask = [.command]
        undoItem.target = nil

        let redoItem = editMenu.addItem(
            withTitle: L10n.menu.redo,
            action: #selector(UndoManager.redo),
            keyEquivalent: "z"
        )
        redoItem.keyEquivalentModifierMask = [.command, .shift]
        redoItem.target = nil

        editMenu.addItem(NSMenuItem.separator())

        let cutItem = editMenu.addItem(
            withTitle: L10n.menu.cut,
            action: #selector(NSText.cut(_:)),
            keyEquivalent: "x"
        )
        cutItem.keyEquivalentModifierMask = [.command]
        cutItem.target = nil

        let copyItem = editMenu.addItem(
            withTitle: L10n.menu.copy,
            action: #selector(NSText.copy(_:)),
            keyEquivalent: "c"
        )
        copyItem.keyEquivalentModifierMask = [.command]
        copyItem.target = nil

        let pasteItem = editMenu.addItem(
            withTitle: L10n.menu.paste,
            action: #selector(NSText.paste(_:)),
            keyEquivalent: "v"
        )
        pasteItem.keyEquivalentModifierMask = [.command]
        pasteItem.target = nil

        let selectAllItem = editMenu.addItem(
            withTitle: L10n.menu.selectAll,
            action: #selector(NSText.selectAll(_:)),
            keyEquivalent: "a"
        )
        selectAllItem.keyEquivalentModifierMask = [.command]
        selectAllItem.target = nil
    }
    // MARK: - 窗口设置

    @MainActor
    private func setupMainWindow() {
        // 创建主视图控制器
        mainViewController = MainViewController()

        // 创建窗口
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1200, height: 800),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        window.title = L10n.window.main
        window.titlebarSeparatorStyle = .none
        window.titlebarAppearsTransparent = true
        window.minSize = NSSize(width: 800, height: 600)
        window.contentViewController = mainViewController
        window.center()
        window.setFrameAutosaveName("MainWindow")

        // 设置窗口工具栏
        setupWindowToolbar(for: window)
        setupRecordingObservation()

        // 设置窗口代理
        window.delegate = self

        // 显示窗口
        window.makeKeyAndOrderFront(nil)
        mainWindow = window

        // 激活应用（确保窗口显示在最前面）
        NSApp.activate(ignoringOtherApps: true)

        AppLogger.app.info("主窗口已创建")
    }

    private func setupWindowToolbar(for window: NSWindow) {
        let toolbar = NSToolbar(identifier: "MainToolbar")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = false
        toolbar.showsBaselineSeparator = false

        window.toolbar = toolbar
        windowToolbar = toolbar
    }

    @MainActor
    private func setupRecordingObservation() {
        AppState.shared.recordingService.stateChangedPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in
                self?.updateRecordingUI()
                self?.surfaceRecordingFailureIfNeeded()
            }
            .store(in: &cancellables)
    }

    /// 被动停录（磁盘不足/写失败等）时经状态发布器弹出错误提示，仅在新消息出现时提示一次。
    @MainActor
    private func surfaceRecordingFailureIfNeeded() {
        guard case let .failed(message) = AppState.shared.recordingService.state else {
            lastRecordingFailureMessage = nil
            return
        }
        guard message != lastRecordingFailureMessage else { return }
        lastRecordingFailureMessage = message
        ToastView.error(message, in: mainWindow)
    }
}

// MARK: - 窗口代理

extension AppDelegate: NSWindowDelegate {
    public func windowShouldClose(_ sender: NSWindow) -> Bool {
        if sender == recordingHistoryWindowController?.window {
            recordingHistoryWindowController = nil
            return true
        }

        guard sender == mainWindow else {
            return true
        }

        if isTerminationCloseApproved {
            return true
        }

        // 投屏进行中时，在窗口仍可见时先弹退出确认，避免窗口关闭后确认框循环弹出。
        if hasActiveCaptureSession {
            presentCaptureQuitConfirmation { [weak self] confirmed in
                guard let self, confirmed else { return }
                self.isTerminationCloseApproved = true
                NSApp.terminate(nil)
            }
            return false
        }

        return true
    }

    public func windowWillClose(_ notification: Notification) {
        AppLogger.app.info("主窗口即将关闭")
        isTerminationCloseApproved = false
    }

    public func windowDidResize(_ notification: Notification) {
        // 通知渲染器更新尺寸
        mainViewController?.handleWindowResize()
    }

    public func windowWillEnterFullScreen(_ notification: Notification) {
        // 在全屏动画开始前更新状态，避免动画过程中布局跳动
        mainViewController?.handleFullScreenChange(isFullScreen: true)
    }

    public func windowWillExitFullScreen(_ notification: Notification) {
        // 在退出全屏动画开始前更新状态，避免动画过程中布局跳动
        mainViewController?.handleFullScreenChange(isFullScreen: false)
    }

    public func windowDidExitFullScreen(_ notification: Notification) {
        // 退出全屏动画完成后，确保 toolbar 正确恢复显示
        mainViewController?.ensureToolbarVisible()
    }
}

// MARK: - 菜单操作

extension AppDelegate {
    @MainActor
    @IBAction public func showPreferences(_ sender: Any?) {
        SettingsWindowManager.shared.show()
    }

    @IBAction func checkForUpdates(_ sender: Any?) {
        UpdateManager.shared.checkForUpdates()
    }

    @IBAction func openGitHubHomepage(_ sender: Any?) {
        openExternalLink(repositoryHomepageURL)
    }

    @IBAction func reportIssue(_ sender: Any?) {
        openExternalLink(repositoryIssuesURL)
    }

    @IBAction func refreshDevices(_ sender: Any?) {
        guard !isRefreshing else { return }

        startRefreshLoading()

        Task {
            await AppState.shared.refreshDevices()
            await MainActor.run {
                stopRefreshLoading()
                showRefreshToast()
            }
        }
    }

    /// 导出日志
    @IBAction func exportLogs(_ sender: Any?) {
        guard let window = mainWindow else { return }

        let savePanel = NSSavePanel()
        savePanel.nameFieldStringValue = "ScreenPresenter_logs_\(formattedTimestamp()).log"
        savePanel.allowedContentTypes = [.plainText, .log]
        savePanel.canCreateDirectories = true

        savePanel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = savePanel.url else { return }
            self?.collectAndExportLogs(to: url)
        }
    }

    private func openExternalLink(_ url: URL) {
        guard NSWorkspace.shared.open(url) else {
            NSSound.beep()
            AppLogger.app.error("打开外部链接失败: \(url.absoluteString)")
            return
        }
    }

    /// 格式化时间戳用于文件名
    private func formattedTimestamp() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        return formatter.string(from: Date())
    }

    /// 收集并导出日志
    private func collectAndExportLogs(to url: URL) {
        Task {
            do {
                let logs = try await collectSystemLogs()
                try logs.write(to: url, atomically: true, encoding: .utf8)

                await MainActor.run {
                    // 显示成功提示并打开 Finder 选中文件
                    ToastView.success(L10n.toast.exportLogsSuccess, in: mainWindow)
                    NSWorkspace.shared.selectFile(
                        url.path,
                        inFileViewerRootedAtPath: url.deletingLastPathComponent().path
                    )
                }
            } catch {
                await MainActor.run {
                    ToastView.error(L10n.toast.exportLogsFailed(error.localizedDescription), in: mainWindow)
                }
            }
        }
    }

    /// 从系统日志收集应用日志
    private func collectSystemLogs() async throws -> String {
        let bundleId = Bundle.main.bundleIdentifier ?? "com.haptictide.ScreenPresenter"
        var allLogs = ""

        // 添加头部信息
        let header = """
        ========================================
        ScreenPresenter Log Export
        ========================================
        Export Time: \(ISO8601DateFormatter().string(from: Date()))
        Bundle ID: \(bundleId)
        App Version: \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown")
        Build: \(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "Unknown")
        macOS: \(ProcessInfo.processInfo.operatingSystemVersionString)
        ========================================

        """
        allLogs += header

        // 收集应用日志（info 级别以上，使用 --info 标志）
        let appLogs = try await runLogCommand([
            "show",
            "--predicate", "subsystem == '\(bundleId)'",
            "--last", "1h",
            "--style", "compact",
            "--info", // 包含 info 级别日志
        ])
        allLogs += "\n--- Application Logs ---\n"
        allLogs += appLogs.isEmpty ? "(No logs found)\n" : appLogs

        // 添加内存中的日志缓存（如果有）
        let cachedLogs = LogBuffer.shared.getLogs()
        if !cachedLogs.isEmpty {
            allLogs += "\n--- In-Memory Log Buffer ---\n"
            allLogs += cachedLogs.joined(separator: "\n")
            allLogs += "\n"
        }

        return allLogs
    }

    /// 执行 log 命令并返回输出
    private func runLogCommand(_ arguments: [String]) async throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/log")
        process.arguments = arguments

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        try process.run()
        process.waitUntilExit()

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        return String(data: data, encoding: .utf8) ?? ""
    }

    @IBAction func toggleDeviceBezel(_ sender: Any?) {
        UserPreferences.shared.showDeviceBezel.toggle()
        // 更新工具栏按钮图标
        if let item = toggleBezelToolbarItem {
            updateBezelToolbarItemImage(item)
        }
    }

    @IBAction func togglePreventSleep(_ sender: Any?) {
        UserPreferences.shared.preventAutoLockDuringCapture.toggle()
        // 更新工具栏按钮图标
        if let item = preventSleepToolbarItem {
            updatePreventSleepToolbarItemImage(item)
        }
    }

    @IBAction func toggleTVPresentationEnhance(_ sender: Any?) {
        UserPreferences.shared.tvPresentationEnhanceEnabled.toggle()
    }

    private func startRefreshLoading() {
        isRefreshing = true
        refreshToolbarItem?.isEnabled = false
    }

    private func stopRefreshLoading() {
        isRefreshing = false
        refreshToolbarItem?.isEnabled = true
    }

    @MainActor
    private func showRefreshToast() {
        ToastView.success(L10n.toolbar.refreshComplete, in: mainWindow)
    }

    // MARK: - 录制操作

    @IBAction func toggleRecording(_ sender: Any?) {
        let recordingService = AppState.shared.recordingService

        if recordingService.state.isRecording {
            Task {
                let directory = await recordingService.stopRecording()
                await MainActor.run {
                    updateRecordingUI()
                }
                if let directory {
                    await presentRecordingSavedToast(directory: directory)
                }
            }
            return
        }

        Task {
            do {
                try await recordingService.startRecording()
                await MainActor.run {
                    updateRecordingUI()
                    presentRecordingStartToast(audioStatus: recordingService.audioStatus)
                }
            } catch {
                // 失败提示统一由 setupRecordingObservation 监听 .failed 状态弹出，避免重复。
                await MainActor.run {
                    updateRecordingUI()
                }
            }
        }
    }

    /// 停录成功提示：能构建出会话则带「回放」动作按钮，点击直接打开回放；否则退回普通提示。
    /// 不自动弹窗，避免投屏时打断画面或暴露给观众。
    @MainActor
    private func presentRecordingSavedToast(directory: URL) async {
        guard let session = await recordingLibrary.makeSession(from: directory) else {
            ToastView.success(L10n.recording.saved, in: mainWindow)
            return
        }
        ToastView.success(
            L10n.recording.saved,
            actionTitle: L10n.recording.replay,
            in: mainWindow
        ) { [weak self] in
            self?.mainViewController?.showRecordingReplay(session: session)
        }
    }

    /// 按音频轨道状态弹出录制开始提示：有音频用 success，缺音频按成因用 warning 分别告知。
    @MainActor
    private func presentRecordingStartToast(audioStatus: RecordingAudioStatus) {
        switch audioStatus {
        case .enabled, .disabled:
            // 正常录音，或用户主动关闭麦克风：均属预期，用 success。
            ToastView.success(L10n.recording.started, in: mainWindow)
        case .noDevice:
            ToastView.warning(L10n.recording.startedNoMicrophoneDevice, in: mainWindow)
        case .permissionDenied:
            ToastView.warning(L10n.recording.startedMicrophoneDenied, in: mainWindow)
        case .unavailable:
            ToastView.warning(L10n.recording.startedMicrophoneUnavailable, in: mainWindow)
        }
    }

    @objc private func showRecordingHistory(_ sender: Any?) {
        let historyView = RecordingHistoryPopoverView(
            frame: NSRect(x: 0, y: 0, width: 560, height: 400)
        )
        historyView.configure(sessions: [])

        let contentViewController = NSViewController()
        contentViewController.view = historyView

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: historyView.frame.size),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = L10n.recording.historyTitle
        window.contentViewController = contentViewController
        window.delegate = self
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 520, height: 320)

        let windowController = NSWindowController(window: window)

        historyView.onRevealDirectory = { [weak self, weak window] session in
            self?.dismissRecordingHistoryWindow(window)
            NSWorkspace.shared.activateFileViewerSelecting([session.directory])
        }

        historyView.onReplay = { [weak self, weak window] session in
            self?.dismissRecordingHistoryWindow(window)
            self?.mainViewController?.showRecordingReplay(session: session)
        }

        historyView.onDeleteSession = { [weak self, weak historyView] session in
            self?.confirmAndDeleteRecording(session, in: historyView)
        }

        dismissRecordingHistoryWindow(recordingHistoryWindowController?.window)
        recordingHistoryWindowController = windowController

        positionRecordingHistoryWindow(window)
        windowController.showWindow(nil)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)

        reloadRecordingHistory(into: historyView)
    }

    /// 扫描并刷新历史列表，同时更新总占用摘要。
    private func reloadRecordingHistory(into historyView: RecordingHistoryPopoverView) {
        Task { @MainActor [weak self, weak historyView] in
            guard let self, let historyView else { return }
            do {
                let sessions = try await recordingLibrary.scanSessions()
                historyView.configure(sessions: sessions, summaryText: historySummaryText(for: sessions))
            } catch {
                AppLogger.capture.error("读取录制历史失败: \(error.localizedDescription)")
                historyView.configure(sessions: [])
            }
        }
    }

    private func historySummaryText(for sessions: [RecordingSession]) -> String {
        guard !sessions.isEmpty else { return "" }
        let bytes = recordingLibrary.totalSize(of: sessions)
        let sizeText = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
        return L10n.recording.historySummary(sessions.count, sizeText)
    }

    /// 弹确认框，确认后将会话移入废纸篓并刷新列表。
    private func confirmAndDeleteRecording(
        _ session: RecordingSession,
        in historyView: RecordingHistoryPopoverView?
    ) {
        guard let historyView, let window = recordingHistoryWindowController?.window else { return }

        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L10n.recording.deleteConfirmTitle
        alert.informativeText = L10n.recording.deleteConfirmMessage(session.directory.lastPathComponent)
        alert.addButton(withTitle: L10n.recording.deleteConfirmButton)
        alert.addButton(withTitle: L10n.recording.cancel)

        alert.beginSheetModal(for: window) { [weak self, weak historyView] response in
            guard response == .alertFirstButtonReturn, let self, let historyView else { return }
            do {
                try self.recordingLibrary.deleteSession(session)
                self.reloadRecordingHistory(into: historyView)
            } catch {
                AppLogger.capture.error("删除录制失败: \(error.localizedDescription)")
                // beginSheetModal 的 completion 在主线程回调，断言主线程隔离以调用 @MainActor 的 Toast。
                MainActor.assumeIsolated {
                    ToastView.error(L10n.recording.deleteFailed, in: window)
                }
            }
        }
    }

    private func positionRecordingHistoryWindow(_ window: NSWindow) {
        guard let mainWindow else {
            window.center()
            return
        }

        let mainFrame = mainWindow.frame
        let windowSize = window.frame.size
        let origin = NSPoint(
            x: mainFrame.midX - windowSize.width / 2,
            y: mainFrame.midY - windowSize.height / 2
        )
        window.setFrameOrigin(origin)
    }

    private func dismissRecordingHistoryWindow(_ window: NSWindow?) {
        guard let window else {
            recordingHistoryWindowController = nil
            return
        }

        window.close()
        recordingHistoryWindowController = nil
    }

    // MARK: - 面板交换操作

    @IBAction func swapPanels(_ sender: Any?) {
        mainViewController?.swapPanels()
    }

    // MARK: - 便签面板操作

    @IBAction func toggleNotesPanel(_ sender: Any?) {
        mainViewController?.toggleNotesPanel()
        updateNotesToolbarAndMenu()
    }

    @objc private func setNotesPanelPosition(_ sender: NSMenuItem) {
        guard sender.tag < NotesPanelPosition.allCases.count else { return }
        let position = NotesPanelPosition.allCases[sender.tag]
        UserPreferences.shared.notesPanelPosition = position
        mainViewController?.setNotesPanelPosition(position)

        if let positionMenu = sender.menu {
            for item in positionMenu.items {
                item.state = item.tag == sender.tag ? .on : .off
            }
        }
    }

    private func updateNotesToolbarAndMenu() {
        let isVisible = UserPreferences.shared.notesPanelVisible
        if let item = notesToggleToolbarItem {
            updateNotesToggleToolbarItemImage(item)
        }
        notesToggleMenuItem?.state = isVisible ? .on : .off
    }

    private func updateNotesToggleToolbarItemImage(_ item: NSToolbarItem) {
        let isVisible = UserPreferences.shared.notesPanelVisible
        let symbolName = isVisible ? "note.text.badge.plus" : "note.text"
        item.image = NSImage(
            systemSymbolName: symbolName,
            accessibilityDescription: L10n.notes.tooltip
        )
    }

    @MainActor
    private func updateRecordingUI() {
        let service = AppState.shared.recordingService
        let isRecording = service.state.isRecording

        if let item = recordingToolbarItem {
            item.isEnabled = !service.state.isStopping
            updateRecordingToolbarItemImage(item)
        }

        updateRecordingOutputToolbarPresence(true)

        if let item = recordingOutputToolbarItem {
            updateRecordingHistoryToolbarItemImage(item)
        }

        mainViewController?.setRecordingIndicatorVisible(isRecording, elapsedSeconds: service.elapsedSeconds)
    }

    @MainActor
    private func updateRecordingOutputToolbarPresence(_ shouldShow: Bool) {
        guard let toolbar = windowToolbar else { return }

        let items = toolbar.items
        let outputIndex = items.firstIndex { $0.itemIdentifier == ToolbarItemIdentifier.recordingOutput }

        if shouldShow {
            guard outputIndex == nil else { return }

            let insertIndex: Int = if let recordingIndex = items.firstIndex(where: { $0.itemIdentifier == ToolbarItemIdentifier.recording }) {
                recordingIndex + 1
            } else {
                items.count
            }
            toolbar.insertItem(withItemIdentifier: ToolbarItemIdentifier.recordingOutput, at: insertIndex)
        } else if let outputIndex, recordingOutputToolbarItem == nil {
            toolbar.removeItem(at: outputIndex)
            recordingOutputToolbarItem = nil
        }
    }

    @MainActor
    private func updateRecordingToolbarItemImage(_ item: NSToolbarItem) {
        let isRecording = AppState.shared.recordingService.state.isRecording
        let symbolName = isRecording ? "stop.circle.fill" : "record.circle"
        item.label = isRecording ? L10n.recording.stop : L10n.recording.record
        item.paletteLabel = L10n.recording.record
        item.toolTip = isRecording ? L10n.recording.stop : L10n.recording.record
        item.image = NSImage(
            systemSymbolName: symbolName,
            accessibilityDescription: item.toolTip
        )
    }

    @MainActor
    private func updateRecordingHistoryToolbarItemImage(_ item: NSToolbarItem) {
        let image = NSImage(
            systemSymbolName: "clock.arrow.circlepath",
            accessibilityDescription: L10n.recording.openHistory
        )

        item.label = L10n.recording.openHistory
        item.paletteLabel = L10n.recording.openHistory
        item.toolTip = L10n.recording.openHistory
        item.image = image
    }

    private func symbolImage(_ name: String) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)
    }
}

// MARK: - 工具栏代理

extension AppDelegate: NSToolbarDelegate {
    private enum ToolbarItemIdentifier {
        static let recording = NSToolbarItem.Identifier("recording")
        static let recordingOutput = NSToolbarItem.Identifier("recordingOutput")
        static let swapPanels = NSToolbarItem.Identifier("swapPanels")
        static let refresh = NSToolbarItem.Identifier("refresh")
        static let toggleBezel = NSToolbarItem.Identifier("toggleBezel")
        static let preventSleep = NSToolbarItem.Identifier("preventSleep")
        static let preferences = NSToolbarItem.Identifier("preferences")
        static let notesToggle = NSToolbarItem.Identifier("notesToggle")
        static let flexibleSpace = NSToolbarItem.Identifier.flexibleSpace
    }

    public func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [
            ToolbarItemIdentifier.refresh,
            .space,
            ToolbarItemIdentifier.notesToggle,
            .space,
            ToolbarItemIdentifier.swapPanels,
            .space,
            ToolbarItemIdentifier.recording,
            ToolbarItemIdentifier.recordingOutput,
            .space,
            ToolbarItemIdentifier.preferences,
        ]
    }

    public func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [
            ToolbarItemIdentifier.refresh,
            ToolbarItemIdentifier.notesToggle,
            ToolbarItemIdentifier.swapPanels,
            ToolbarItemIdentifier.recording,
            ToolbarItemIdentifier.recordingOutput,
            ToolbarItemIdentifier.preferences,
            .flexibleSpace,
            .space,
        ]
    }

    public func toolbar(
        _ toolbar: NSToolbar,
        itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
        willBeInsertedIntoToolbar flag: Bool
    ) -> NSToolbarItem? {
        switch itemIdentifier {
        case ToolbarItemIdentifier.recording:
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            item.target = self
            item.action = #selector(toggleRecording(_:))
            recordingToolbarItem = item
            updateRecordingToolbarItemImage(item)
            return item

        case ToolbarItemIdentifier.recordingOutput:
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            item.target = self
            item.action = #selector(showRecordingHistory(_:))
            recordingOutputToolbarItem = item
            updateRecordingHistoryToolbarItemImage(item)
            return item

        case ToolbarItemIdentifier.swapPanels:
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            item.label = L10n.toolbar.swapPanels
            item.paletteLabel = L10n.toolbar.swapPanels
            item.toolTip = L10n.toolbar.swapPanelsTooltip
            item.image = NSImage(
                systemSymbolName: "arrow.left.arrow.right",
                accessibilityDescription: L10n.toolbar.swapPanels
            )
            item.target = self
            item.action = #selector(swapPanels(_:))
            swapPanelsToolbarItem = item
            return item

        case ToolbarItemIdentifier.refresh:
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            item.label = L10n.toolbar.refresh
            item.paletteLabel = L10n.toolbar.refresh
            item.toolTip = L10n.toolbar.refreshTooltip
            item.image = NSImage(
                systemSymbolName: "arrow.clockwise",
                accessibilityDescription: L10n.toolbar.refresh
            )
            item.target = self
            item.action = #selector(refreshDevices(_:))
            refreshToolbarItem = item
            return item

        case ToolbarItemIdentifier.notesToggle:
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            item.label = L10n.notes.title
            item.paletteLabel = L10n.notes.title
            item.toolTip = L10n.notes.tooltip
            item.target = self
            item.action = #selector(toggleNotesPanel(_:))
            notesToggleToolbarItem = item
            updateNotesToggleToolbarItemImage(item)
            return item

        case ToolbarItemIdentifier.toggleBezel:
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            item.label = L10n.toolbar.toggleBezel
            item.paletteLabel = L10n.toolbar.toggleBezel
            item.toolTip = L10n.toolbar.toggleBezelTooltip
            updateBezelToolbarItemImage(item)
            item.target = self
            item.action = #selector(toggleDeviceBezel(_:))
            toggleBezelToolbarItem = item
            return item

        case ToolbarItemIdentifier.preventSleep:
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            item.label = L10n.toolbar.preventSleep
            item.paletteLabel = L10n.toolbar.preventSleep
            item.toolTip = L10n.toolbar.preventSleepTooltip
            updatePreventSleepToolbarItemImage(item)
            item.target = self
            item.action = #selector(togglePreventSleep(_:))
            preventSleepToolbarItem = item
            return item

        case ToolbarItemIdentifier.preferences:
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            item.label = L10n.toolbar.preferences
            item.paletteLabel = L10n.toolbar.preferences
            item.toolTip = L10n.toolbar.preferencesTooltip
            item.image = NSImage(
                systemSymbolName: "gear",
                accessibilityDescription: L10n.toolbar.preferences
            )
            item.target = self
            item.action = #selector(showPreferences(_:))
            return item

        default:
            return nil
        }
    }

    private func updateBezelToolbarItemImage(_ item: NSToolbarItem) {
        let showBezel = UserPreferences.shared.showDeviceBezel
        // 使用不同的图标表示当前状态
        let symbolName = showBezel ? "iphone" : "iphone.slash"
        item.image = NSImage(
            systemSymbolName: symbolName,
            accessibilityDescription: showBezel ? L10n.toolbar.hideBezel : L10n.toolbar.showBezel
        )
    }

    private func updatePreventSleepToolbarItemImage(_ item: NSToolbarItem) {
        let enabled = UserPreferences.shared.preventAutoLockDuringCapture
        // moon.zzz.fill = 阻止休眠（启用）；moon.zzz = 允许休眠（禁用）
        let symbolName = enabled ? "moon.zzz.fill" : "moon.zzz"
        item.image = NSImage(
            systemSymbolName: symbolName,
            accessibilityDescription: enabled ? L10n.toolbar.preventSleepOn : L10n.toolbar.preventSleepOff
        )
    }
}
