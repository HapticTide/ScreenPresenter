//
//  GeneralSettingsView.swift
//  ScreenPresenterUI
//
//  Created by Sun on 2026/12/3.
//
//  通用设置分页：语言、外观、电源管理、布局
//

import ScreenPresenterCore
import SwiftUI

struct GeneralSettingsView: View {
    @State private var appLanguage: AppLanguage = LocalizationManager.shared.currentLanguage
    @State private var appAppearance: AppAppearance = UserPreferences.shared.appAppearance
    @State private var backgroundOpacity: Double = .init(UserPreferences.shared.backgroundOpacity)
    @State private var showDeviceBezel: Bool = UserPreferences.shared.showDeviceBezel
    @State private var tvPresentationEnhanceEnabled: Bool = UserPreferences.shared.tvPresentationEnhanceEnabled
    @State private var preventAutoLockDuringCapture: Bool = UserPreferences.shared.preventAutoLockDuringCapture
    @State private var iosOnLeft: Bool = UserPreferences.shared.iosOnLeft

    var body: some View {
        Form {
            Section {
                Picker(selection: $appLanguage) {
                    ForEach(AppLanguage.allCases, id: \.self) { language in
                        Text(language.nativeName).tag(language)
                    }
                } label: {
                    Text(L10n.prefs.general.language)
                }
                .onChange(of: appLanguage) { _, newValue in
                    LocalizationManager.shared.setLanguage(newValue)
                }
            } header: {
                Text(L10n.prefs.section.language)
            }

            Section {
                Picker(selection: $appAppearance) {
                    ForEach(AppAppearance.allCases, id: \.self) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                } label: {
                    Text(L10n.prefs.appearance.mode)
                }
                .pickerStyle(.segmented)
                .onChange(of: appAppearance) { _, newValue in
                    UserPreferences.shared.appAppearance = newValue
                }

                SettingsSliderRow(
                    title: L10n.prefs.appearance.backgroundOpacity,
                    value: $backgroundOpacity,
                    range: 0...1,
                    step: 0.01,
                    valueText: { String(format: "%.0f%%", $0 * 100) },
                    boundsText: { String(format: "%.0f%%", $0 * 100) }
                )
                .onChange(of: backgroundOpacity) { _, newValue in
                    UserPreferences.shared.backgroundOpacity = CGFloat(newValue)
                    NotificationCenter.default.post(name: .backgroundColorDidChange, object: nil)
                }

                Toggle(isOn: $showDeviceBezel) {
                    Text(L10n.prefs.appearance.showDeviceBezel)
                }
                .onChange(of: showDeviceBezel) { _, newValue in
                    UserPreferences.shared.showDeviceBezel = newValue
                }

                Toggle(isOn: $tvPresentationEnhanceEnabled) {
                    Text(L10n.tvEnhance.title)
                    Text(L10n.tvEnhance.help)
                }
                .onChange(of: tvPresentationEnhanceEnabled) { _, newValue in
                    UserPreferences.shared.tvPresentationEnhanceEnabled = newValue
                }
            } header: {
                Text(L10n.prefs.section.appearance)
            }

            Section {
                Toggle(isOn: $preventAutoLockDuringCapture) {
                    Text(L10n.prefs.power.preventAutoLock)
                    Text(L10n.prefs.power.preventAutoLockHelp)
                }
                .onChange(of: preventAutoLockDuringCapture) { _, newValue in
                    UserPreferences.shared.preventAutoLockDuringCapture = newValue
                }
            } header: {
                Text(L10n.prefs.power.sectionTitle)
            }

            Section {
                Picker(selection: $iosOnLeft) {
                    Text(L10n.prefs.layoutPref.iosOnLeft).tag(true)
                    Text(L10n.prefs.layoutPref.androidOnLeft).tag(false)
                } label: {
                    Text(L10n.prefs.layoutPref.devicePosition)
                }
                .pickerStyle(.segmented)
                .onChange(of: iosOnLeft) { _, newValue in
                    UserPreferences.shared.iosOnLeft = newValue
                }
            } header: {
                Text(L10n.prefs.section.layout)
            }
        }
        .formStyle(.grouped)
        .toggleStyle(.switch)
        .onReceive(NotificationCenter.default.publisher(for: .appAppearanceDidChange)) { _ in
            appAppearance = UserPreferences.shared.appAppearance
        }
        .onReceive(NotificationCenter.default.publisher(for: .deviceBezelVisibilityDidChange)) { _ in
            showDeviceBezel = UserPreferences.shared.showDeviceBezel
        }
        .onReceive(NotificationCenter.default.publisher(for: .tvPresentationEnhanceDidChange)) { _ in
            tvPresentationEnhanceEnabled = UserPreferences.shared.tvPresentationEnhanceEnabled
        }
        .onReceive(NotificationCenter.default.publisher(for: .preventAutoLockSettingDidChange)) { _ in
            preventAutoLockDuringCapture = UserPreferences.shared.preventAutoLockDuringCapture
        }
    }
}
