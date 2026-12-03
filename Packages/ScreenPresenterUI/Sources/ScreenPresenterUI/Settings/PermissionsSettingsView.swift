//
//  PermissionsSettingsView.swift
//  ScreenPresenterUI
//
//  Created by Sun on 2026/12/3.
//
//  权限与工具链设置分页：麦克风、摄像头权限与 Android 工具链状态
//

import AppKit
import AVFoundation
import ScreenPresenterCore
import SwiftUI

struct PermissionsSettingsView: View {
    @State private var microphoneGranted = false
    @State private var cameraGranted = false
    @State private var adbStatus: ToolchainStatus = .notInstalled
    @State private var adbVersionDescription = ""
    @State private var hasScrcpyServer = false
    @State private var isRefreshingToolchain = false

    private static let cameraSettingsURL = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera"
    )!
    private static let microphoneSettingsURL = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"
    )!

    var body: some View {
        Form {
            Section {
                permissionRow(
                    title: L10n.permission.microphoneName,
                    description: L10n.permission.microphoneDesc,
                    granted: microphoneGranted,
                    settingsURL: Self.microphoneSettingsURL,
                    revokeHint: L10n.permission.revokeMicrophoneHint
                )
            } header: {
                Text(L10n.prefs.section.systemPermissions)
            }

            Section {
                permissionRow(
                    title: L10n.permission.cameraName,
                    description: L10n.permission.cameraDesc,
                    granted: cameraGranted,
                    settingsURL: Self.cameraSettingsURL,
                    revokeHint: L10n.permission.revokeCameraHint
                )
            } header: {
                Text(L10n.prefs.section.iosPermissions)
            } footer: {
                Text(L10n.permission.revokeNote)
            }

            Section {
                toolchainRow(
                    name: "adb",
                    description: L10n.prefs.toolchain.adbDesc,
                    icon: adbIcon,
                    iconColor: adbColor,
                    statusText: adbStatusText
                )

                toolchainRow(
                    name: "scrcpy-server",
                    description: L10n.prefs.toolchain.scrcpyServerDesc,
                    icon: hasScrcpyServer ? "checkmark.circle.fill" : "xmark.circle",
                    iconColor: hasScrcpyServer ? .green : .orange,
                    statusText: hasScrcpyServer
                        ? L10n.prefs.toolchain.bundled("5.0.1")
                        : L10n.prefs.toolchain.notInstalled
                )

                HStack {
                    Spacer()
                    Button {
                        refreshToolchain()
                    } label: {
                        Label(L10n.prefs.toolchain.refreshStatus, systemImage: "arrow.clockwise")
                    }
                    .disabled(isRefreshingToolchain)
                }
            } header: {
                Text(L10n.prefs.section.androidToolchain)
            }
        }
        .formStyle(.grouped)
        .onAppear {
            refreshPermissions()
            syncToolchainSnapshot()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshPermissions()
        }
    }

    private func permissionRow(
        title: String,
        description: String,
        granted: Bool,
        settingsURL: URL,
        revokeHint: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(granted ? Color.green : Color.orange)

                Text(title)
                    .font(.body)

                Text(granted ? L10n.permission.granted : L10n.permission.denied)
                    .font(.caption)
                    .foregroundStyle(granted ? Color.green : Color.orange)

                Spacer()

                if granted {
                    Button(L10n.permission.revoke) {
                        confirmRevoke(hint: revokeHint, settingsURL: settingsURL)
                    }
                } else {
                    Button(L10n.permission.openSystemPrefs) {
                        NSWorkspace.shared.open(settingsURL)
                    }
                }
            }

            Text(description)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func toolchainRow(
        name: String,
        description: String,
        icon: String,
        iconColor: Color,
        statusText: String
    ) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(iconColor)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.body)
                Text(description)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Text(statusText)
                .font(.caption)
                .foregroundStyle(iconColor)
        }
    }

    private var adbIcon: String {
        switch adbStatus {
        case .installed: "checkmark.circle.fill"
        case .notInstalled: "xmark.circle"
        case .installing: "arrow.down.circle"
        case .error: "exclamationmark.circle.fill"
        }
    }

    private var adbColor: Color {
        switch adbStatus {
        case .installed: .green
        case .notInstalled: .orange
        case .installing: .accentColor
        case .error: .red
        }
    }

    private var adbStatusText: String {
        switch adbStatus {
        case .installed: adbVersionDescription
        case .notInstalled: L10n.prefs.toolchain.notInstalled
        case .installing: L10n.common.checking
        case let .error(message): message
        }
    }

    private func refreshPermissions() {
        cameraGranted = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
        microphoneGranted = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    }

    private func syncToolchainSnapshot() {
        let toolchain = AppState.shared.toolchainManager
        adbStatus = toolchain.adbStatus
        adbVersionDescription = toolchain.adbVersionDescription
        hasScrcpyServer = toolchain.scrcpyServerPath != nil
    }

    private func refreshToolchain() {
        guard !isRefreshingToolchain else { return }
        isRefreshingToolchain = true
        Task {
            await AppState.shared.toolchainManager.refresh()
            syncToolchainSnapshot()
            isRefreshingToolchain = false
        }
    }

    private func confirmRevoke(hint: String, settingsURL: URL) {
        let alert = NSAlert()
        alert.messageText = L10n.permission.revokeTitle
        alert.informativeText = hint
        alert.alertStyle = .informational
        alert.addButton(withTitle: L10n.permission.openSystemPrefs)
        alert.addButton(withTitle: L10n.common.cancel)

        if alert.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.open(settingsURL)
        }
    }
}
