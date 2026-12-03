//
//  UserPreferences.swift
//  ScreenPresenter
//
//  Created by Sun on 2025/12/22.
//
//  用户偏好设置
//  持久化存储用户的各项配置选项
//

import AppKit
import Foundation

// MARK: - 应用外观模式

/// 应用外观模式（跟随系统 / 亮色 / 暗色）
public enum AppAppearance: String, CaseIterable, Sendable {
    case system
    case light
    case dark

    public var displayName: String {
        switch self {
        case .system: L10n.theme.system
        case .light: L10n.theme.light
        case .dark: L10n.theme.dark
        }
    }

    public var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

// MARK: - 便签面板位置

/// 便签面板在主窗口中的显示位置
public enum NotesPanelPosition: String, CaseIterable {
    case left
    case center
    case right

    public var displayName: String {
        switch self {
        case .left: L10n.notes.positionLeft
        case .center: L10n.notes.positionCenter
        case .right: L10n.notes.positionRight
        }
    }
}

// MARK: - Scrcpy 编解码器类型

/// Scrcpy 编解码器类型
public enum ScrcpyCodecType: String, CaseIterable {
    case h264
    case h265

    public var displayName: String {
        switch self {
        case .h264: "H.264"
        case .h265: "H.265 (HEVC)"
        }
    }
}

// MARK: - 用户偏好设置模型

/// 用户偏好设置
public final class UserPreferences {
    // MARK: - Singleton

    public static let shared = UserPreferences()

    // MARK: - Keys

    private enum Keys {
        static let iosOnLeft = "iosOnLeft"
        static let appLanguage = "appLanguage"
        static let appAppearance = "appAppearance"
        static let backgroundOpacity = "backgroundOpacity"
        static let showDeviceBezel = "showDeviceBezel"
        static let tvPresentationEnhanceEnabled = "tvPresentationEnhanceEnabled"
        // 捕获设置
        static let captureFrameRate = "captureFrameRate"
        static let autoStartCapture = "autoStartCapture"
        static let scrcpyBitrate = "scrcpyBitrate"
        static let scrcpyMaxSize = "scrcpyMaxSize"
        static let scrcpyShowTouches = "scrcpyShowTouches"
        static let scrcpyPortRangeStart = "scrcpyPortRangeStart"
        static let scrcpyPortRangeEnd = "scrcpyPortRangeEnd"
        static let scrcpyCodec = "scrcpyCodec"
        // 电源管理
        static let preventAutoLockDuringCapture = "preventAutoLockDuringCapture"
        // 投屏录制
        static let recordingSaveDirectory = "recordingSaveDirectory"
        static let recordingMicrophoneEnabled = "recordingMicrophoneEnabled"
        // 便签面板
        static let notesPanelVisible = "markdownEditorVisible"
        static let notesPanelPosition = "markdownEditorPosition"
        static let notesContent = "notesContent"
    }

    // MARK: - UserDefaults

    private let defaults = UserDefaults.standard

    // MARK: - Layout Settings

    /// iOS 设备是否在左侧（默认 true：左 iOS | 右 Android）
    public var iosOnLeft: Bool {
        get {
            // 如果从未设置过，默认为 true
            if defaults.object(forKey: Keys.iosOnLeft) == nil {
                return true
            }
            return defaults.bool(forKey: Keys.iosOnLeft)
        }
        set {
            defaults.set(newValue, forKey: Keys.iosOnLeft)
        }
    }

    // MARK: - Display Settings

    /// 应用语言
    public var appLanguage: AppLanguage {
        get {
            guard
                let raw = defaults.string(forKey: Keys.appLanguage),
                let lang = AppLanguage(rawValue: raw)
            else {
                return .system
            }
            return lang
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.appLanguage)
            LocalizationManager.shared.setLanguage(newValue)
        }
    }

    /// 应用外观模式（默认跟随系统）
    public var appAppearance: AppAppearance {
        get {
            guard
                let raw = defaults.string(forKey: Keys.appAppearance),
                let appearance = AppAppearance(rawValue: raw)
            else {
                return .system
            }
            return appearance
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.appAppearance)
            NotificationCenter.default.post(name: .appAppearanceDidChange, object: nil)
        }
    }

    /// 背景透明度 (0.0 - 1.0)
    public var backgroundOpacity: CGFloat {
        get {
            let value = defaults.double(forKey: Keys.backgroundOpacity)
            // 如果值为 0 且从未设置过，返回默认值 1.0
            if value == 0, defaults.object(forKey: Keys.backgroundOpacity) == nil {
                return 1.0
            }
            return CGFloat(value)
        }
        set {
            defaults.set(Double(newValue), forKey: Keys.backgroundOpacity)
        }
    }

    /// 获取全屏背景色（跟随当前亮/暗外观，并应用背景透明度）
    public func fullScreenBackgroundColor(for appearance: NSAppearance) -> NSColor {
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let baseColor: NSColor = isDark ? .black : .windowBackgroundColor
        return baseColor.withAlphaComponent(backgroundOpacity)
    }

    /// 获取背景色（默认按暗色基色计算，兼容旧调用）
    public var backgroundColor: NSColor {
        NSColor.black.withAlphaComponent(backgroundOpacity)
    }

    /// 是否显示设备边框（默认 true）
    public var showDeviceBezel: Bool {
        get {
            // 如果从未设置过，默认为 true
            if defaults.object(forKey: Keys.showDeviceBezel) == nil {
                return true
            }
            return defaults.bool(forKey: Keys.showDeviceBezel)
        }
        set {
            defaults.set(newValue, forKey: Keys.showDeviceBezel)
            // 发送通知更新 UI
            NotificationCenter.default.post(name: .deviceBezelVisibilityDidChange, object: nil)
        }
    }

    /// 电视演示增强（默认 true）：提升浅灰分割线与卡片阴影在电视大屏上的可辨识度
    public var tvPresentationEnhanceEnabled: Bool {
        get {
            if defaults.object(forKey: Keys.tvPresentationEnhanceEnabled) == nil {
                return true
            }
            return defaults.bool(forKey: Keys.tvPresentationEnhanceEnabled)
        }
        set {
            defaults.set(newValue, forKey: Keys.tvPresentationEnhanceEnabled)
            NotificationCenter.default.post(name: .tvPresentationEnhanceDidChange, object: nil)
        }
    }

    // MARK: - Power Settings

    /// 捕获期间禁止自动锁屏（默认 true）
    public var preventAutoLockDuringCapture: Bool {
        get {
            // 如果从未设置过，默认为 true（推荐在捕获时阻止休眠）
            if defaults.object(forKey: Keys.preventAutoLockDuringCapture) == nil {
                return true
            }
            return defaults.bool(forKey: Keys.preventAutoLockDuringCapture)
        }
        set {
            defaults.set(newValue, forKey: Keys.preventAutoLockDuringCapture)
            // 发送通知更新 UI 和协调器
            NotificationCenter.default.post(name: .preventAutoLockSettingDidChange, object: nil)
        }
    }

    // MARK: - Capture Settings

    /// 设备就绪后自动开始捕获（默认 true）
    public var autoStartCapture: Bool {
        get {
            if defaults.object(forKey: Keys.autoStartCapture) == nil {
                return true
            }
            return defaults.bool(forKey: Keys.autoStartCapture)
        }
        set {
            defaults.set(newValue, forKey: Keys.autoStartCapture)
            NotificationCenter.default.post(name: .autoStartCaptureSettingDidChange, object: nil)
        }
    }

    /// 捕获帧率
    public var captureFrameRate: Int {
        get {
            let value = defaults.integer(forKey: Keys.captureFrameRate)
            return value > 0 ? value : 60
        }
        set { defaults.set(newValue, forKey: Keys.captureFrameRate) }
    }

    // MARK: - scrcpy Settings

    /// 码率（Mbps）
    public var scrcpyBitrate: Int {
        get {
            let value = defaults.integer(forKey: Keys.scrcpyBitrate)
            return value > 0 ? value : 8
        }
        set { defaults.set(newValue, forKey: Keys.scrcpyBitrate) }
    }

    /// 最大分辨率（0 表示不限制）
    public var scrcpyMaxSize: Int {
        get {
            // 需要区分"未设置"和"设置为 0（不限制）"
            if defaults.object(forKey: Keys.scrcpyMaxSize) == nil {
                return 0 // 默认值
            }
            return defaults.integer(forKey: Keys.scrcpyMaxSize)
        }
        set { defaults.set(newValue, forKey: Keys.scrcpyMaxSize) }
    }

    /// 显示触摸点
    public var scrcpyShowTouches: Bool {
        get { defaults.bool(forKey: Keys.scrcpyShowTouches) }
        set { defaults.set(newValue, forKey: Keys.scrcpyShowTouches) }
    }

    /// scrcpy 端口范围起始（默认 27183，与 scrcpy 官方一致）
    public var scrcpyPortRangeStart: Int {
        get {
            let value = defaults.integer(forKey: Keys.scrcpyPortRangeStart)
            return value > 0 ? value : 27183
        }
        set { defaults.set(newValue, forKey: Keys.scrcpyPortRangeStart) }
    }

    /// scrcpy 端口范围结束（默认 27199，支持最多 17 个并发连接）
    public var scrcpyPortRangeEnd: Int {
        get {
            let value = defaults.integer(forKey: Keys.scrcpyPortRangeEnd)
            return value > 0 ? value : 27199
        }
        set { defaults.set(newValue, forKey: Keys.scrcpyPortRangeEnd) }
    }

    /// 端口范围（便捷属性）
    public var scrcpyPortRange: ClosedRange<Int> {
        let start = scrcpyPortRangeStart
        let end = scrcpyPortRangeEnd
        // 确保 start <= end
        return min(start, end)...max(start, end)
    }

    /// scrcpy 编解码器（h264/h265，默认 h264）
    public var scrcpyCodec: ScrcpyCodecType {
        get {
            guard
                let raw = defaults.string(forKey: Keys.scrcpyCodec),
                let codec = ScrcpyCodecType(rawValue: raw)
            else {
                return .h264
            }
            return codec
        }
        set { defaults.set(newValue.rawValue, forKey: Keys.scrcpyCodec) }
    }

    // MARK: - 投屏录制设置

    /// 录制文件保存的基准目录。实际会话写入 `<基准>/ScreenPresenter Recordings/` 之下。
    /// 默认 ~/Movies；返回 nil 表示使用默认位置。
    public var recordingSaveDirectory: URL? {
        get {
            guard let path = defaults.string(forKey: Keys.recordingSaveDirectory), !path.isEmpty else {
                return nil
            }
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        set { defaults.set(newValue?.path, forKey: Keys.recordingSaveDirectory) }
    }

    /// 录制时是否采集麦克风音频。关闭则纯画面录制，不请求权限。默认开。
    public var recordingMicrophoneEnabled: Bool {
        get {
            if defaults.object(forKey: Keys.recordingMicrophoneEnabled) == nil {
                return true
            }
            return defaults.bool(forKey: Keys.recordingMicrophoneEnabled)
        }
        set { defaults.set(newValue, forKey: Keys.recordingMicrophoneEnabled) }
    }

    /// 录制会话的根目录：`<保存位置或默认 Movies>/ScreenPresenter Recordings/`。
    /// 录制写入与历史扫描都以此为准，保证一致。
    public func recordingsRootDirectory(fileManager: FileManager = .default) -> URL {
        let base = recordingSaveDirectory ?? fileManager.urls(for: .moviesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true).appendingPathComponent("Movies", isDirectory: true)
        return base.appendingPathComponent("ScreenPresenter Recordings", isDirectory: true)
    }

    // MARK: - Private Init

    private init() {
        // 设置默认值
        registerDefaults()
    }

    private func registerDefaults() {
        defaults.register(defaults: [
            Keys.backgroundOpacity: 1.0,
            Keys.showDeviceBezel: true,
            Keys.tvPresentationEnhanceEnabled: true,
            Keys.captureFrameRate: 60,
            Keys.autoStartCapture: true,
            Keys.scrcpyBitrate: 8,
            Keys.scrcpyMaxSize: 0,
            Keys.scrcpyShowTouches: false,
            Keys.scrcpyPortRangeStart: 27183,
            Keys.scrcpyPortRangeEnd: 27199,
            Keys.scrcpyCodec: ScrcpyCodecType.h264.rawValue,
            Keys.recordingMicrophoneEnabled: true,
        ])
    }

    // MARK: - scrcpy 配置生成

    /// 为特定设备构建 scrcpy 配置
    public func buildScrcpyConfiguration(serial: String) -> ScrcpyConfiguration {
        let videoCodec: ScrcpyConfiguration.VideoCodec = switch scrcpyCodec {
        case .h264: .h264
        case .h265: .h265
        }

        return ScrcpyConfiguration(
            serial: serial,
            maxSize: scrcpyMaxSize,
            bitrate: scrcpyBitrate * 1_000_000,
            maxFps: captureFrameRate,
            showTouches: scrcpyShowTouches,
            stayAwake: true,
            videoCodec: videoCodec
        )
    }

    // MARK: - 便签面板设置

    /// 便签面板是否可见（默认 false）
    public var notesPanelVisible: Bool {
        get { defaults.bool(forKey: Keys.notesPanelVisible) }
        set {
            defaults.set(newValue, forKey: Keys.notesPanelVisible)
            NotificationCenter.default.post(name: .notesPanelVisibilityDidChange, object: nil)
        }
    }

    /// 便签面板位置（默认 center）
    public var notesPanelPosition: NotesPanelPosition {
        get {
            guard
                let raw = defaults.string(forKey: Keys.notesPanelPosition),
                let position = NotesPanelPosition(rawValue: raw)
            else {
                return .center
            }
            return position
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.notesPanelPosition)
            NotificationCenter.default.post(name: .notesPanelPositionDidChange, object: nil)
        }
    }

    /// 便签纯文本内容（自动持久化）
    public var notesContent: String {
        get { defaults.string(forKey: Keys.notesContent) ?? "" }
        set { defaults.set(newValue, forKey: Keys.notesContent) }
    }
}

// MARK: - 偏好设置通知名称

public extension Notification.Name {
    static let appAppearanceDidChange = Notification.Name("appAppearanceDidChange")
    static let backgroundColorDidChange = Notification.Name("backgroundColorDidChange")
    static let deviceBezelVisibilityDidChange = Notification.Name("deviceBezelVisibilityDidChange")
    static let tvPresentationEnhanceDidChange = Notification.Name("tvPresentationEnhanceDidChange")
    static let preventAutoLockSettingDidChange = Notification.Name("preventAutoLockSettingDidChange")
    static let autoStartCaptureSettingDidChange = Notification.Name("autoStartCaptureSettingDidChange")
    static let notesPanelVisibilityDidChange = Notification.Name("notesPanelVisibilityDidChange")
    static let notesPanelPositionDidChange = Notification.Name("notesPanelPositionDidChange")
}

// MARK: - NSColor Hex Extension

public extension NSColor {
    /// 从十六进制字符串创建颜色
    convenience init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xf) * 17, (int & 0xf) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xff, int & 0xff)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xff, int >> 8 & 0xff, int & 0xff)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            red: CGFloat(r) / 255,
            green: CGFloat(g) / 255,
            blue: CGFloat(b) / 255,
            alpha: CGFloat(a) / 255
        )
    }

    /// 将颜色转换为十六进制字符串
    func toHex() -> String {
        guard let rgbColor = usingColorSpace(.sRGB) else {
            return "000000"
        }
        let r = Int(rgbColor.redComponent * 255)
        let g = Int(rgbColor.greenComponent * 255)
        let b = Int(rgbColor.blueComponent * 255)
        return String(format: "%02X%02X%02X", r, g, b)
    }
}
