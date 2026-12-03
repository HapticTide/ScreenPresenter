//
//  SettingsPaneTests.swift
//  ScreenPresenterUITests
//
//  Created by Sun on 2026/12/3.
//
//  设置侧边栏分页搜索与导航单元测试
//

import ScreenPresenterCore
import XCTest
@testable import ScreenPresenterUI

final class SettingsPaneTests: XCTestCase {
    func testEmptyQueryMatchesAllPanes() {
        XCTAssertEqual(SettingsPane.allCases.filter { $0.matches("") }, SettingsPane.allCases)
        XCTAssertEqual(SettingsPane.allCases.filter { $0.matches("   ") }, SettingsPane.allCases)
    }

    func testQueryMatchesExpectedPane() {
        XCTAssertTrue(SettingsPane.general.matches("Bezel"))
        XCTAssertTrue(SettingsPane.capture.matches("Scrcpy"))
        XCTAssertTrue(SettingsPane.recording.matches("Microphone"))
        XCTAssertTrue(SettingsPane.permissions.matches("adb"))
    }

    func testUnrelatedQueryMatchesNothing() {
        XCTAssertTrue(SettingsPane.allCases.filter { $0.matches("nonexistent-xyz-token") }.isEmpty)
    }
}
