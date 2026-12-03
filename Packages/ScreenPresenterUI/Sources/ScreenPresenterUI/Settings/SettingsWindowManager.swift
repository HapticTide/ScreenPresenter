//
//  SettingsWindowManager.swift
//  ScreenPresenterUI
//
//  Created by Sun on 2026/12/3.
//
//  管理宿主 SwiftUI SettingsView 的 AppKit 窗口
//

import AppKit
import Observation
import ScreenPresenterCore
import SwiftUI

/// 管理承载 `SettingsView` 的 AppKit 窗口，支持定位到指定分页并自动同步窗口标题。
@MainActor
public final class SettingsWindowManager {
    public static let shared = SettingsWindowManager()

    /// 当前打开的设置窗口；关闭后置空。
    public private(set) var settingsWindow: NSWindow?

    /// 强引用窗口代理（`NSWindow.delegate` 为弱引用）。
    private var windowDelegate: SettingsWindowDelegate?

    /// 当前设置窗口的导航状态。
    public private(set) var navigation = SettingsNavigation()

    /// 每次 `updateTitle()` 递增，避免旧的观察链重复更新。
    private var titleGeneration = 0

    /// 窗口关闭时执行一次的回调集合。
    private var closeHandlers: [@MainActor () -> Void] = []

    private init() {}

    /// 显示设置窗口，首次调用时创建，已存在时直接前置；可指定跳转分页与关闭回调。
    public func show(
        pane: SettingsPane? = nil,
        onClose: (@MainActor () -> Void)? = nil
    ) {
        if let onClose {
            closeHandlers.append(onClose)
        }
        if settingsWindow == nil {
            navigation = SettingsNavigation()
            makeWindow()
        }
        if let pane {
            navigation.selection = pane
        }
        guard let window = settingsWindow else { return }
        NSApp.activate(ignoringOtherApps: true)
        window.deminiaturize(nil)
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() {
        let controller = NSHostingController(rootView: SettingsView(navigation: navigation))
        if #available(macOS 15.0, *) {
            controller.sceneBridgingOptions = [.toolbars]
        }

        let window = NSWindow(contentViewController: controller)
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.toolbarStyle = .unified
        window.setContentSize(NSSize(width: 820, height: 580))
        window.center()
        window.isReleasedWhenClosed = false

        let delegate = SettingsWindowDelegate()
        window.delegate = delegate
        windowDelegate = delegate
        settingsWindow = window
        updateTitle()
    }

    /// 将窗口标题同步为当前分页标题，并在切换分页或语言后自动刷新。
    public func updateTitle() {
        guard let window = settingsWindow else { return }
        titleGeneration += 1
        let generation = titleGeneration
        let navigation = navigation
        window.title = withObservationTracking {
            (navigation.selection ?? .general).title
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, self.titleGeneration == generation else { return }
                self.updateTitle()
            }
        }
    }

    fileprivate func windowWillClose() {
        settingsWindow = nil
        windowDelegate = nil
        let handlers = closeHandlers
        closeHandlers = []
        handlers.forEach { $0() }
    }
}

private final class SettingsWindowDelegate: NSObject, NSWindowDelegate {
    func windowWillClose(_: Notification) {
        Task { @MainActor in
            SettingsWindowManager.shared.windowWillClose()
        }
    }
}
