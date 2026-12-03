//
//  AppleDeviceBezelSpecTests.swift
//  ScreenPresenterTests
//
//  Created by Sun on 2026/12/3.
//

import CoreGraphics
import XCTest
@testable import ScreenPresenterCore
@testable import ScreenPresenterUI

final class AppleDeviceBezelSpecTests: XCTestCase {
    func testMatchIPhoneDuoClosedByResolution() {
        let spec = AppleDeviceBezelSpec.match(
            model: .iPhoneGeneric,
            resolution: CGSize(width: 1398, height: 2034)
        )
        XCTAssertEqual(spec, .iPhoneDuoClosed)
        XCTAssertEqual(spec.screenCornerRadii, CornerRadii(topLeft: 8, topRight: 59, bottomRight: 59, bottomLeft: 8))
        XCTAssertTrue(spec.hingeOnLeft)
        XCTAssertEqual(spec.cutout, .punchHole(x: 399.67, y: 29.33, width: 37, height: 37))
    }

    func testMatchIPhoneDuoOpenPortraitByResolution() {
        let spec = AppleDeviceBezelSpec.match(
            model: .iPhoneGeneric,
            resolution: CGSize(width: 2007, height: 2853)
        )
        XCTAssertEqual(spec, .iPhoneDuoOpenPortrait)
        XCTAssertEqual(spec.foldState, .open(crease: .horizontal))
        XCTAssertEqual(spec.cutout, .none)
    }

    func testMatchIPhoneDuoOpenLandscapeByResolution() {
        let spec = AppleDeviceBezelSpec.match(
            model: .iPhoneGeneric,
            resolution: CGSize(width: 2853, height: 2007)
        )
        XCTAssertEqual(spec, .iPhoneDuoOpenLandscape)
        XCTAssertEqual(spec.foldState, .open(crease: .vertical))
    }

    func testMatchIPhone18ProNarrowDynamicIsland() {
        let spec = AppleDeviceBezelSpec.match(
            model: .iPhone18Pro,
            resolution: CGSize(width: 1206, height: 2622)
        )
        XCTAssertEqual(spec, .iPhone18Pro)
        XCTAssertEqual(spec.cutout, .dynamicIsland(width: 94.67, height: 36.67, top: 14))
    }

    func testMatchIPhoneSEByResolution() {
        let spec = AppleDeviceBezelSpec.match(
            model: .iPhoneGeneric,
            resolution: CGSize(width: 750, height: 1334)
        )
        XCTAssertEqual(spec, .iPhoneSE)
        XCTAssertEqual(spec.cutout, .homeButton)
        XCTAssertTrue(spec.screenCornerRadii.isZero)
    }

    func testAppleSquirclePathBoundsMatchRect() {
        let rect = CGRect(x: 0, y: 0, width: 466, height: 678)
        let path = AppleSquirclePath.makePath(
            in: rect,
            radii: CornerRadii(topLeft: 8, topRight: 59, bottomRight: 59, bottomLeft: 8)
        )
        let box = path.boundingBoxOfPath
        XCTAssertEqual(box.minX, rect.minX, accuracy: 0.5)
        XCTAssertEqual(box.minY, rect.minY, accuracy: 0.5)
        XCTAssertEqual(box.width, rect.width, accuracy: 0.5)
        XCTAssertEqual(box.height, rect.height, accuracy: 0.5)
    }

    func testDeviceBezelViewSwitchesDuoStatesOnResolutionChange() {
        let bezel = DeviceBezelView(frame: NSRect(x: 0, y: 0, width: 400, height: 600))
        bezel.configure(deviceName: "iPhone Duo", platform: .ios)
        XCTAssertEqual(bezel.appleSpec, .iPhoneDuoClosed)

        bezel.updateResolution(CGSize(width: 2007, height: 2853))
        XCTAssertEqual(bezel.appleSpec, .iPhoneDuoOpenPortrait)

        bezel.updateResolution(CGSize(width: 2853, height: 2007))
        XCTAssertEqual(bezel.appleSpec, .iPhoneDuoOpenLandscape)
    }
}
