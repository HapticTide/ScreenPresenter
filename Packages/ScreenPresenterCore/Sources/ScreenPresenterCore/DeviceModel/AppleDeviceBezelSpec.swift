//
//  AppleDeviceBezelSpec.swift
//  ScreenPresenter
//
//  Created by Sun on 2026/12/3.
//
//  Apple 设备真实屏幕结构与物理边框参数
//  数据对齐 https://safearea.info/（Portrait · Display Zoom: Off）与 OfflinePlatform deviceBezel.ts
//  支持 iPhone Duo（折叠外屏 / 展开竖屏 / 展开横屏）、iPhone 18 Pro/Max、17/16/15/14/13/12/11/X/SE 及 iPad
//

import CoreGraphics
import Foundation

// MARK: - 四角半径

/// 四角半径（pt）：顺序为 [topLeft, topRight, bottomRight, bottomLeft]（与屏幕视觉坐标系一致，左上角为原点）
public struct CornerRadii: Equatable {
    public let topLeft: CGFloat
    public let topRight: CGFloat
    public let bottomRight: CGFloat
    public let bottomLeft: CGFloat

    public init(uniform radius: CGFloat) {
        topLeft = radius
        topRight = radius
        bottomRight = radius
        bottomLeft = radius
    }

    public init(topLeft: CGFloat, topRight: CGFloat, bottomRight: CGFloat, bottomLeft: CGFloat) {
        self.topLeft = topLeft
        self.topRight = topRight
        self.bottomRight = bottomRight
        self.bottomLeft = bottomLeft
    }

    public var isZero: Bool {
        topLeft <= 0 && topRight <= 0 && bottomRight <= 0 && bottomLeft <= 0
    }

    public var maxRadius: CGFloat {
        max(topLeft, topRight, bottomRight, bottomLeft)
    }

    public func inset(by delta: CGFloat) -> CornerRadii {
        CornerRadii(
            topLeft: max(0, topLeft - delta),
            topRight: max(0, topRight - delta),
            bottomRight: max(0, bottomRight - delta),
            bottomLeft: max(0, bottomLeft - delta)
        )
    }

    /// 逆时针/顺时针旋转 90° 后（横屏）四角半径映射
    public func rotatedLandscape() -> CornerRadii {
        CornerRadii(
            topLeft: bottomLeft,
            topRight: topLeft,
            bottomRight: topRight,
            bottomLeft: bottomRight
        )
    }
}

// MARK: - 屏幕开孔形态

public enum AppleScreenCutout: Equatable {
    case none
    /// 灵动岛（单位 pt，距屏幕上缘 top）
    case dynamicIsland(width: CGFloat, height: CGFloat, top: CGFloat)
    /// 刘海（单位 pt，贴紧屏幕上缘）
    case notch(width: CGFloat, height: CGFloat)
    /// 圆形/胶囊摄像头开孔（单位 pt，左上角坐标 (x, y) 相对于屏幕左上角）
    case punchHole(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat)
    /// 经典非全面屏 Home 键
    case homeButton
}

// MARK: - 侧边物理按键

public struct AppleSideButtonSpec: Equatable {
    public enum Side {
        case left
        case right
    }

    public enum Kind {
        case action
        case mute
        case volumeUp
        case volumeDown
        case power
    }

    public let side: Side
    public let topRatio: CGFloat
    public let lengthRatio: CGFloat
    public let kind: Kind
}

// MARK: - Apple 设备规格

public struct AppleDeviceBezelSpec: Equatable {
    public enum Finish: Equatable {
        case titanium
        case aluminum
        case classic
    }

    public enum FoldState: Equatable {
        case closed
        case open(crease: FoldCrease)
    }

    public enum FoldCrease: Equatable {
        case horizontal
        case vertical
    }

    public let id: String
    public let name: String
    /// 逻辑屏幕尺寸（pt）
    public let screenWidth: CGFloat
    public let screenHeight: CGFloat
    public let scale: CGFloat
    public let ppi: CGFloat
    /// 屏幕四角半径（pt）
    public let screenCornerRadii: CornerRadii
    /// 屏幕开孔/刘海/灵动岛
    public let cutout: AppleScreenCutout
    /// 四边黑边（pt）
    public let borderLeft: CGFloat
    public let borderRight: CGFloat
    public let borderTop: CGFloat
    public let borderBottom: CGFloat
    /// 金属中框厚度（pt）
    public let frameThickness: CGFloat
    /// 机身外框四角半径（pt）
    public let outerCornerRadii: CornerRadii
    /// 外壳材质
    public let finish: Finish
    /// 折叠屏转轴所在边（目前仅 iPhone Duo 折叠外屏在左侧）
    public let hingeOnLeft: Bool
    /// 折叠形态
    public let foldState: FoldState?
    /// 侧边按键
    public let buttons: [AppleSideButtonSpec]

    /// 整机外框逻辑宽度（pt）
    public var outerWidth: CGFloat {
        screenWidth + padLeft + padRight
    }

    /// 整机外框逻辑高度（pt）
    public var outerHeight: CGFloat {
        screenHeight + padTop + padBottom
    }

    public var padLeft: CGFloat {
        borderLeft + frameThickness
    }

    public var padRight: CGFloat {
        borderRight + frameThickness
    }

    public var padTop: CGFloat {
        borderTop + frameThickness
    }

    public var padBottom: CGFloat {
        borderBottom + frameThickness
    }

    public var screenAspectRatio: CGFloat {
        screenWidth / screenHeight
    }

    public var outerAspectRatio: CGFloat {
        outerWidth / outerHeight
    }

    /// 物理像素宽 × 高
    public var pixelWidth: CGFloat {
        screenWidth * scale
    }

    public var pixelHeight: CGFloat {
        screenHeight * scale
    }

    // MARK: - 按钮组预设

    public static let modernButtons: [AppleSideButtonSpec] = [
        .init(side: .left, topRatio: 0.165, lengthRatio: 0.036, kind: .action),
        .init(side: .left, topRatio: 0.235, lengthRatio: 0.072, kind: .volumeUp),
        .init(side: .left, topRatio: 0.325, lengthRatio: 0.072, kind: .volumeDown),
        .init(side: .right, topRatio: 0.255, lengthRatio: 0.11, kind: .power),
    ]

    public static let classicButtons: [AppleSideButtonSpec] = [
        .init(side: .left, topRatio: 0.155, lengthRatio: 0.034, kind: .mute),
        .init(side: .left, topRatio: 0.225, lengthRatio: 0.068, kind: .volumeUp),
        .init(side: .left, topRatio: 0.315, lengthRatio: 0.068, kind: .volumeDown),
        .init(side: .right, topRatio: 0.225, lengthRatio: 0.075, kind: .power),
    ]

    // MARK: - safearea.info 机型规格表

    /// iPhone Duo 折叠外屏 (466×678 pt, 1398×2034 px @3x)
    public static let iPhoneDuoClosed = AppleDeviceBezelSpec(
        id: "iphone-duo-closed",
        name: "iPhone Duo (Closed)",
        screenWidth: 466,
        screenHeight: 678,
        scale: 3,
        ppi: 460,
        screenCornerRadii: CornerRadii(topLeft: 8, topRight: 59, bottomRight: 59, bottomLeft: 8),
        cutout: .punchHole(x: 399.67, y: 29.33, width: 37, height: 37),
        borderLeft: 18,
        borderRight: 12,
        borderTop: 12,
        borderBottom: 12,
        frameThickness: 4,
        outerCornerRadii: CornerRadii(topLeft: 22, topRight: 75, bottomRight: 75, bottomLeft: 22),
        finish: .titanium,
        hingeOnLeft: true,
        foldState: .closed,
        buttons: [
            .init(side: .right, topRatio: 0.22, lengthRatio: 0.08, kind: .volumeUp),
            .init(side: .right, topRatio: 0.32, lengthRatio: 0.08, kind: .volumeDown),
            .init(side: .right, topRatio: 0.45, lengthRatio: 0.12, kind: .power),
        ]
    )

    /// iPhone Duo 展开内屏·竖屏 (669×951 pt, 2007×2853 px @3x)
    public static let iPhoneDuoOpenPortrait = AppleDeviceBezelSpec(
        id: "iphone-duo-open",
        name: "iPhone Duo (Open · Portrait)",
        screenWidth: 669,
        screenHeight: 951,
        scale: 3,
        ppi: 460,
        screenCornerRadii: CornerRadii(uniform: 55),
        cutout: .none,
        borderLeft: 14,
        borderRight: 14,
        borderTop: 14,
        borderBottom: 14,
        frameThickness: 4,
        outerCornerRadii: CornerRadii(uniform: 73),
        finish: .titanium,
        hingeOnLeft: false,
        foldState: .open(crease: .horizontal),
        buttons: modernButtons
    )

    /// iPhone Duo 展开内屏·横屏 (951×669 pt, 2853×2007 px @3x)
    public static let iPhoneDuoOpenLandscape = AppleDeviceBezelSpec(
        id: "iphone-duo-open-landscape",
        name: "iPhone Duo (Open · Landscape)",
        screenWidth: 951,
        screenHeight: 669,
        scale: 3,
        ppi: 460,
        screenCornerRadii: CornerRadii(uniform: 55),
        cutout: .none,
        borderLeft: 14,
        borderRight: 14,
        borderTop: 14,
        borderBottom: 14,
        frameThickness: 4,
        outerCornerRadii: CornerRadii(uniform: 73),
        finish: .titanium,
        hingeOnLeft: false,
        foldState: .open(crease: .vertical),
        buttons: [
            .init(side: .right, topRatio: 0.24, lengthRatio: 0.14, kind: .power),
        ]
    )

    /// iPhone 18 Pro (402×874 pt @3x, 窄灵动岛 94.67×36.67)
    public static let iPhone18Pro = AppleDeviceBezelSpec(
        id: "iphone-18-pro",
        name: "iPhone 18 Pro",
        screenWidth: 402,
        screenHeight: 874,
        scale: 3,
        ppi: 460,
        screenCornerRadii: CornerRadii(uniform: 62),
        cutout: .dynamicIsland(width: 94.67, height: 36.67, top: 14),
        borderLeft: 13,
        borderRight: 13,
        borderTop: 13,
        borderBottom: 13,
        frameThickness: 4,
        outerCornerRadii: CornerRadii(uniform: 79),
        finish: .titanium,
        hingeOnLeft: false,
        foldState: nil,
        buttons: modernButtons
    )

    /// iPhone 18 Pro Max (440×956 pt @3x, 窄灵动岛 94.67×36.67)
    public static let iPhone18ProMax = AppleDeviceBezelSpec(
        id: "iphone-18-pro-max",
        name: "iPhone 18 Pro Max",
        screenWidth: 440,
        screenHeight: 956,
        scale: 3,
        ppi: 460,
        screenCornerRadii: CornerRadii(uniform: 62),
        cutout: .dynamicIsland(width: 94.67, height: 36.67, top: 14),
        borderLeft: 13,
        borderRight: 13,
        borderTop: 13,
        borderBottom: 13,
        frameThickness: 4,
        outerCornerRadii: CornerRadii(uniform: 79),
        finish: .titanium,
        hingeOnLeft: false,
        foldState: nil,
        buttons: modernButtons
    )

    /// iPhone 16 Pro / 17 / 17 Pro (402×874 pt @3x, 灵动岛 125.33×36.67)
    public static let iPhone16Pro = AppleDeviceBezelSpec(
        id: "iphone-16-pro",
        name: "iPhone 16 Pro / 17 Pro",
        screenWidth: 402,
        screenHeight: 874,
        scale: 3,
        ppi: 460,
        screenCornerRadii: CornerRadii(uniform: 62),
        cutout: .dynamicIsland(width: 125.33, height: 36.67, top: 14),
        borderLeft: 13,
        borderRight: 13,
        borderTop: 13,
        borderBottom: 13,
        frameThickness: 4,
        outerCornerRadii: CornerRadii(uniform: 79),
        finish: .titanium,
        hingeOnLeft: false,
        foldState: nil,
        buttons: modernButtons
    )

    /// iPhone 16 Pro Max / 17 Pro Max (440×956 pt @3x)
    public static let iPhone16ProMax = AppleDeviceBezelSpec(
        id: "iphone-16-pro-max",
        name: "iPhone 16 Pro Max / 17 Pro Max",
        screenWidth: 440,
        screenHeight: 956,
        scale: 3,
        ppi: 460,
        screenCornerRadii: CornerRadii(uniform: 62),
        cutout: .dynamicIsland(width: 125.33, height: 36.67, top: 14),
        borderLeft: 13,
        borderRight: 13,
        borderTop: 13,
        borderBottom: 13,
        frameThickness: 4,
        outerCornerRadii: CornerRadii(uniform: 79),
        finish: .titanium,
        hingeOnLeft: false,
        foldState: nil,
        buttons: modernButtons
    )

    /// iPhone Air (420×912 pt @3x)
    public static let iPhoneAir = AppleDeviceBezelSpec(
        id: "iphone-air",
        name: "iPhone Air",
        screenWidth: 420,
        screenHeight: 912,
        scale: 3,
        ppi: 460,
        screenCornerRadii: CornerRadii(uniform: 62),
        cutout: .dynamicIsland(width: 125.33, height: 36.67, top: 14),
        borderLeft: 12,
        borderRight: 12,
        borderTop: 12,
        borderBottom: 12,
        frameThickness: 4,
        outerCornerRadii: CornerRadii(uniform: 78),
        finish: .titanium,
        hingeOnLeft: false,
        foldState: nil,
        buttons: modernButtons
    )

    /// iPhone 15 Pro / 16 / 15 / 14 Pro (393×852 pt @3x)
    public static let iPhone15Pro = AppleDeviceBezelSpec(
        id: "iphone-15-pro",
        name: "iPhone 15 Pro / 16",
        screenWidth: 393,
        screenHeight: 852,
        scale: 3,
        ppi: 460,
        screenCornerRadii: CornerRadii(uniform: 55),
        cutout: .dynamicIsland(width: 125.33, height: 36.67, top: 11),
        borderLeft: 12,
        borderRight: 12,
        borderTop: 12,
        borderBottom: 12,
        frameThickness: 4,
        outerCornerRadii: CornerRadii(uniform: 71),
        finish: .titanium,
        hingeOnLeft: false,
        foldState: nil,
        buttons: modernButtons
    )

    /// iPhone 13 / 14 / 16e / 12 / 13 mini / X 刘海屏 (390×844 / 375×812 pt @3x)
    public static let iPhoneNotch = AppleDeviceBezelSpec(
        id: "iphone-notch",
        name: "iPhone Notch",
        screenWidth: 390,
        screenHeight: 844,
        scale: 3,
        ppi: 460,
        screenCornerRadii: CornerRadii(uniform: 47.33),
        cutout: .notch(width: 162, height: 34),
        borderLeft: 14,
        borderRight: 14,
        borderTop: 14,
        borderBottom: 14,
        frameThickness: 4,
        outerCornerRadii: CornerRadii(uniform: 65),
        finish: .aluminum,
        hingeOnLeft: false,
        foldState: nil,
        buttons: classicButtons
    )

    /// iPhone SE / 8 / 7 / 6s 经典 Home 键 (375×667 pt @2x)
    public static let iPhoneSE = AppleDeviceBezelSpec(
        id: "iphone-se",
        name: "iPhone SE",
        screenWidth: 375,
        screenHeight: 667,
        scale: 2,
        ppi: 326,
        screenCornerRadii: CornerRadii(uniform: 0),
        cutout: .homeButton,
        borderLeft: 14,
        borderRight: 14,
        borderTop: 64,
        borderBottom: 68,
        frameThickness: 4,
        outerCornerRadii: CornerRadii(uniform: 52),
        finish: .classic,
        hingeOnLeft: false,
        foldState: nil,
        buttons: classicButtons
    )

    /// iPad Pro 11" 竖屏 (834×1210 pt @2x)
    public static let iPadPro11Portrait = AppleDeviceBezelSpec(
        id: "ipad-pro-11",
        name: "iPad Pro 11\"",
        screenWidth: 834,
        screenHeight: 1210,
        scale: 2,
        ppi: 264,
        screenCornerRadii: CornerRadii(uniform: 30),
        cutout: .none,
        borderLeft: 36,
        borderRight: 36,
        borderTop: 36,
        borderBottom: 36,
        frameThickness: 6,
        outerCornerRadii: CornerRadii(uniform: 72),
        finish: .aluminum,
        hingeOnLeft: false,
        foldState: nil,
        buttons: [
            .init(side: .right, topRatio: 0.08, lengthRatio: 0.045, kind: .volumeUp),
            .init(side: .right, topRatio: 0.135, lengthRatio: 0.045, kind: .volumeDown),
        ]
    )

    /// iPad Pro 11" 横屏 (1210×834 pt @2x)
    public static let iPadPro11Landscape = AppleDeviceBezelSpec(
        id: "ipad-pro-11-landscape",
        name: "iPad Pro 11\" (Landscape)",
        screenWidth: 1210,
        screenHeight: 834,
        scale: 2,
        ppi: 264,
        screenCornerRadii: CornerRadii(uniform: 30),
        cutout: .none,
        borderLeft: 36,
        borderRight: 36,
        borderTop: 36,
        borderBottom: 36,
        frameThickness: 6,
        outerCornerRadii: CornerRadii(uniform: 72),
        finish: .aluminum,
        hingeOnLeft: false,
        foldState: nil,
        buttons: [
            .init(side: .left, topRatio: 0.14, lengthRatio: 0.06, kind: .power),
        ]
    )

    // MARK: - 规格匹配

    /// 根据真实投屏帧分辨率（像素）优先识别精确的 Apple 设备形态（支持 iPhone Duo 折叠/展开实时切换与所有 iPhone/iPad）
    public static func match(model: DeviceModel, resolution: CGSize?) -> AppleDeviceBezelSpec {
        // 1. 优先用实时视频像素分辨率匹配（可准确区分 iPhone Duo 折叠/展开/横屏，即使没有 FBDeviceControl 的 productType）
        if let res = resolution, res.width > 0, res.height > 0 {
            if let byResolution = matchByResolution(res, model: model) {
                return byResolution
            }
        }

        // 2. 按 DeviceModel 回退
        switch model {
        case .iPhoneDuoClosed:
            return .iPhoneDuoClosed
        case .iPhoneDuoOpen:
            return .iPhoneDuoOpenPortrait
        case .iPhoneDuoOpenLandscape:
            return .iPhoneDuoOpenLandscape
        case .iPhone18Pro:
            return .iPhone18Pro
        case .iPhone18ProMax:
            return .iPhone18ProMax
        case .iPhone17Pro, .iPhone17, .iPhone16Pro:
            return .iPhone16Pro
        case .iPhoneAir:
            return .iPhoneAir
        case .iPhone16, .iPhone15Pro, .iPhone15, .iPhone14Pro:
            return .iPhone15Pro
        case .iPhone16e, .iPhone14, .iPhone13, .iPhone13Pro, .iPhone12, .iPhone11, .iPhoneX:
            return .iPhoneNotch
        case .iPhoneSE, .iPhoneLegacy:
            return .iPhoneSE
        default:
            return .iPhone16Pro
        }
    }

    /// 根据像素分辨率识别机型与形态（允许少量编码对齐误差）
    private static func matchByResolution(_ resolution: CGSize, model: DeviceModel) -> AppleDeviceBezelSpec? {
        let w = resolution.width
        let h = resolution.height
        let ratio = w / h

        // iPhone Duo 三种真实分辨率 (safearea.info):
        // - 折叠外屏: 1398 × 2034 (ratio ≈ 0.6873)
        // - 展开竖屏: 2007 × 2853 (ratio ≈ 0.7035)
        // - 展开横屏: 2853 × 2007 (ratio ≈ 1.4215)
        let isNear: (CGFloat, CGFloat, CGFloat) -> Bool = { actual, target, tol in
            abs(actual - target) <= tol
        }

        if isNear(w, 1398, 24), isNear(h, 2034, 24) {
            return .iPhoneDuoClosed
        }
        if isNear(w, 2007, 24), isNear(h, 2853, 24) {
            return .iPhoneDuoOpenPortrait
        }
        if isNear(w, 2853, 24), isNear(h, 2007, 24) {
            return .iPhoneDuoOpenLandscape
        }

        // 如果型号已明确是 iPhone Duo，按宽高比在三种形态间切换（兼容缩放流）
        if model == .iPhoneDuoClosed || model == .iPhoneDuoOpen || model == .iPhoneDuoOpenLandscape {
            if ratio > 1.15 {
                return .iPhoneDuoOpenLandscape
            }
            // 外屏 466/678 ≈ 0.687，展开竖屏 669/951 ≈ 0.703；如果像素宽 >= 1700 判为展开
            return w >= 1700 ? .iPhoneDuoOpenPortrait : .iPhoneDuoClosed
        }

        // 按已知标准 iPhone 像素分辨率精确匹配（含横屏互换）
        let portraitW = min(w, h)
        let portraitH = max(w, h)

        // iPhone 18 Pro / 17 Pro / 16 Pro: 1206 × 2622
        if isNear(portraitW, 1206, 16), isNear(portraitH, 2622, 16) {
            return model == .iPhone18Pro ? .iPhone18Pro : .iPhone16Pro
        }
        // iPhone 18 Pro Max / 17 Pro Max / 16 Pro Max: 1320 × 2868
        if isNear(portraitW, 1320, 16), isNear(portraitH, 2868, 16) {
            return model == .iPhone18ProMax ? .iPhone18ProMax : .iPhone16ProMax
        }
        // iPhone Air: 1260 × 2736
        if isNear(portraitW, 1260, 20), isNear(portraitH, 2736, 20) {
            return .iPhoneAir
        }
        // iPhone 16 / 15 Pro / 15 / 14 Pro: 1179 × 2556; Plus / Pro Max: 1290 × 2796
        if
            (isNear(portraitW, 1179, 16) && isNear(portraitH, 2556, 16))
            || (isNear(portraitW, 1290, 16) && isNear(portraitH, 2796, 16)) {
            return .iPhone15Pro
        }
        // iPhone 16e / 14 / 13 / 12: 1170 × 2532; 13 mini / X / XS: 1125 × 2436; Plus / 13 Pro Max: 1284 × 2778
        if
            (isNear(portraitW, 1170, 16) && isNear(portraitH, 2532, 16))
            || (isNear(portraitW, 1125, 16) && isNear(portraitH, 2436, 16))
            || (isNear(portraitW, 1284, 16) && isNear(portraitH, 2778, 16))
            || (isNear(portraitW, 828, 16) && isNear(portraitH, 1792, 16)) {
            return .iPhoneNotch
        }
        // iPhone SE / 8 / 7 / 6s: 750 × 1334 or 1080 × 1920
        if isNear(portraitW, 750, 16), isNear(portraitH, 1334, 16) {
            return .iPhoneSE
        }
        // iPad 比例区间 (0.68 ~ 0.80 且非 Duo，或横屏 1.25 ~ 1.50)
        if portraitW >= 1488, portraitH >= 2048, (portraitW / portraitH) > 0.65, (portraitW / portraitH) < 0.82 {
            return w > h ? .iPadPro11Landscape : .iPadPro11Portrait
        }

        // 未命中已知像素，但宽高比接近 Duo 折叠外屏 (0.687) 或展开屏 (0.703 / 1.42)
        if ratio > 0.67, ratio < 0.72, portraitW >= 1300 {
            return portraitW >= 1700 ? .iPhoneDuoOpenPortrait : .iPhoneDuoClosed
        }
        if ratio > 1.38, ratio < 1.46, w >= 1700 {
            return .iPhoneDuoOpenLandscape
        }

        return nil
    }
}

// MARK: - Apple 连续曲率 Squircle 路径

/// 生成对齐 Apple continuous corner（CALayerCornerCurve.continuous / safearea.info 实测路径）的 CGPath。
/// 支持非对称四角半径（例如 iPhone Duo 折叠外屏的 [8, 59, 59, 8]）。
/// 注意：输入半径按视觉屏幕方向（topLeft/topRight/bottomRight/bottomLeft）；
/// AppKit CALayer 默认 y=0 在底部，可通过 `flippedY: false`（默认 AppKit 坐标）自动映射。
public enum AppleSquirclePath {
    public static func makePath(in rect: CGRect, radii: CornerRadii, flippedY: Bool = false) -> CGPath {
        let w = rect.width
        let h = rect.height
        guard w > 0, h > 0 else { return CGPath(rect: rect, transform: nil) }

        if radii.isZero {
            return CGPath(rect: rect, transform: nil)
        }

        // 在 top-down 局部坐标系 [0, w]×[0, h] 中构造路径，最后映射到 rect（必要时翻转 Y）
        let maxK = min(w, h) / (2.0 * 1.3655)
        let tl = max(0, min(radii.topLeft, maxK))
        let tr = max(0, min(radii.topRight, maxK))
        let br = max(0, min(radii.bottomRight, maxK))
        let bl = max(0, min(radii.bottomLeft, maxK))

        struct Coeff {
            public let a0, a1, a2, a3, b3, a4, b4, a5, b5, a6, b6, a7, b7, a8, b8, m: CGFloat
            public init(_ k: CGFloat) {
                a0 = 1.3655 * k
                a1 = 1.2793 * k
                a2 = 1.1932 * k
                a3 = 1.1070 * k
                b3 = 0.00345 * k
                a4 = 1.0083 * k
                b4 = 0.00710 * k
                a5 = 0.9107 * k
                b5 = 0.01459 * k
                a6 = 0.8133 * k
                b6 = 0.03274 * k
                a7 = 0.6166 * k
                b7 = 0.06940 * k
                a8 = 0.4378 * k
                b8 = 0.14895 * k
                m = 0.29338 * k
            }
        }

        let TR = Coeff(tr)
        let BR = Coeff(br)
        let BL = Coeff(bl)
        let TL = Coeff(tl)

        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            let mappedY = flippedY ? (rect.minY + y) : (rect.maxY - y)
            return CGPoint(x: rect.minX + x, y: mappedY)
        }

        let path = CGMutablePath()
        path.move(to: pt(w - TR.a0, 0))

        // Top-right
        if tr > 0 {
            path.addCurve(to: pt(w - TR.a3, TR.b3), control1: pt(w - TR.a1, 0), control2: pt(w - TR.a2, 0))
            path.addCurve(to: pt(w - TR.a6, TR.b6), control1: pt(w - TR.a4, TR.b4), control2: pt(w - TR.a5, TR.b5))
            path.addCurve(to: pt(w - TR.m, TR.m), control1: pt(w - TR.a7, TR.b7), control2: pt(w - TR.a8, TR.b8))
            path.addCurve(to: pt(w - TR.b6, TR.a6), control1: pt(w - TR.b8, TR.a8), control2: pt(w - TR.b7, TR.a7))
            path.addCurve(to: pt(w - TR.b3, TR.a3), control1: pt(w - TR.b5, TR.a5), control2: pt(w - TR.b4, TR.a4))
            path.addCurve(to: pt(w, TR.a0), control1: pt(w, TR.a2), control2: pt(w, TR.a1))
        } else {
            path.addLine(to: pt(w, 0))
        }

        path.addLine(to: pt(w, h - BR.a0))

        // Bottom-right
        if br > 0 {
            path.addCurve(to: pt(w - BR.b3, h - BR.a3), control1: pt(w, h - BR.a1), control2: pt(w, h - BR.a2))
            path.addCurve(
                to: pt(w - BR.b6, h - BR.a6),
                control1: pt(w - BR.b4, h - BR.a4),
                control2: pt(w - BR.b5, h - BR.a5)
            )
            path.addCurve(
                to: pt(w - BR.m, h - BR.m),
                control1: pt(w - BR.b7, h - BR.a7),
                control2: pt(w - BR.b8, h - BR.a8)
            )
            path.addCurve(
                to: pt(w - BR.a6, h - BR.b6),
                control1: pt(w - BR.a8, h - BR.b8),
                control2: pt(w - BR.a7, h - BR.b7)
            )
            path.addCurve(
                to: pt(w - BR.a3, h - BR.b3),
                control1: pt(w - BR.a5, h - BR.b5),
                control2: pt(w - BR.a4, h - BR.b4)
            )
            path.addCurve(to: pt(w - BR.a0, h), control1: pt(w - BR.a2, h), control2: pt(w - BR.a1, h))
        } else {
            path.addLine(to: pt(w, h))
        }

        path.addLine(to: pt(BL.a0, h))

        // Bottom-left
        if bl > 0 {
            path.addCurve(to: pt(BL.a3, h - BL.b3), control1: pt(BL.a1, h), control2: pt(BL.a2, h))
            path.addCurve(to: pt(BL.a6, h - BL.b6), control1: pt(BL.a4, h - BL.b4), control2: pt(BL.a5, h - BL.b5))
            path.addCurve(to: pt(BL.m, h - BL.m), control1: pt(BL.a7, h - BL.b7), control2: pt(BL.a8, h - BL.b8))
            path.addCurve(to: pt(BL.b6, h - BL.a6), control1: pt(BL.b8, h - BL.a8), control2: pt(BL.b7, h - BL.a7))
            path.addCurve(to: pt(BL.b3, h - BL.a3), control1: pt(BL.b5, h - BL.a5), control2: pt(BL.b4, h - BL.a4))
            path.addCurve(to: pt(0, h - BL.a0), control1: pt(0, h - BL.a2), control2: pt(0, h - BL.a1))
        } else {
            path.addLine(to: pt(0, h))
        }

        path.addLine(to: pt(0, TL.a0))

        // Top-left
        if tl > 0 {
            path.addCurve(to: pt(TL.b3, TL.a3), control1: pt(0, TL.a1), control2: pt(0, TL.a2))
            path.addCurve(to: pt(TL.b6, TL.a6), control1: pt(TL.b4, TL.a4), control2: pt(TL.b5, TL.a5))
            path.addCurve(to: pt(TL.m, TL.m), control1: pt(TL.b7, TL.a7), control2: pt(TL.b8, TL.a8))
            path.addCurve(to: pt(TL.a6, TL.b6), control1: pt(TL.a8, TL.b8), control2: pt(TL.a7, TL.b7))
            path.addCurve(to: pt(TL.a3, TL.b3), control1: pt(TL.a5, TL.b5), control2: pt(TL.a4, TL.b4))
            path.addCurve(to: pt(TL.a0, 0), control1: pt(TL.a2, 0), control2: pt(TL.a1, 0))
        } else {
            path.addLine(to: pt(0, 0))
        }

        path.closeSubpath()
        return path
    }
}
