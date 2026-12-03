//
//  Localization.swift
//  ScreenPresenter
//
//  Created by Sun on 2025/12/23.
//
//  本地化支持
//  提供多语言切换功能
//

import Foundation

// MARK: - 语言选项

/// 应用支持的语言
public enum AppLanguage: String, CaseIterable, Codable {
    case system // 跟随系统
    case en // English
    case zhHans = "zh-Hans" // 简体中文

    /// 显示名称（本地化）
    public var displayName: String {
        switch self {
        case .system: L10n.language.system
        case .en: L10n.language.en
        case .zhHans: L10n.language.zhHans
        }
    }

    /// 原生名称（用于选择器显示）
    /// 注意：.system 使用本地化字符串，其他语言使用固定名称（方便用户识别）
    public var nativeName: String {
        switch self {
        case .system: L10n.language.system // 跟随系统 / Follow System
        case .en: "English"
        case .zhHans: "简体中文"
        }
    }

    /// 对应的 Locale 标识符
    public var localeIdentifier: String? {
        switch self {
        case .system: nil
        case .en: "en"
        case .zhHans: "zh-Hans"
        }
    }
}

// MARK: - 本地化管理器

/// 本地化管理器
public final class LocalizationManager {
    // MARK: - 单例

    public static let shared = LocalizationManager()

    // MARK: - 属性

    /// 当前使用的 Bundle
    public private(set) var bundle: Bundle = .main

    /// 当前语言
    public private(set) var currentLanguage: AppLanguage = .system

    /// 语言变更通知
    public static let languageDidChangeNotification = Notification.Name("AppLanguageDidChange")

    // MARK: - 初始化

    private init() {
        loadSavedLanguage()
    }

    // MARK: - 公开方法

    /// 设置应用语言
    /// - Parameter language: 目标语言
    public func setLanguage(_ language: AppLanguage) {
        currentLanguage = language
        UserDefaults.standard.set(language.rawValue, forKey: "AppLanguage")

        updateBundle(for: language)

        // 发送通知
        NotificationCenter.default.post(name: Self.languageDidChangeNotification, object: nil)

        AppLogger.app.info("语言已切换为: \(language.nativeName)")
    }

    /// 获取本地化字符串
    /// - Parameters:
    ///   - key: 本地化 key
    ///   - arguments: 格式化参数
    /// - Returns: 本地化后的字符串
    public func localizedString(_ key: String, arguments: CVarArg...) -> String {
        let format = bundle.localizedString(forKey: key, value: nil, table: nil)
        if arguments.isEmpty {
            return format
        }
        return String(format: format, arguments: arguments)
    }

    // MARK: - 私有方法

    private func loadSavedLanguage() {
        if
            let savedValue = UserDefaults.standard.string(forKey: "AppLanguage"),
            let language = AppLanguage(rawValue: savedValue) {
            currentLanguage = language
            updateBundle(for: language)
        }
    }

    private func updateBundle(for language: AppLanguage) {
        if
            let identifier = language.localeIdentifier,
            let path = Bundle.main.path(forResource: identifier, ofType: "lproj"),
            let languageBundle = Bundle(path: path) {
            bundle = languageBundle
        } else {
            bundle = .main
        }
    }
}

// MARK: - String 扩展

public extension String {
    /// 本地化字符串
    var localized: String {
        LocalizationManager.shared.localizedString(self)
    }

    /// 带参数的本地化字符串
    func localized(_ arguments: CVarArg...) -> String {
        let format = LocalizationManager.shared.bundle.localizedString(forKey: self, value: nil, table: nil)
        return String(format: format, arguments: arguments)
    }
}

// MARK: - L10n 命名空间

/// 本地化字符串命名空间
/// 使用方式: L10n.common.ok
public enum L10n {
    // MARK: - App

    public enum app {
        public static var name: String { "app.name".localized }
        public static var description: String { "app.description".localized }
    }

    // MARK: - Common

    public enum common {
        public static var ok: String { "common.ok".localized }
        public static var cancel: String { "common.cancel".localized }
        public static var close: String { "common.close".localized }
        public static var copy: String { "common.copy".localized }
        public static var refresh: String { "common.refresh".localized }
        public static var install: String { "common.install".localized }
        public static var version: String { "common.version".localized }
        public static var status: String { "common.status".localized }
        public static var error: String { "common.error".localized }
        public static var unknown: String { "common.unknown".localized }
        public static var checking: String { "common.checking".localized }
        public static var loading: String { "common.loading".localized }
    }

    // MARK: - Alert

    public enum alert {
        public static var quit: String { "alert.quit".localized }
        public static var cancel: String { "alert.cancel".localized }
        public static var quitConfirmMessage: String { "alert.quitConfirmMessage".localized }
        public static func quitConfirmImpactMessage(_ count: Int) -> String { "alert.quitConfirmImpactMessage".localized(count) }
        public static var quitConfirmShortcutHint: String { "alert.quitConfirmShortcutHint".localized }
        public static var unsavedMarkdownQuitMessage: String { "alert.unsavedMarkdownQuitMessage".localized }
        public static func unsavedMarkdownQuitDetail(_ count: Int) -> String {
            "alert.unsavedMarkdownQuitDetail".localized(count)
        }
        public static var unsavedMarkdownCloseMessage: String { "alert.unsavedMarkdownCloseMessage".localized }
        public static var unsavedMarkdownCloseDetail: String { "alert.unsavedMarkdownCloseDetail".localized }
        public static var dontSave: String { "alert.dontSave".localized }
    }

    // MARK: - Menu

    public enum menu {
        public static var about: String { "menu.about".localized }
        public static var preferences: String { "menu.preferences".localized }
        public static var services: String { "menu.services".localized }
        public static var hide: String { "menu.hide".localized }
        public static var hideOthers: String { "menu.hideOthers".localized }
        public static var showAll: String { "menu.showAll".localized }
        public static var quit: String { "menu.quit".localized }
        public static var checkForUpdates: String { "menu.checkForUpdates".localized }
        public static var device: String { "menu.device".localized }
        public static var capture: String { "menu.capture".localized }
        public static var refreshDevices: String { "menu.refreshDevices".localized }
        public static var exportLogs: String { "menu.exportLogs".localized }
        public static var close: String { "menu.close".localized }
        public static var view: String { "menu.view".localized }
        public static var colorCompensation: String { "menu.colorCompensation".localized }
        public static var toggleDeviceBezel: String { "menu.toggleDeviceBezel".localized }
        public static var togglePreventSleep: String { "menu.togglePreventSleep".localized }
        public static var window: String { "menu.window".localized }
        public static var minimize: String { "menu.minimize".localized }
        public static var zoom: String { "menu.zoom".localized }
        public static var bringAllToFront: String { "menu.bringAllToFront".localized }
        public static var help: String { "menu.help".localized }
        public static var githubHomepage: String { "menu.githubHomepage".localized }
        public static var reportIssue: String { "menu.reportIssue".localized }
        // 编辑菜单
        public static var edit: String { "menu.edit".localized }
        public static var undo: String { "menu.undo".localized }
        public static var redo: String { "menu.redo".localized }
        public static var cut: String { "menu.cut".localized }
        public static var copy: String { "menu.copy".localized }
        public static var paste: String { "menu.paste".localized }
        public static var selectAll: String { "menu.selectAll".localized }
        public static var find: String { "menu.find".localized }
        public static var findAndReplace: String { "menu.findAndReplace".localized }
        public static var findNext: String { "menu.findNext".localized }
        public static var findPrevious: String { "menu.findPrevious".localized }
        public static var useSelectionForFind: String { "menu.useSelectionForFind".localized }
        public static var selectAllOccurrences: String { "menu.selectAllOccurrences".localized }
        public static var selectNextOccurrence: String { "menu.selectNextOccurrence".localized }
        public static var jumpToSelection: String { "menu.jumpToSelection".localized }
        // 格式菜单
        public static var format: String { "menu.format".localized }
        public static var bold: String { "menu.bold".localized }
        public static var italic: String { "menu.italic".localized }
        public static var strikethrough: String { "menu.strikethrough".localized }
        public static var inlineCode: String { "menu.inlineCode".localized }
        public static var heading: String { "menu.heading".localized }
        public static var heading1: String { "menu.heading1".localized }
        public static var heading2: String { "menu.heading2".localized }
        public static var heading3: String { "menu.heading3".localized }
        public static var heading4: String { "menu.heading4".localized }
        public static var heading5: String { "menu.heading5".localized }
        public static var heading6: String { "menu.heading6".localized }
        public static var bulletList: String { "menu.bulletList".localized }
        public static var numberedList: String { "menu.numberedList".localized }
        public static var blockquote: String { "menu.blockquote".localized }
        public static var codeBlock: String { "menu.codeBlock".localized }
        public static var insertLink: String { "menu.insertLink".localized }
        public static var insertImage: String { "menu.insertImage".localized }
        public static var insertTable: String { "menu.insertTable".localized }
        public static var insertHorizontalRule: String { "menu.insertHorizontalRule".localized }
    }

    // MARK: - Window

    public enum window {
        public static var preferences: String { "window.preferences".localized }
        public static var main: String { "window.main".localized }
    }

    // MARK: - Device

    public enum device {
        public static var connected: String { "device.connected".localized }
        public static var disconnected: String { "device.disconnected".localized }
        public static var connecting: String { "device.connecting".localized }
        public static var capturing: String { "device.capturing".localized }
        public static var waitingAuth: String { "device.waitingAuth".localized }
        public static var idle: String { "device.idle".localized }
        public static var paused: String { "device.paused".localized }
        public static func error(_ msg: String) -> String { "device.error".localized(msg) }
    }

    // MARK: - Platform

    public enum platform {
        public static var ios: String { "platform.ios".localized }
        public static var android: String { "platform.android".localized }
    }

    // MARK: - Overlay

    public enum overlay {
        public static var disconnected: String { "overlay.disconnected".localized }
        public static var clickToStart: String { "overlay.clickToStart".localized }
        public static func fps(_ value: Int) -> String { "overlay.fps".localized(value) }
    }

    // MARK: - Status Bar

    public enum statusBar {
        public static var waitingDevice: String { "statusBar.waitingDevice".localized }
        public static func ios(_ status: String) -> String { "statusBar.ios".localized(status) }
        public static func android(_ status: String) -> String { "statusBar.android".localized(status) }
    }

    // MARK: - Layout

    public enum layout {
        public static var sideBySide: String { "layout.sideBySide".localized }
        public static var dual: String { "layout.dual".localized }
        public static var leftOnly: String { "layout.leftOnly".localized }
        public static var rightOnly: String { "layout.rightOnly".localized }
    }

    // MARK: - Theme

    public enum theme {
        public static var system: String { "theme.system".localized }
        public static var light: String { "theme.light".localized }
        public static var dark: String { "theme.dark".localized }
    }

    // MARK: - Language

    public enum language {
        public static var system: String { "language.system".localized }
        public static var en: String { "language.en".localized }
        public static var zhHans: String { "language.zhHans".localized }
    }

    // MARK: - Preferences

    public enum prefs {
        public enum tab {
            public static var general: String { "prefs.tab.general".localized }
            public static var capture: String { "prefs.tab.capture".localized }
            public static var recording: String { "prefs.tab.recording".localized }
            public static var scrcpy: String { "prefs.tab.scrcpy".localized }
            public static var permissions: String { "prefs.tab.permissions".localized }
            public static var toolchain: String { "prefs.tab.toolchain".localized }
            public static var about: String { "prefs.tab.about".localized }
        }

        public static var searchPrompt: String { "prefs.searchPrompt".localized }

        public enum section {
            public static var language: String { "prefs.section.language".localized }
            public static var appearance: String { "prefs.section.appearance".localized }
            public static var layout: String { "prefs.section.layout".localized }
            public static var autoCapture: String { "prefs.section.autoCapture".localized }
            public static var frameRate: String { "prefs.section.frameRate".localized }
            public static var recordingOutput: String { "prefs.section.recordingOutput".localized }
            public static var recordingAudio: String { "prefs.section.recordingAudio".localized }
            public static var audio: String { "prefs.section.audio".localized }
            public static var iosAudio: String { "prefs.section.iosAudio".localized }
            public static var androidAudio: String { "prefs.section.androidAudio".localized }
            public static var android: String { "prefs.section.android".localized }
            public static var video: String { "prefs.section.video".localized }
            public static var display: String { "prefs.section.display".localized }
            public static var advanced: String { "prefs.section.advanced".localized }
            public static var systemPermissions: String { "prefs.section.systemPermissions".localized }
            public static var iosPermissions: String { "prefs.section.iosPermissions".localized }
            public static var androidPermissions: String { "prefs.section.androidPermissions".localized }
            public static var androidToolchain: String { "prefs.section.androidToolchain".localized }
        }

        public enum general {
            public static var displaySettings: String { "prefs.general.displaySettings".localized }
            public static var autoStartCapture: String { "prefs.general.autoStartCapture".localized }
            public static var showFPS: String { "prefs.general.showFPS".localized }
            public static var language: String { "prefs.general.language".localized }
            public static var languageNote: String { "prefs.general.languageNote".localized }
        }

        public enum appearance {
            public static var mode: String { "prefs.appearance.mode".localized }
            public static var backgroundOpacity: String { "prefs.appearance.backgroundOpacity".localized }
            public static var showDeviceBezel: String { "prefs.appearance.showDeviceBezel".localized }
        }

        public enum power {
            public static var sectionTitle: String { "prefs.power.sectionTitle".localized }
            public static var preventAutoLock: String { "prefs.power.preventAutoLock".localized }
            public static var preventAutoLockHelp: String { "prefs.power.preventAutoLockHelp".localized }
        }

        public enum colorCompensationPref {
            public static var sectionTitle: String { "prefs.colorCompensation.sectionTitle".localized }
            public static var enableSwitch: String { "prefs.colorCompensation.enable".localized }
            public static var openPanel: String { "prefs.colorCompensation.openPanel".localized }
            public static var description: String { "prefs.colorCompensation.description".localized }
        }

        public enum layoutPref {
            public static var devicePosition: String { "prefs.layout.devicePosition".localized }
            public static var iosOnLeft: String { "prefs.layout.iosOnLeft".localized }
            public static var androidOnLeft: String { "prefs.layout.androidOnLeft".localized }
        }

        public enum capturePref {
            public static var autoStart: String { "prefs.capture.autoStart".localized }
            public static var autoStartHelp: String { "prefs.capture.autoStartHelp".localized }
            public static var frameRate: String { "prefs.capture.frameRate".localized }
            public static var frameRateNote: String { "prefs.capture.frameRateNote".localized }
        }

        public enum recording {
            public static var saveLocation: String { "prefs.recording.saveLocation".localized }
            public static var saveLocationNote: String { "prefs.recording.saveLocationNote".localized }
            public static var chooseFolder: String { "prefs.recording.chooseFolder".localized }
            public static var resetToDefault: String { "prefs.recording.resetToDefault".localized }
            public static var enableMicrophone: String { "prefs.recording.enableMicrophone".localized }
            public static var enableMicrophoneNote: String { "prefs.recording.enableMicrophoneNote".localized }
        }

        public enum audioPref {
            public static var enableCapture: String { "prefs.audio.enableCapture".localized }
            public static var volume: String { "prefs.audio.volume".localized }
            public static var enableCaptureRestartHint: String { "prefs.audio.enableCaptureRestartHint".localized }
            public static var iosNote: String { "prefs.audio.iosNote".localized }
            public static var androidNote: String { "prefs.audio.androidNote".localized }
            public static var codec: String { "prefs.audio.codec".localized }
        }

        public enum scrcpyPref {
            public static var bitrate: String { "prefs.scrcpy.bitrate".localized }
            public static var maxSize: String { "prefs.scrcpy.maxSize".localized }
            public static var maxSizeNote: String { "prefs.scrcpy.maxSizeNote".localized }
            public static var showTouches: String { "prefs.scrcpy.showTouches".localized }
            public static var advancedNote: String { "prefs.scrcpy.advancedNote".localized }
            public static var github: String { "prefs.scrcpy.github".localized }
            public static var noLimit: String { "prefs.scrcpy.noLimit".localized }
            public static func pixels(_ n: Int) -> String { "prefs.scrcpy.pixels".localized(n) }
            public static func mbps(_ n: Int) -> String { "prefs.scrcpy.mbps".localized(n) }
            public static var portRange: String { "prefs.scrcpy.portRange".localized }
            public static var codec: String { "prefs.scrcpy.codec".localized }
        }

        public enum toolchain {
            public static var title: String { "prefs.toolchain.title".localized }
            public static func adb(_ status: String) -> String { "prefs.toolchain.adb".localized(status) }
            public static func scrcpy(_ status: String) -> String { "prefs.toolchain.scrcpy".localized(status) }
            public static var refresh: String { "prefs.toolchain.refresh".localized }
            public static var refreshStatus: String { "prefs.toolchain.refreshStatus".localized }
            public static var installScrcpy: String { "prefs.toolchain.installScrcpy".localized }
            public static var notInstalled: String { "prefs.toolchain.notInstalled".localized }
            public static var installing: String { "prefs.toolchain.installing".localized }
            public static var adbDesc: String { "prefs.toolchain.adbDesc".localized }
            public static var scrcpyDesc: String { "prefs.toolchain.scrcpyDesc".localized }
            public static var scrcpyServerDesc: String { "prefs.toolchain.scrcpyServerDesc".localized }
            public static func bundled(_ version: String) -> String { "toolchain.bundled".localized(version) }
            public static var notFoundAdb: String { "toolchain.notFound.adb".localized }
            public static var notFoundScrcpy: String { "toolchain.notFound.scrcpy".localized }
            public static var installHomebrew: String { "toolchain.installHomebrew".localized }
            public static var installFailed: String { "toolchain.installFailed".localized }
            // 自定义路径
            public static var useCustomPath: String { "prefs.toolchain.useCustomPath".localized }
            public static var pathPlaceholder: String { "prefs.toolchain.pathPlaceholder".localized }
            public static var browse: String { "prefs.toolchain.browse".localized }
            public static func selectTool(_ name: String) -> String { "prefs.toolchain.selectTool".localized(name) }
            public static var pathValid: String { "prefs.toolchain.pathValid".localized }
            public static var pathNotFound: String { "prefs.toolchain.pathNotFound".localized }
            public static var pathIsDirectory: String { "prefs.toolchain.pathIsDirectory".localized }
            public static var pathNotExecutable: String { "prefs.toolchain.pathNotExecutable".localized }
        }

        public enum about {
            public static func version(_ v: String) -> String { "prefs.about.version".localized(v) }
        }
    }

    // MARK: - Toolchain (顶级)

    public enum toolchain {
        public static var installScrcpyHint: String { "toolchain.installScrcpyHint".localized }
        public static var installScrcpyButton: String { "toolchain.installScrcpyButton".localized }
    }

    // MARK: - Android

    public enum android {
        public enum state {
            public static var device: String { "android.state.device".localized }
            public static var unauthorized: String { "android.state.unauthorized".localized }
            public static var offline: String { "android.state.offline".localized }
            public static var noPermissions: String { "android.state.noPermissions".localized }
            public static var unknown: String { "android.state.unknown".localized }
        }

        public enum hint {
            public static var unauthorized: String { "android.hint.unauthorized".localized }
            public static var offline: String { "android.hint.offline".localized }
            public static var noPermissions: String { "android.hint.noPermissions".localized }
            public static var unknown: String { "android.hint.unknown".localized }
        }

        public enum connection {
            public static var authTimeout: String { "android.authTimeout".localized }
            public static func mirrorStartFailed(_ error: String) -> String { "android.mirrorStartFailed".localized(error) }
            public static func mirrorTerminated(_ code: Int32) -> String { "android.mirrorTerminated".localized(code) }
            public static var cannotGetIp: String { "android.cannotGetIp".localized }
        }
    }

    // MARK: - iOS

    public enum ios {
        public enum hint {
            public static var trust: String { "ios.hint.trust".localized }
            public static func occupied(_ app: String) -> String { "ios.hint.occupied".localized(app) }
            public static var occupiedUnknown: String { "ios.hint.occupiedUnknown".localized }
            public static var locked: String { "ios.hint.locked".localized }
            public static var otherApp: String { "ios.hint.otherApp".localized }
        }
    }

    // MARK: - Errors

    public enum error {
        public static func connectionFailed(_ reason: String) -> String { "error.connectionFailed".localized(reason) }
        public static var permissionDenied: String { "error.permissionDenied".localized }
        public static var windowNotFound: String { "error.windowNotFound".localized }
        public static func captureStartFailed(_ reason: String) -> String { "error.captureStartFailed".localized(reason) }
        public static var captureInterrupted: String { "error.captureInterrupted".localized }
        public static func processTerminated(_ code: Int32) -> String { "error.processTerminated".localized(code) }
        public static var timeout: String { "error.timeout".localized }
        public static func noDevice(_ platform: String) -> String { "error.noDevice".localized(platform) }
        public static func startCaptureFailed(_ platform: String, _ error: String) -> String {
            "error.startCaptureFailed".localized(platform, error)
        }
    }

    // MARK: - Toolbar

    public enum toolbar {
        public static var refresh: String { "toolbar.refresh".localized }
        public static var refreshing: String { "toolbar.refreshing".localized }
        public static var refreshComplete: String { "toolbar.refreshComplete".localized }
        public static var deviceInfoRefreshed: String { "toolbar.deviceInfoRefreshed".localized }
        public static var swap: String { "toolbar.swap".localized }
        public static var swapPanels: String { "toolbar.swapPanels".localized }
        public static var swapPanelsTooltip: String { "toolbar.swapPanels.tooltip".localized }
        public static var preferences: String { "toolbar.preferences".localized }
        public static var swapTooltip: String { "toolbar.swap.tooltip".localized }
        public static var refreshTooltip: String { "toolbar.refresh.tooltip".localized }
        public static var preferencesTooltip: String { "toolbar.preferences.tooltip".localized }
        public static var toggleBezel: String { "toolbar.toggleBezel".localized }
        public static var toggleBezelTooltip: String { "toolbar.toggleBezel.tooltip".localized }
        public static var showBezel: String { "toolbar.showBezel".localized }
        public static var hideBezel: String { "toolbar.hideBezel".localized }
        public static var layoutMode: String { "toolbar.layoutMode".localized }
        public static var layoutModeTooltip: String { "toolbar.layoutMode.tooltip".localized }
        public static var preventSleep: String { "toolbar.preventSleep".localized }
        public static var preventSleepTooltip: String { "toolbar.preventSleep.tooltip".localized }
        public static var preventSleepOn: String { "toolbar.preventSleep.on".localized }
        public static var preventSleepOff: String { "toolbar.preventSleep.off".localized }
        public static var markdownEditor: String { "toolbar.markdownEditor".localized }
        public static var markdownEditorTooltip: String { "toolbar.markdownEditorTooltip".localized }
    }

    // MARK: - Recording

    public enum recording {
        public static var record: String { "recording.record".localized }
        public static var stop: String { "recording.stop".localized }
        public static var started: String { "recording.started".localized }
        public static var startedNoMicrophoneDevice: String { "recording.startedNoMicrophoneDevice".localized }
        public static var startedMicrophoneDenied: String { "recording.startedMicrophoneDenied".localized }
        public static var startedMicrophoneUnavailable: String { "recording.startedMicrophoneUnavailable".localized }
        public static var saved: String { "recording.saved".localized }
        public static var startFailed: String { "recording.startFailed".localized }
        public static var microphonePermissionDenied: String { "recording.microphonePermissionDenied".localized }
        public static var outputDirectoryUnavailable: String { "recording.outputDirectoryUnavailable".localized }
        public static var insufficientDiskSpace: String { "recording.insufficientDiskSpace".localized }
        public static var captureInterrupted: String { "recording.captureInterrupted".localized }
        public static var openOutputDirectory: String { "recording.openOutputDirectory".localized }
        public static var openHistory: String { "recording.openHistory".localized }
        public static var back: String { "recording.back".localized }
        public static var play: String { "recording.play".localized }
        public static var pause: String { "recording.pause".localized }
        public static var revealDirectory: String { "recording.revealDirectory".localized }
        public static var delete: String { "recording.delete".localized }
        public static var deleteConfirmTitle: String { "recording.deleteConfirmTitle".localized }
        public static func deleteConfirmMessage(_ name: String) -> String {
            "recording.deleteConfirmMessage".localized(name)
        }
        public static var deleteConfirmButton: String { "recording.deleteConfirmButton".localized }
        public static var cancel: String { "recording.cancel".localized }
        public static var deleteFailed: String { "recording.deleteFailed".localized }
        public static func historySummary(_ count: Int, _ size: String) -> String {
            "recording.historySummary".localized(count, size)
        }
        public static var replay: String { "recording.replay".localized }
        public static var noHistory: String { "recording.noHistory".localized }
        public static var historyTitle: String { "recording.historyTitle".localized }
        public static var rewindFiveSeconds: String {
            "recording.rewindFiveSeconds".localized
        }
        public static var forwardFiveSeconds: String {
            "recording.forwardFiveSeconds".localized
        }
        public static var noSnapshots: String { "recording.noSnapshots".localized }
        public static var replayLoadFailed: String {
            "recording.replayLoadFailed".localized
        }
        public static func savedLocation(_ path: String) -> String { "recording.savedLocation".localized(path) }
        public static func recordingWithElapsed(_ elapsed: String) -> String {
            "recording.recordingWithElapsed".localized(elapsed)
        }
        public static func replayTitle(_ title: String) -> String {
            "recording.replayTitle".localized(title)
        }
        public static func replayDeviceCount(_ count: Int) -> String {
            "recording.replayDeviceCount".localized(count)
        }
        public static func historyDetail(_ duration: String, _ deviceCount: Int) -> String {
            "recording.historyDetail".localized(duration, deviceCount)
        }
    }

    // MARK: - Toast

    public enum toast {
        public static var exportLogsSuccess: String { "toast.exportLogsSuccess".localized }
        public static func exportLogsFailed(_ error: String) -> String {
            String(format: "toast.exportLogsFailed".localized, error)
        }
    }

    // MARK: - Permission

    public enum permission {
        public static var unknown: String { "permission.unknown".localized }
        public static var checking: String { "permission.checking".localized }
        public static var granted: String { "permission.granted".localized }
        public static var denied: String { "permission.denied".localized }
        public static var notDetermined: String { "permission.notDetermined".localized }
        public static var screenRecordingName: String { "permission.screenRecording.name".localized }
        public static var screenRecordingDesc: String { "permission.screenRecording.desc".localized }
        public static var cameraName: String { "permission.camera.name".localized }
        public static var cameraDesc: String { "permission.camera.desc".localized }
        public static var microphoneName: String { "permission.microphone.name".localized }
        public static var microphoneDesc: String { "permission.microphone.desc".localized }
        public static var openSystemPrefs: String { "permission.openSystemPrefs".localized }
        // 撤销权限
        public static var revoke: String { "permission.revoke".localized }
        public static var revokeTitle: String { "permission.revokeTitle".localized }
        public static var revokeScreenRecordingHint: String { "permission.revokeScreenRecordingHint".localized }
        public static var revokeCameraHint: String { "permission.revokeCameraHint".localized }
        public static var revokeMicrophoneHint: String { "permission.revokeMicrophoneHint".localized }
        public static var revokeNote: String { "permission.revokeNote".localized }
    }

    // MARK: - Background

    public enum background {
        public static var followTheme: String { "background.followTheme".localized }
        public static var custom: String { "background.custom".localized }
    }

    // MARK: - Connection

    public enum connection {
        public static var notConnected: String { "connection.notConnected".localized }
        public static var connecting: String { "connection.connecting".localized }
        public static var waitingAuth: String { "connection.waitingAuth".localized }
        public static var connected: String { "connection.connected".localized }
        public static func error(_ msg: String) -> String { "connection.error".localized(msg) }
        public static func abnormalState(_ state: String) -> String { "connection.abnormalState".localized(state) }
        public static var disconnected: String { "connection.disconnected".localized }
    }

    // MARK: - Overlay UI

    public enum overlayUI {
        public static var startCapture: String { "overlay.startCapture".localized }
        public static var stop: String { "overlay.stop".localized }
        public static func captureStopped(_ platform: String) -> String { "overlay.captureStopped".localized(platform) }
        public static var connectDevice: String { "overlay.connectDevice".localized }
        public static var connectIOS: String { "overlay.connectIOS".localized }
        public static var connectAndroid: String { "overlay.connectAndroid".localized }
        public static var waitingConnection: String { "overlay.waitingConnection".localized }
        public static var waitingForIPhone: String { "overlay.waitingForIPhone".localized }
        public static var waitingForAndroid: String { "overlay.waitingForAndroid".localized }
        public static var deviceReady: String { "overlay.deviceReady".localized }
        public static var deviceDetected: String { "overlay.deviceDetected".localized }
        public static var captureIOSHint: String { "overlay.captureIOSHint".localized }
        public static var captureAndroidHint: String { "overlay.captureAndroidHint".localized }
        public static func toolNotInstalled(_ tool: String) -> String { "overlay.toolNotInstalled".localized(tool) }
        public static func needInstall(_ tool: String) -> String { "overlay.needInstall".localized(tool) }
        public static func installTool(_ tool: String) -> String { "overlay.installTool".localized(tool) }
    }

    // MARK: - Device Info

    public enum deviceInfo {
        public static var unknownModel: String { "deviceInfo.unknownModel".localized }
        public static var unknownVersion: String { "deviceInfo.unknownVersion".localized }
        public static var unknown: String { "deviceInfo.unknown".localized }
    }

    // MARK: - Process

    public enum process {
        public static func notFound(_ path: String) -> String { "process.notFound".localized(path) }
        public static func failed(_ code: Int32, _ stderr: String) -> String { "process.failed".localized(code, stderr) }
        public static var timeout: String { "process.timeout".localized }
        public static var cancelled: String { "process.cancelled".localized }
    }

    // MARK: - ADB

    public enum adb {
        public static func startFailed(_ error: String) -> String { "adb.startFailed".localized(error) }
        public static func stopFailed(_ error: String) -> String { "adb.stopFailed".localized(error) }
    }

    // MARK: - Capture

    public enum capture {
        public static var deviceNotConnected: String { "capture.deviceNotConnected".localized }
        public static var sessionNotInitialized: String { "capture.sessionNotInitialized".localized }
        public static func cannotGetDevice(_ id: String) -> String { "capture.cannotGetDevice".localized(id) }
        public static var cannotAddInput: String { "capture.cannotAddInput".localized }
        public static func inputFailed(_ error: String) -> String { "capture.inputFailed".localized(error) }
        public static func deviceNotReady(_ name: String) -> String { "capture.deviceNotReady".localized(name) }
        public static var cannotAddOutput: String { "capture.cannotAddOutput".localized }
    }

    // MARK: - iOS Screen Mirror

    public enum iosScreenMirror {
        public static func enableFailed(_ code: Int32) -> String { "ios.enableFailed".localized(code) }
    }

    // MARK: - iOS Device Type

    public enum iosDeviceType {
        public static var unknown: String { "ios.deviceType.unknown".localized }
    }

    // MARK: - Installation Log

    public enum install {
        public static var checkingHomebrew: String { "install.checkingHomebrew".localized }
        public static var homebrewNotFound: String { "install.homebrewNotFound".localized }
        public static var installHomebrewPrompt: String { "install.installHomebrewPrompt".localized }
        public static func homebrewFound(_ path: String) -> String { "install.homebrewFound".localized(path) }
        public static var startInstall: String { "install.startInstall".localized }
        public static var installSuccess: String { "install.installSuccess".localized }
        public static func installFailed(_ error: String) -> String { "install.installFailed".localized(error) }
        public static var verifyingInstall: String { "install.verifyingInstall".localized }
    }

    // MARK: - Color Compensation

    public enum colorCompensation {
        public static var title: String { "color.compensation.title".localized }
        public static var enabled: String { "color.compensation.enabled".localized }
        public static var presetLabel: String { "color.compensation.preset".localized }
        public static var compare: String { "color.compensation.compare".localized }
        public static var compareCompensated: String { "color.compensation.compare.compensated".localized }
        public static var compareOriginal: String { "color.compensation.compare.original".localized }
        public static var reset: String { "color.compensation.reset".localized }
        public static var savePreset: String { "color.compensation.savePreset".localized }
        public static var deletePreset: String { "color.compensation.deletePreset".localized }
        public static var customPresets: String { "color.compensation.customPresets".localized }
        public static var savePresetTitle: String { "color.compensation.savePresetTitle".localized }
        public static var savePresetMessage: String { "color.compensation.savePresetMessage".localized }
        public static var savePresetPlaceholder: String { "color.compensation.savePresetPlaceholder".localized }
        public static var presetNameExists: String { "color.compensation.presetNameExists".localized }

        // 设备选择相关
        public static var deviceSelector: String { "color.compensation.deviceSelector".localized }
        public static var globalSettings: String { "color.compensation.globalSettings".localized }
        public static var iosSettings: String { "color.compensation.iosSettings".localized }
        public static var androidSettings: String { "color.compensation.androidSettings".localized }

        public enum mode {
            public static var useGlobal: String { "color.mode.useGlobal".localized }
            public static var independent: String { "color.mode.independent".localized }
        }

        public enum section {
            public static var enable: String { "color.section.enable".localized }
            public static var preset: String { "color.section.preset".localized }
            public static var brightness: String { "color.section.brightness".localized }
            public static var color: String { "color.section.color".localized }
            public static var actions: String { "color.section.actions".localized }
            public static var deviceMode: String { "color.section.deviceMode".localized }
        }

        public enum params {
            public static var blackLift: String { "color.params.blackLift".localized }
            public static var whiteClip: String { "color.params.whiteClip".localized }
            public static var highlightRollOff: String { "color.params.highlightRollOff".localized }
            public static var temperature: String { "color.params.temperature".localized }
            public static var tint: String { "color.params.tint".localized }
            public static var saturation: String { "color.params.saturation".localized }
        }

        public enum preset {
            public static var neutral: String { "color.preset.neutral".localized }
            public static var coldTV: String { "color.preset.coldTV".localized }
            public static var grayishTV: String { "color.preset.grayishTV".localized }
            public static var oversaturatedTV: String { "color.preset.oversaturatedTV".localized }
        }
    }

    // MARK: - Markdown Editor

    public enum markdown {
        public static var menu: String { "menu.markdown".localized }
        public static var new: String { "menu.markdownNew".localized }
        public static var newFromClipboard: String { "menu.markdownNewFromClipboard".localized }
        public static var newTab: String { "menu.markdownNewTab".localized }
        public static var open: String { "menu.markdownOpen".localized }
        public static var openRecent: String { "menu.markdownOpenRecent".localized }
        public static var clearRecent: String { "menu.markdownClearRecent".localized }
        public static var closeTab: String { "menu.markdownCloseTab".localized }
        public static var closeOtherTabs: String { "menu.markdownCloseOtherTabs".localized }
        public static var closeTabsToRight: String { "menu.markdownCloseTabsToRight".localized }
        public static var revealInFinder: String { "menu.markdownRevealInFinder".localized }
        public static var copyFilePath: String { "menu.markdownCopyFilePath".localized }
        public static var rename: String { "menu.markdownRename".localized }
        public static var renamePrompt: String { "menu.markdownRenamePrompt".localized }
        public static var save: String { "menu.markdownSave".localized }
        public static var saveAs: String { "menu.markdownSaveAs".localized }
        public static var zoomIn: String { "menu.markdownZoomIn".localized }
        public static var zoomOut: String { "menu.markdownZoomOut".localized }
        public static var format: String { "menu.markdownFormat".localized }
        public static var position: String { "menu.markdownPosition".localized }
        public static var theme: String { "menu.markdownTheme".localized }
        public static var themeSystem: String { "menu.markdownThemeSystem".localized }
        public static var themeLight: String { "menu.markdownThemeLight".localized }
        public static var themeDark: String { "menu.markdownThemeDark".localized }
        public static var settings: String { "menu.markdownSettings".localized }
        public static var toggle: String { "menu.markdownToggle".localized }
        public static var statistics: String { "menu.markdownStatistics".localized }
        public static var fileVersion: String { "menu.markdownFileVersion".localized }
        public static var preview: String { "menu.markdownPreview".localized }
        public static var edit: String { "menu.markdownEdit".localized }
        public static var positionCenter: String { "markdown.positionCenter".localized }
        public static var positionLeft: String { "markdown.positionLeft".localized }
        public static var positionRight: String { "markdown.positionRight".localized }
        public static var untitled: String { "markdown.untitled".localized }
        public static var noRecentFiles: String { "markdown.noRecentFiles".localized }
    }

    // MARK: - 纯文本便签面板

    public enum notes {
        public static var title: String { "notes.title".localized }
        public static var menu: String { "notes.menu".localized }
        public static var toggle: String { "notes.toggle".localized }
        public static var tooltip: String { "notes.tooltip".localized }
        public static var position: String { "notes.position".localized }
        public static var positionLeft: String { "markdown.positionLeft".localized }
        public static var positionCenter: String { "markdown.positionCenter".localized }
        public static var positionRight: String { "markdown.positionRight".localized }
        public static var clearTooltip: String { "notes.clearTooltip".localized }
        public static var closeTooltip: String { "notes.closeTooltip".localized }
        public static var placeholder: String { "notes.placeholder".localized }
    }

    // MARK: - 电视演示增强

    public enum tvEnhance {
        public static var title: String { "tvEnhance.title".localized }
        public static var help: String { "tvEnhance.help".localized }
    }
}
