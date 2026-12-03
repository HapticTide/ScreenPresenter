//
//  SettingsView.swift
//  ScreenPresenterUI
//
//  Created by Sun on 2026/12/3.
//
//  设置窗口主视图（NavigationSplitView + 可搜索侧边栏 + 分组表单）
//

import ScreenPresenterCore
import SwiftUI

// MARK: - 设置侧边栏分页

/// 设置窗口的四个分页，按侧边栏顺序排列。
public enum SettingsPane: String, CaseIterable, Identifiable, Sendable {
    case general
    case capture
    case recording
    case permissions

    public var id: String {
        rawValue
    }

    /// 侧边栏与窗口标题。
    public var title: String {
        switch self {
        case .general: L10n.prefs.tab.general
        case .capture: L10n.prefs.tab.capture
        case .recording: L10n.prefs.tab.recording
        case .permissions: L10n.prefs.tab.permissions
        }
    }

    /// 侧边栏 SF Symbol。
    public var symbol: String {
        switch self {
        case .general: "gearshape"
        case .capture: "video"
        case .recording: "record.circle"
        case .permissions: "lock.shield"
        }
    }

    /// 侧边栏搜索匹配的本地化关键词。
    var searchTerms: [String] {
        switch self {
        case .general:
            [
                L10n.prefs.section.language,
                L10n.prefs.general.language,
                L10n.prefs.section.appearance,
                L10n.prefs.appearance.mode,
                L10n.theme.system,
                L10n.theme.light,
                L10n.theme.dark,
                L10n.prefs.appearance.backgroundOpacity,
                L10n.prefs.appearance.showDeviceBezel,
                L10n.tvEnhance.title,
                L10n.prefs.power.sectionTitle,
                L10n.prefs.power.preventAutoLock,
                L10n.prefs.section.layout,
                L10n.prefs.layoutPref.devicePosition,
                "Language", "Appearance", "Theme", "Light", "Dark", "Opacity", "Bezel", "TV", "Power", "Sleep", "Layout",
            ]
        case .capture:
            [
                L10n.prefs.section.autoCapture,
                L10n.prefs.capturePref.autoStart,
                L10n.prefs.section.frameRate,
                L10n.prefs.capturePref.frameRate,
                L10n.prefs.section.android,
                L10n.prefs.scrcpyPref.bitrate,
                L10n.prefs.scrcpyPref.maxSize,
                L10n.prefs.scrcpyPref.showTouches,
                L10n.prefs.scrcpyPref.portRange,
                L10n.prefs.scrcpyPref.codec,
                "Auto", "Capture", "Mirror", "FPS", "Frame Rate", "Android", "Scrcpy", "Bitrate", "Max Size",
                "Touches", "Port", "Codec", "H.264", "H.265",
            ]
        case .recording:
            [
                L10n.prefs.section.recordingOutput,
                L10n.prefs.recording.saveLocation,
                L10n.prefs.section.recordingAudio,
                L10n.prefs.recording.enableMicrophone,
                "Recording", "Folder", "Microphone", "Audio", "Movies",
            ]
        case .permissions:
            [
                L10n.prefs.section.systemPermissions,
                L10n.prefs.section.iosPermissions,
                L10n.prefs.section.androidToolchain,
                L10n.permission.cameraName,
                L10n.permission.microphoneName,
                "Camera", "Microphone", "Permissions", "adb", "scrcpy-server", "Toolchain",
            ]
        }
    }

    /// 分页标题或关键词是否包含查询字符串；空查询匹配所有分页。
    public func matches(_ query: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        return ([title] + searchTerms).contains { $0.localizedStandardContains(trimmed) }
    }
}

// MARK: - 设置导航状态

/// 当前打开的设置窗口选中的分页，以及语言变更刷新令牌。
@Observable
public final class SettingsNavigation {
    public var selection: SettingsPane? = .general
    /// 语言切换时递增，驱动 SwiftUI 视图树重新读取 `L10n`。
    public var languageRevision = 0

    public init(selection: SettingsPane? = .general) {
        self.selection = selection
    }
}

// MARK: - 设置主视图

/// 设置窗口内容：左侧可搜索侧边栏 + 右侧分组表单。
struct SettingsView: View {
    @Bindable var navigation: SettingsNavigation
    @State private var query = ""

    init(navigation: SettingsNavigation = SettingsNavigation()) {
        self.navigation = navigation
    }

    private var matchingPanes: [SettingsPane] {
        SettingsPane.allCases.filter { $0.matches(query) }
    }

    var body: some View {
        NavigationSplitView {
            List(matchingPanes, selection: $navigation.selection) { pane in
                Label(pane.title, systemImage: pane.symbol)
                    .tag(pane)
            }
            .listItemTint(.monochrome)
            .overlay {
                if matchingPanes.isEmpty {
                    ContentUnavailableView.search(text: query)
                }
            }
            .searchable(text: $query, placement: .sidebar, prompt: Text(L10n.prefs.searchPrompt))
            .onChange(of: query) { _, _ in
                if let first = matchingPanes.first, !matchingPanes.contains(navigation.selection ?? .general) {
                    navigation.selection = first
                }
            }
            .toolbar(removing: .sidebarToggle)
            .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 260)
        } detail: {
            paneView(navigation.selection ?? .general)
        }
        .id(navigation.languageRevision)
        .frame(minWidth: 720, minHeight: 480)
        .onReceive(NotificationCenter.default.publisher(for: LocalizationManager.languageDidChangeNotification)) { _ in
            navigation.languageRevision += 1
            SettingsWindowManager.shared.updateTitle()
        }
    }

    @ViewBuilder
    private func paneView(_ pane: SettingsPane) -> some View {
        switch pane {
        case .general:
            GeneralSettingsView()
        case .capture:
            CaptureSettingsView()
        case .recording:
            RecordingSettingsView()
        case .permissions:
            PermissionsSettingsView()
        }
    }
}
