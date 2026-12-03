//
//  CaptureSettingsView.swift
//  ScreenPresenterUI
//
//  Created by Sun on 2026/12/3.
//
//  捕获设置分页：帧率与 Android (Scrcpy) 参数
//

import ScreenPresenterCore
import SwiftUI

struct CaptureSettingsView: View {
    private static let frameRateOptions = [30, 60, 120]
    private static let bitrateOptions = [4, 8, 16, 32]
    private static let maxSizeOptions = [0, 1280, 1920, 2560]

    @State private var autoStartCapture: Bool = UserPreferences.shared.autoStartCapture
    @State private var captureFrameRate: Int = Self.normalizedFrameRate(UserPreferences.shared.captureFrameRate)
    @State private var scrcpyBitrate: Int = Self.normalizedBitrate(UserPreferences.shared.scrcpyBitrate)
    @State private var scrcpyMaxSize: Int = Self.normalizedMaxSize(UserPreferences.shared.scrcpyMaxSize)
    @State private var scrcpyShowTouches: Bool = UserPreferences.shared.scrcpyShowTouches
    @State private var portStartText: String = .init(UserPreferences.shared.scrcpyPortRangeStart)
    @State private var portEndText: String = .init(UserPreferences.shared.scrcpyPortRangeEnd)
    @State private var scrcpyCodec: ScrcpyCodecType = UserPreferences.shared.scrcpyCodec

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $autoStartCapture) {
                    Text(L10n.prefs.capturePref.autoStart)
                    Text(L10n.prefs.capturePref.autoStartHelp)
                }
                .onChange(of: autoStartCapture) { _, newValue in
                    UserPreferences.shared.autoStartCapture = newValue
                }
            } header: {
                Text(L10n.prefs.section.autoCapture)
            }

            Section {
                Picker(selection: $captureFrameRate) {
                    ForEach(Self.frameRateOptions, id: \.self) { fps in
                        Text("\(fps) FPS").tag(fps)
                    }
                } label: {
                    Text(L10n.prefs.capturePref.frameRate)
                    Text(L10n.prefs.capturePref.frameRateNote)
                }
                .pickerStyle(.segmented)
                .onChange(of: captureFrameRate) { _, newValue in
                    UserPreferences.shared.captureFrameRate = newValue
                }
            } header: {
                Text(L10n.prefs.section.frameRate)
            }

            Section {
                Picker(selection: $scrcpyBitrate) {
                    ForEach(Self.bitrateOptions, id: \.self) { bitrate in
                        Text(L10n.prefs.scrcpyPref.mbps(bitrate)).tag(bitrate)
                    }
                } label: {
                    Text(L10n.prefs.scrcpyPref.bitrate)
                }
                .onChange(of: scrcpyBitrate) { _, newValue in
                    UserPreferences.shared.scrcpyBitrate = newValue
                }

                Picker(selection: $scrcpyMaxSize) {
                    ForEach(Self.maxSizeOptions, id: \.self) { size in
                        Text(size == 0 ? L10n.prefs.scrcpyPref.noLimit : L10n.prefs.scrcpyPref.pixels(size))
                            .tag(size)
                    }
                } label: {
                    Text(L10n.prefs.scrcpyPref.maxSize)
                    Text(L10n.prefs.scrcpyPref.maxSizeNote)
                }
                .onChange(of: scrcpyMaxSize) { _, newValue in
                    UserPreferences.shared.scrcpyMaxSize = newValue
                }

                Toggle(isOn: $scrcpyShowTouches) {
                    Text(L10n.prefs.scrcpyPref.showTouches)
                }
                .onChange(of: scrcpyShowTouches) { _, newValue in
                    UserPreferences.shared.scrcpyShowTouches = newValue
                }

                LabeledContent(L10n.prefs.scrcpyPref.portRange) {
                    HStack(spacing: 6) {
                        TextField("", text: $portStartText)
                            .textFieldStyle(.roundedBorder)
                            .multilineTextAlignment(.center)
                            .monospacedDigit()
                            .frame(width: 72)
                            .onSubmit(commitPortStart)
                            .onChange(of: portStartText) { _, _ in commitPortStartIfValid() }

                        Text("-")
                            .foregroundStyle(.secondary)

                        TextField("", text: $portEndText)
                            .textFieldStyle(.roundedBorder)
                            .multilineTextAlignment(.center)
                            .monospacedDigit()
                            .frame(width: 72)
                            .onSubmit(commitPortEnd)
                            .onChange(of: portEndText) { _, _ in commitPortEndIfValid() }
                    }
                }

                Picker(selection: $scrcpyCodec) {
                    ForEach(ScrcpyCodecType.allCases, id: \.self) { codec in
                        Text(codec.displayName).tag(codec)
                    }
                } label: {
                    Text(L10n.prefs.scrcpyPref.codec)
                }
                .onChange(of: scrcpyCodec) { _, newValue in
                    UserPreferences.shared.scrcpyCodec = newValue
                }
            } header: {
                Text(L10n.prefs.section.android)
            }
        }
        .formStyle(.grouped)
        .toggleStyle(.switch)
        .onReceive(NotificationCenter.default.publisher(for: .autoStartCaptureSettingDidChange)) { _ in
            autoStartCapture = UserPreferences.shared.autoStartCapture
        }
    }

    private func commitPortStartIfValid() {
        if let port = Int(portStartText), (1024...65535).contains(port) {
            UserPreferences.shared.scrcpyPortRangeStart = port
        }
    }

    private func commitPortStart() {
        guard let port = Int(portStartText), (1024...65535).contains(port) else {
            portStartText = String(UserPreferences.shared.scrcpyPortRangeStart)
            return
        }
        UserPreferences.shared.scrcpyPortRangeStart = port
    }

    private func commitPortEndIfValid() {
        if let port = Int(portEndText), (1024...65535).contains(port) {
            UserPreferences.shared.scrcpyPortRangeEnd = port
        }
    }

    private func commitPortEnd() {
        guard let port = Int(portEndText), (1024...65535).contains(port) else {
            portEndText = String(UserPreferences.shared.scrcpyPortRangeEnd)
            return
        }
        UserPreferences.shared.scrcpyPortRangeEnd = port
    }

    private static func normalizedFrameRate(_ value: Int) -> Int {
        frameRateOptions.contains(value) ? value : 120
    }

    private static func normalizedBitrate(_ value: Int) -> Int {
        bitrateOptions.contains(value) ? value : 32
    }

    private static func normalizedMaxSize(_ value: Int) -> Int {
        maxSizeOptions.contains(value) ? value : 2560
    }
}
