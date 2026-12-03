//
//  RecordingSettingsView.swift
//  ScreenPresenterUI
//
//  Created by Sun on 2026/12/3.
//
//  投屏录制设置分页：保存位置与麦克风采集
//

import AppKit
import ScreenPresenterCore
import SwiftUI

struct RecordingSettingsView: View {
    @State private var saveDirectory: URL? = UserPreferences.shared.recordingSaveDirectory
    @State private var microphoneEnabled: Bool = UserPreferences.shared.recordingMicrophoneEnabled

    private var displayPath: String {
        let base = saveDirectory
            ?? FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true).appendingPathComponent("Movies")
        return (base.path as NSString).abbreviatingWithTildeInPath
    }

    var body: some View {
        Form {
            Section {
                LabeledContent(L10n.prefs.recording.saveLocation) {
                    Text(displayPath)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 8) {
                    Spacer()
                    if saveDirectory != nil {
                        Button(L10n.prefs.recording.resetToDefault, action: resetFolder)
                    }
                    Button(L10n.prefs.recording.chooseFolder, action: chooseFolder)
                    Button(L10n.recording.revealDirectory, action: revealFolder)
                }

                Text(L10n.prefs.recording.saveLocationNote)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } header: {
                Text(L10n.prefs.section.recordingOutput)
            }

            Section {
                Toggle(isOn: $microphoneEnabled) {
                    Text(L10n.prefs.recording.enableMicrophone)
                    Text(L10n.prefs.recording.enableMicrophoneNote)
                }
                .onChange(of: microphoneEnabled) { _, newValue in
                    UserPreferences.shared.recordingMicrophoneEnabled = newValue
                }
            } header: {
                Text(L10n.prefs.section.recordingAudio)
            }
        }
        .formStyle(.grouped)
        .toggleStyle(.switch)
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.message = L10n.prefs.recording.saveLocation
        panel.prompt = L10n.common.ok
        panel.directoryURL = saveDirectory
            ?? FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask).first

        let handle: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .OK, let url = panel.url else { return }
            UserPreferences.shared.recordingSaveDirectory = url
            saveDirectory = url
        }

        if let window = SettingsWindowManager.shared.settingsWindow ?? NSApp.keyWindow {
            panel.beginSheetModal(for: window, completionHandler: handle)
        } else {
            handle(panel.runModal())
        }
    }

    private func resetFolder() {
        UserPreferences.shared.recordingSaveDirectory = nil
        saveDirectory = nil
    }

    private func revealFolder() {
        let root = UserPreferences.shared.recordingsRootDirectory()
        let target = FileManager.default.fileExists(atPath: root.path)
            ? root
            : (saveDirectory ?? root.deletingLastPathComponent())
        NSWorkspace.shared.open(target)
    }
}
