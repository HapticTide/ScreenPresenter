//
//  DeviceBezelView.swift
//  ScreenPresenter
//
//  Created by Sun on 2025/12/23.
//
//  设备边框视图
//  iOS 设备基于 safearea.info 真实物理数据与 Apple 连续曲率 squircle 路径渲染（含 iPhone Duo 折叠/展开态）
//  Android 设备保留品牌边框与开孔特征渲染
//

import AppKit
import ScreenPresenterCore

// MARK: - 设备边框视图

final class DeviceBezelView: NSView {
    // MARK: - 属性

    private(set) var deviceModel: DeviceModel = .unknown

    /// 当前解析出的 Apple 设备规格（仅 iOS 有效）
    private(set) var appleSpec: AppleDeviceBezelSpec?

    /// 最近一次视频捕获的像素分辨率（用于实时识别 iPhone Duo 折叠/展开与各代 iPhone）
    private(set) var captureResolution: CGSize = .zero

    /// 屏幕内容区域的宽高比（与视频宽高比一致，避免渲染时产生黑边）
    private(set) var screenAspectRatio: CGFloat = 9.0 / 19.5

    /// 设备整体的宽高比（包含边框，用于外部布局参考）
    private(set) var aspectRatio: CGFloat = 9.0 / 19.0

    /// 顶部特征（刘海/灵动岛/摄像头开孔）的底部 Y 坐标（相对于 screenContentView 顶部）
    private(set) var topFeatureBottomInset: CGFloat = 0

    // MARK: - UI 组件

    /// 金属外壳边框图层（最外层）
    private let metalFrameLayer = CALayer()
    /// 金属外壳遮罩（支持非对称连续圆角）
    private let metalFrameMaskLayer = CAShapeLayer()
    /// 屏幕黑色边框图层（中间层）
    private let screenBezelLayer = CALayer()
    /// 屏幕黑色边框遮罩（支持非对称连续圆角）
    private let screenBezelMaskLayer = CAShapeLayer()
    /// 屏幕内容遮罩（支持非对称连续圆角，如 iPhone Duo 外屏 [8, 59, 59, 8]）
    private let screenContentMaskLayer = CAShapeLayer()
    /// 折叠屏转轴/折痕装饰层
    private var foldDecorationLayer: CALayer?
    /// 顶部特征层（刘海/灵动岛/摄像头开孔）
    private var featureLayer: CAShapeLayer?
    /// Home 按钮层
    private var homeButtonLayer: CAShapeLayer?
    private var homeButtonInnerLayer: CAShapeLayer?
    /// 侧边按钮层
    private var sideButtonLayers: [CALayer] = []

    private(set) var screenContentView = NSView()

    /// 顶部特征覆盖视图（在 screenContentView 之上，用于显示刘海/灵动岛/开孔/折痕）
    private let featureOverlayView = FeatureOverlayView()

    // MARK: - 初始化

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupUI()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupUI()
    }

    // MARK: - 配置方法

    func configure(device: IOSDevice, aspectRatio: CGFloat? = nil) {
        deviceModel = device.deviceModel
        resolveAppleSpec()
        screenAspectRatio = aspectRatio ?? appleSpec?.screenAspectRatio ?? deviceModel.defaultScreenAspectRatio
        updateLayersAndSubviews()
    }

    func configure(device: AndroidDevice, aspectRatio: CGFloat? = nil) {
        deviceModel = device.deviceModel
        appleSpec = nil
        screenAspectRatio = aspectRatio ?? deviceModel.defaultScreenAspectRatio
        updateLayersAndSubviews()
    }

    func configure(deviceName: String?, platform: DevicePlatform, aspectRatio: CGFloat? = nil) {
        deviceModel = DeviceModel.identify(from: deviceName, platform: platform)
        resolveAppleSpec()
        screenAspectRatio = aspectRatio ?? appleSpec?.screenAspectRatio ?? deviceModel.defaultScreenAspectRatio
        updateLayersAndSubviews()
    }

    func configure(model: DeviceModel, aspectRatio: CGFloat? = nil) {
        deviceModel = model
        resolveAppleSpec()
        screenAspectRatio = aspectRatio ?? appleSpec?.screenAspectRatio ?? model.defaultScreenAspectRatio
        updateLayersAndSubviews()
    }

    /// 更新屏幕内容区域的宽高比
    func updateAspectRatio(_ ratio: CGFloat) {
        guard ratio > 0, ratio != screenAspectRatio else { return }
        screenAspectRatio = ratio
        updateLayersAndSubviews()
    }

    /// 更新真实视频捕获分辨率（触发 iPhone Duo 折叠/展开及机型规格的实时匹配）
    func updateResolution(_ resolution: CGSize) {
        guard resolution.width > 0, resolution.height > 0 else { return }
        captureResolution = resolution
        let newRatio = resolution.width / resolution.height
        let oldSpec = appleSpec
        resolveAppleSpec()
        let specChanged = oldSpec != appleSpec
        if specChanged || abs(newRatio - screenAspectRatio) > 0.0005 {
            screenAspectRatio = newRatio
            updateLayersAndSubviews()
        }
    }

    private func resolveAppleSpec() {
        guard deviceModel.isIOS else {
            appleSpec = nil
            return
        }
        let res: CGSize? = (captureResolution.width > 0 && captureResolution.height > 0) ? captureResolution : nil
        appleSpec = AppleDeviceBezelSpec.match(model: deviceModel, resolution: res)
    }

    /// 是否为横屏模式（宽高比 > 1）
    private var isLandscape: Bool {
        screenAspectRatio > 1.0
    }

    // MARK: - UI 设置

    private func setupUI() {
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        metalFrameLayer.masksToBounds = true
        metalFrameLayer.cornerCurve = .continuous
        layer?.addSublayer(metalFrameLayer)

        screenBezelLayer.masksToBounds = true
        screenBezelLayer.cornerCurve = .continuous
        metalFrameLayer.addSublayer(screenBezelLayer)

        screenContentView.wantsLayer = true
        screenContentView.layer?.backgroundColor = NSColor.clear.cgColor
        screenContentView.layer?.masksToBounds = true
        screenContentView.layer?.cornerCurve = .continuous
        addSubview(screenContentView)

        featureOverlayView.wantsLayer = true
        featureOverlayView.layer?.backgroundColor = NSColor.clear.cgColor
        addSubview(featureOverlayView)

        updateLayers()
    }

    // MARK: - 布局

    override func layout() {
        super.layout()
        updateLayers()
    }

    private func updateLayers() {
        guard bounds.width > 0, bounds.height > 0 else { return }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        if let spec = appleSpec {
            updateAppleLayers(spec: spec)
        } else {
            updateGenericLayers()
        }
    }

    // MARK: - Apple 设备真实规格渲染（safearea.info + Squircle）

    private func updateAppleLayers(spec: AppleDeviceBezelSpec) {
        // 判断是否需要把竖屏规格旋转 90° 到横屏（iPhone Duo Open Landscape 与 iPad Landscape 本身已是横屏规格）
        let specIsNaturallyLandscape = spec.screenWidth > spec.screenHeight
        let rotateToLandscape = isLandscape && !specIsNaturallyLandscape

        let logicalScreenW = rotateToLandscape ? spec.screenHeight : spec.screenWidth
        let logicalScreenH = rotateToLandscape ? spec.screenWidth : spec.screenHeight

        // 用真实视频比例微调逻辑宽，确保画面无黑边
        let effectiveScreenW = logicalScreenH * screenAspectRatio
        let effectiveScreenH = logicalScreenH

        let padLeft = rotateToLandscape ? spec.padBottom : spec.padLeft
        let padRight = rotateToLandscape ? spec.padTop : spec.padRight
        let padTop = rotateToLandscape ? spec.padLeft : spec.padTop
        let padBottom = rotateToLandscape ? spec.padRight : spec.padBottom

        let frameT = spec.frameThickness
        let outerW = effectiveScreenW + padLeft + padRight
        let outerH = effectiveScreenH + padTop + padBottom
        let deviceAspect = outerW / outerH
        aspectRatio = deviceAspect

        let containerAspect = bounds.width / bounds.height
        let deviceWidth: CGFloat
        let deviceHeight: CGFloat
        if deviceAspect < containerAspect {
            deviceHeight = bounds.height
            deviceWidth = deviceHeight * deviceAspect
        } else {
            deviceWidth = bounds.width
            deviceHeight = deviceWidth / deviceAspect
        }

        let deviceRect = CGRect(
            x: (bounds.width - deviceWidth) / 2,
            y: (bounds.height - deviceHeight) / 2,
            width: deviceWidth,
            height: deviceHeight
        )

        // pt -> 视图坐标缩放系数
        let ptScale = deviceWidth / outerW

        let frameThicknessPx = frameT * ptScale
        let padLeftPx = padLeft * ptScale
        let padRightPx = padRight * ptScale
        let padTopPx = padTop * ptScale
        let padBottomPx = padBottom * ptScale

        let backingScale = window?.backingScaleFactor ?? 2.0
        // AppKit y 轴向上：bottom 对应 minY，top 对应 maxY
        var screenRect = CGRect(
            x: deviceRect.minX + padLeftPx,
            y: deviceRect.minY + padBottomPx,
            width: deviceRect.width - padLeftPx - padRightPx,
            height: deviceRect.height - padTopPx - padBottomPx
        )
        screenRect = CGRect(
            x: round(screenRect.minX * backingScale) / backingScale,
            y: round(screenRect.minY * backingScale) / backingScale,
            width: round(screenRect.width * backingScale) / backingScale,
            height: round(screenRect.height * backingScale) / backingScale
        )

        let rawOuterRadii = rotateToLandscape ? spec.outerCornerRadii.rotatedLandscape() : spec.outerCornerRadii
        let rawScreenRadii = rotateToLandscape ? spec.screenCornerRadii.rotatedLandscape() : spec.screenCornerRadii

        let outerRadii = CornerRadii(
            topLeft: rawOuterRadii.topLeft * ptScale,
            topRight: rawOuterRadii.topRight * ptScale,
            bottomRight: rawOuterRadii.bottomRight * ptScale,
            bottomLeft: rawOuterRadii.bottomLeft * ptScale
        )
        let bezelInnerRadii = outerRadii.inset(by: frameThicknessPx)
        let screenRadii = CornerRadii(
            topLeft: rawScreenRadii.topLeft * ptScale,
            topRight: rawScreenRadii.topRight * ptScale,
            bottomRight: rawScreenRadii.bottomRight * ptScale,
            bottomLeft: rawScreenRadii.bottomLeft * ptScale
        )

        // 1. 金属中框
        metalFrameLayer.frame = deviceRect
        metalFrameLayer.cornerRadius = 0
        metalFrameMaskLayer.frame = metalFrameLayer.bounds
        metalFrameMaskLayer.path = AppleSquirclePath.makePath(in: metalFrameLayer.bounds, radii: outerRadii)
        metalFrameLayer.mask = metalFrameMaskLayer
        metalFrameLayer.backgroundColor = appleFrameColor(for: spec.finish).cgColor

        // 2. 屏幕黑色内框
        let bezelFrame = CGRect(
            x: frameThicknessPx,
            y: frameThicknessPx,
            width: max(0, deviceRect.width - frameThicknessPx * 2),
            height: max(0, deviceRect.height - frameThicknessPx * 2)
        )
        screenBezelLayer.frame = bezelFrame
        screenBezelLayer.cornerRadius = 0
        screenBezelMaskLayer.frame = screenBezelLayer.bounds
        screenBezelMaskLayer.path = AppleSquirclePath.makePath(in: screenBezelLayer.bounds, radii: bezelInnerRadii)
        screenBezelLayer.mask = screenBezelMaskLayer
        screenBezelLayer.backgroundColor = NSColor(red: 0.02, green: 0.02, blue: 0.02, alpha: 1.0).cgColor

        // 3. 屏幕内容区（支持非对称连续圆角）
        screenContentView.frame = screenRect
        screenContentView.layer?.cornerRadius = 0
        if screenRadii.isZero {
            screenContentView.layer?.mask = nil
        } else {
            screenContentMaskLayer.frame = screenContentView.bounds
            screenContentMaskLayer.path = AppleSquirclePath.makePath(in: screenContentView.bounds, radii: screenRadii)
            screenContentView.layer?.mask = screenContentMaskLayer
        }
        currentScreenCornerRadius = screenRadii.maxRadius

        // 4. 覆盖层
        featureOverlayView.frame = bounds

        updateAppleCutout(spec: spec, screenRect: screenRect, ptScale: ptScale, rotated: rotateToLandscape)
        updateFoldDecoration(spec: spec, deviceRect: deviceRect, screenRect: screenRect, ptScale: ptScale, rotated: rotateToLandscape)
        updateAppleSideButtons(spec: spec, deviceRect: deviceRect, rotated: rotateToLandscape)
    }

    private func appleFrameColor(for finish: AppleDeviceBezelSpec.Finish) -> NSColor {
        switch finish {
        case .titanium:
            NSColor(red: 0.45, green: 0.45, blue: 0.47, alpha: 1.0)
        case .aluminum:
            NSColor(red: 0.50, green: 0.51, blue: 0.53, alpha: 1.0)
        case .classic:
            NSColor(red: 0.40, green: 0.40, blue: 0.42, alpha: 1.0)
        }
    }

    private func updateAppleCutout(
        spec: AppleDeviceBezelSpec,
        screenRect: CGRect,
        ptScale: CGFloat,
        rotated: Bool
    ) {
        clearFeatureLayers()
        topFeatureBottomInset = 0

        // 横屏旋转时不绘制顶部开孔（iPhone Duo 折叠外屏和展开态不走旋转路径）
        if rotated { return }

        switch spec.cutout {
        case .none:
            break

        case let .dynamicIsland(width, height, top):
            let w = width * ptScale
            let h = height * ptScale
            let topOffset = top * ptScale
            let rect = CGRect(
                x: screenRect.midX - w / 2,
                y: screenRect.maxY - topOffset - h,
                width: w,
                height: h
            )
            topFeatureBottomInset = topOffset + h

            let layer = CAShapeLayer()
            layer.fillColor = NSColor.black.cgColor
            layer.path = NSBezierPath(roundedRect: rect, xRadius: h / 2, yRadius: h / 2).cgPath
            addFeatureLayer(layer)
            featureLayer = layer

        case let .notch(width, height):
            let w = width * ptScale
            let h = height * ptScale
            let cornerRadius = h * 0.45
            topFeatureBottomInset = h

            let layer = CAShapeLayer()
            layer.fillColor = NSColor.black.cgColor
            layer.path = createNotchPath(
                centerX: screenRect.midX,
                topY: screenRect.maxY,
                width: w,
                height: h,
                cornerRadius: cornerRadius
            )
            addFeatureLayer(layer)
            featureLayer = layer

        case let .punchHole(x, y, width, height):
            // 精确按 safearea.info 坐标定位（iPhone Duo 外屏右上角开孔 x=399.67, y=29.33, 37×37 pt）
            let w = width * ptScale
            let h = height * ptScale
            let rect = CGRect(
                x: screenRect.minX + x * ptScale,
                y: screenRect.maxY - y * ptScale - h,
                width: w,
                height: h
            )
            topFeatureBottomInset = (y + height) * ptScale

            let layer = CAShapeLayer()
            layer.fillColor = NSColor.black.cgColor
            layer.strokeColor = NSColor(white: 0.16, alpha: 1.0).cgColor
            layer.lineWidth = 0.5
            layer.path = NSBezierPath(ovalIn: rect).cgPath
            addFeatureLayer(layer)
            featureLayer = layer

        case .homeButton:
            let chinHeight = spec.borderBottom * ptScale
            let buttonSize = min(chinHeight * 0.72, screenRect.width * 0.15)
            let buttonRect = CGRect(
                x: screenRect.midX - buttonSize / 2,
                y: screenRect.minY - (chinHeight + buttonSize) / 2,
                width: buttonSize,
                height: buttonSize
            )
            addHomeButtonLayers(in: buttonRect)
        }
    }

    private func updateFoldDecoration(
        spec: AppleDeviceBezelSpec,
        deviceRect: CGRect,
        screenRect: CGRect,
        ptScale: CGFloat,
        rotated: Bool
    ) {
        foldDecorationLayer?.removeFromSuperlayer()
        foldDecorationLayer = nil

        guard !rotated else { return }

        // 1. iPhone Duo 折叠外屏：左侧物理转轴金属高光条
        if spec.hingeOnLeft {
            let hingeWidth = max(2, spec.frameThickness * ptScale * 1.1)
            let hingeLayer = CAGradientLayer()
            hingeLayer.frame = CGRect(
                x: deviceRect.minX,
                y: deviceRect.minY + 12 * ptScale,
                width: hingeWidth,
                height: max(0, deviceRect.height - 24 * ptScale)
            )
            hingeLayer.colors = [
                NSColor(white: 0.30, alpha: 0.9).cgColor,
                NSColor(white: 0.62, alpha: 0.95).cgColor,
                NSColor(white: 0.32, alpha: 0.9).cgColor,
            ]
            hingeLayer.startPoint = CGPoint(x: 0, y: 0.5)
            hingeLayer.endPoint = CGPoint(x: 1, y: 0.5)
            hingeLayer.cornerRadius = hingeWidth / 2
            addFeatureLayer(hingeLayer)
            foldDecorationLayer = hingeLayer
            return
        }

        // 2. iPhone Duo 展开内屏：极淡折痕高光（不干扰投屏内容阅读）
        if case let .open(crease) = spec.foldState {
            let creaseLayer = CAGradientLayer()
            switch crease {
            case .horizontal:
                let thickness: CGFloat = 2.0
                creaseLayer.frame = CGRect(
                    x: screenRect.minX,
                    y: screenRect.midY - thickness / 2,
                    width: screenRect.width,
                    height: thickness
                )
                creaseLayer.startPoint = CGPoint(x: 0.5, y: 0)
                creaseLayer.endPoint = CGPoint(x: 0.5, y: 1)
            case .vertical:
                let thickness: CGFloat = 2.0
                creaseLayer.frame = CGRect(
                    x: screenRect.midX - thickness / 2,
                    y: screenRect.minY,
                    width: thickness,
                    height: screenRect.height
                )
                creaseLayer.startPoint = CGPoint(x: 0, y: 0.5)
                creaseLayer.endPoint = CGPoint(x: 1, y: 0.5)
            }
            creaseLayer.colors = [
                NSColor.black.withAlphaComponent(0.0).cgColor,
                NSColor.white.withAlphaComponent(0.08).cgColor,
                NSColor.black.withAlphaComponent(0.10).cgColor,
                NSColor.black.withAlphaComponent(0.0).cgColor,
            ]
            addFeatureLayer(creaseLayer)
            foldDecorationLayer = creaseLayer
        }
    }

    private func updateAppleSideButtons(
        spec: AppleDeviceBezelSpec,
        deviceRect: CGRect,
        rotated: Bool
    ) {
        sideButtonLayers.forEach { $0.removeFromSuperlayer() }
        sideButtonLayers.removeAll()

        if rotated { return }

        let buttonColor = NSColor(red: 0.42, green: 0.42, blue: 0.44, alpha: 1.0).cgColor
        let highlightColor = NSColor(white: 0.55, alpha: 0.3).cgColor

        for button in spec.buttons {
            let buttonHeight = deviceRect.height * button.lengthRatio
            let buttonY = deviceRect.maxY - deviceRect.height * button.topRatio - buttonHeight
            let buttonWidth: CGFloat = 3.0

            let rect = if button.side == .left {
                CGRect(x: deviceRect.minX - buttonWidth, y: buttonY, width: buttonWidth, height: buttonHeight)
            } else {
                CGRect(x: deviceRect.maxX, y: buttonY, width: buttonWidth, height: buttonHeight)
            }

            let layer = CAShapeLayer()
            let cornerRadius: CGFloat = button.kind == .mute ? buttonHeight / 2 : 1.5
            layer.path = NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius).cgPath
            layer.fillColor = buttonColor
            layer.strokeColor = highlightColor
            layer.lineWidth = 0.5
            self.layer?.addSublayer(layer)
            sideButtonLayers.append(layer)
        }
    }

    // MARK: - 通用设备渲染（Android 等非 Apple 机型）

    private func updateGenericLayers() {
        foldDecorationLayer?.removeFromSuperlayer()
        foldDecorationLayer = nil
        metalFrameLayer.mask = nil
        screenBezelLayer.mask = nil
        screenContentView.layer?.mask = nil

        let containerAspect = bounds.width / bounds.height
        let metalFrameRatio = deviceModel.metalFrameWidthRatio
        let screenBezelRatio = deviceModel.screenBezelWidthRatio
        let totalBezelRatio = metalFrameRatio + screenBezelRatio

        let hasHomeButton: Bool = if case .homeButton = deviceModel.topFeature { true } else { false }
        let extraBezelRatio: CGFloat = (hasHomeButton && !isLandscape) ? 0.10 : 0

        let r = screenAspectRatio
        let b = totalBezelRatio
        let e = extraBezelRatio
        let deviceAspect = isLandscape
            ? r * (1 - 2 * b) + 2 * b
            : r / ((1 - 2 * b) + 2 * r * (b + e))

        let deviceWidth: CGFloat
        let deviceHeight: CGFloat
        if deviceAspect < containerAspect {
            deviceHeight = bounds.height
            deviceWidth = deviceHeight * deviceAspect
        } else {
            deviceWidth = bounds.width
            deviceHeight = deviceWidth / deviceAspect
        }

        let deviceRect = CGRect(
            x: (bounds.width - deviceWidth) / 2,
            y: (bounds.height - deviceHeight) / 2,
            width: deviceWidth,
            height: deviceHeight
        )
        aspectRatio = deviceAspect

        let physicalShortSide = min(deviceWidth, deviceHeight)
        let metalFrameWidth = physicalShortSide * metalFrameRatio
        let screenBezelWidth = physicalShortSide * screenBezelRatio

        var metalInnerRect = deviceRect.insetBy(dx: metalFrameWidth, dy: metalFrameWidth)
        var screenRect = metalInnerRect.insetBy(dx: screenBezelWidth, dy: screenBezelWidth)

        if case .homeButton = deviceModel.topFeature {
            let extraBezel = physicalShortSide * extraBezelRatio
            metalInnerRect = CGRect(
                x: metalInnerRect.minX,
                y: metalInnerRect.minY + extraBezel * 0.4,
                width: metalInnerRect.width,
                height: metalInnerRect.height - extraBezel * 0.8
            )
            screenRect = CGRect(
                x: screenRect.minX,
                y: screenRect.minY + extraBezel,
                width: screenRect.width,
                height: screenRect.height - extraBezel * 2
            )
        }

        let scale = window?.backingScaleFactor ?? 2.0
        screenRect = CGRect(
            x: round(screenRect.minX * scale) / scale,
            y: round(screenRect.minY * scale) / scale,
            width: round(screenRect.width * scale) / scale,
            height: round(screenRect.height * scale) / scale
        )

        let configuredMetalOuterCornerRadius = physicalShortSide * deviceModel.bezelCornerRadiusRatio
        let screenRadius = screenRect.width * deviceModel.screenCornerRadiusRatio
        let minimumMetalOuterCornerRadius = screenRadius + screenBezelWidth + metalFrameWidth
        let metalOuterCornerRadius = max(configuredMetalOuterCornerRadius, minimumMetalOuterCornerRadius)
        let screenBezelOuterCornerRadius = max(0, metalOuterCornerRadius - metalFrameWidth)

        metalFrameLayer.frame = deviceRect
        metalFrameLayer.cornerRadius = metalOuterCornerRadius
        metalFrameLayer.backgroundColor = NSColor(red: 0.15, green: 0.40, blue: 0.28, alpha: 1.0).cgColor

        let screenBezelFrame = CGRect(
            x: metalFrameWidth,
            y: metalFrameWidth + (hasHomeButton ? physicalShortSide * extraBezelRatio * 0.4 : 0),
            width: metalInnerRect.width,
            height: metalInnerRect.height
        )
        screenBezelLayer.frame = screenBezelFrame
        screenBezelLayer.cornerRadius = screenBezelOuterCornerRadius
        screenBezelLayer.backgroundColor = NSColor(red: 0.02, green: 0.02, blue: 0.02, alpha: 1.0).cgColor

        screenContentView.frame = screenRect
        screenContentView.layer?.cornerRadius = screenRadius
        currentScreenCornerRadius = screenRadius

        featureOverlayView.frame = bounds

        updateGenericTopFeature(screenRect: screenRect, deviceWidth: physicalShortSide)
        updateGenericSideButtons(deviceRect: deviceRect, deviceHeight: deviceHeight)
    }

    private func updateLayersAndSubviews() {
        updateLayers()
        for subview in screenContentView.subviews {
            subview.frame = screenContentView.bounds
        }
    }

    private func addFeatureLayer(_ layer: CALayer) {
        featureOverlayView.layer?.addSublayer(layer)
    }

    private func clearFeatureLayers() {
        featureLayer?.removeFromSuperlayer()
        featureLayer = nil
        homeButtonLayer?.removeFromSuperlayer()
        homeButtonLayer = nil
        homeButtonInnerLayer?.removeFromSuperlayer()
        homeButtonInnerLayer = nil
    }

    private func addHomeButtonLayers(in buttonRect: CGRect) {
        let outerLayer = CAShapeLayer()
        outerLayer.fillColor = NSColor(white: 0.06, alpha: 1.0).cgColor
        outerLayer.strokeColor = NSColor(white: 0.22, alpha: 1.0).cgColor
        outerLayer.lineWidth = 1.0
        outerLayer.path = NSBezierPath(ovalIn: buttonRect).cgPath

        let innerSize = buttonRect.width * 0.35
        let innerRect = CGRect(
            x: buttonRect.midX - innerSize / 2,
            y: buttonRect.midY - innerSize / 2,
            width: innerSize,
            height: innerSize
        )
        let innerLayer = CAShapeLayer()
        innerLayer.fillColor = nil
        innerLayer.strokeColor = NSColor(white: 0.25, alpha: 1.0).cgColor
        innerLayer.lineWidth = 1.0
        innerLayer.path = NSBezierPath(
            roundedRect: innerRect,
            xRadius: innerSize * 0.2,
            yRadius: innerSize * 0.2
        ).cgPath

        layer?.addSublayer(outerLayer)
        layer?.addSublayer(innerLayer)
        homeButtonLayer = outerLayer
        homeButtonInnerLayer = innerLayer
    }

    private func updateGenericTopFeature(screenRect: CGRect, deviceWidth: CGFloat) {
        clearFeatureLayers()
        topFeatureBottomInset = 0

        if isLandscape { return }

        switch deviceModel.topFeature {
        case .none:
            break

        case let .dynamicIsland(widthRatio, heightRatio):
            let islandWidth = screenRect.width * widthRatio
            let islandHeight = screenRect.width * heightRatio
            let islandTopMargin = screenRect.width * 0.035
            let islandRect = CGRect(
                x: screenRect.midX - islandWidth / 2,
                y: screenRect.maxY - islandHeight - islandTopMargin,
                width: islandWidth,
                height: islandHeight
            )
            topFeatureBottomInset = islandTopMargin + islandHeight

            let layer = CAShapeLayer()
            layer.fillColor = NSColor.black.cgColor
            layer.path = NSBezierPath(roundedRect: islandRect, xRadius: islandHeight / 2, yRadius: islandHeight / 2).cgPath
            addFeatureLayer(layer)
            featureLayer = layer

        case let .notch(widthRatio, heightRatio):
            let notchWidth = screenRect.width * widthRatio
            let notchHeight = screenRect.width * heightRatio
            topFeatureBottomInset = notchHeight

            let layer = CAShapeLayer()
            layer.fillColor = NSColor.black.cgColor
            layer.path = createNotchPath(
                centerX: screenRect.midX,
                topY: screenRect.maxY,
                width: notchWidth,
                height: notchHeight,
                cornerRadius: notchHeight * 0.45
            )
            addFeatureLayer(layer)
            featureLayer = layer

        case let .punchHole(position, sizeRatio):
            let holeSize = screenRect.width * sizeRatio
            let margin = screenRect.width * 0.045
            topFeatureBottomInset = margin + holeSize

            let holeX: CGFloat = switch position {
            case .center:
                screenRect.midX - holeSize / 2
            case .topLeft:
                screenRect.minX + margin
            case .topRight:
                screenRect.maxX - margin - holeSize
            }

            let holeRect = CGRect(
                x: holeX,
                y: screenRect.maxY - margin - holeSize,
                width: holeSize,
                height: holeSize
            )

            let layer = CAShapeLayer()
            layer.fillColor = NSColor.black.cgColor
            layer.strokeColor = NSColor(white: 0.15, alpha: 1.0).cgColor
            layer.lineWidth = 0.5
            layer.path = NSBezierPath(ovalIn: holeRect).cgPath
            addFeatureLayer(layer)
            featureLayer = layer

        case .homeButton:
            let buttonSize = deviceWidth * 0.14
            let buttonY = screenContentView.frame.minY - (deviceWidth * 0.10 + buttonSize) / 2 - buttonSize * 0.15
            let buttonRect = CGRect(
                x: screenContentView.frame.midX - buttonSize / 2,
                y: buttonY,
                width: buttonSize,
                height: buttonSize
            )
            addHomeButtonLayers(in: buttonRect)
        }
    }

    private func createNotchPath(
        centerX: CGFloat,
        topY: CGFloat,
        width: CGFloat,
        height: CGFloat,
        cornerRadius: CGFloat
    ) -> CGPath {
        let path = CGMutablePath()
        let leftX = centerX - width / 2
        let rightX = centerX + width / 2
        let bottomY = topY - height

        path.move(to: CGPoint(x: leftX - cornerRadius, y: topY))
        path.addQuadCurve(to: CGPoint(x: leftX, y: topY - cornerRadius * 0.5), control: CGPoint(x: leftX, y: topY))
        path.addLine(to: CGPoint(x: leftX, y: bottomY + cornerRadius))
        path.addQuadCurve(to: CGPoint(x: leftX + cornerRadius, y: bottomY), control: CGPoint(x: leftX, y: bottomY))
        path.addLine(to: CGPoint(x: rightX - cornerRadius, y: bottomY))
        path.addQuadCurve(to: CGPoint(x: rightX, y: bottomY + cornerRadius), control: CGPoint(x: rightX, y: bottomY))
        path.addLine(to: CGPoint(x: rightX, y: topY - cornerRadius * 0.5))
        path.addQuadCurve(to: CGPoint(x: rightX + cornerRadius, y: topY), control: CGPoint(x: rightX, y: topY))
        path.closeSubpath()

        return path
    }

    private func updateGenericSideButtons(deviceRect: CGRect, deviceHeight: CGFloat) {
        sideButtonLayers.forEach { $0.removeFromSuperlayer() }
        sideButtonLayers.removeAll()

        if isLandscape { return }

        let buttons = deviceModel.sideButtons
        for spec in buttons.left {
            let buttonLayer = createGenericButtonLayer(spec: spec, deviceRect: deviceRect, deviceHeight: deviceHeight, isLeft: true)
            layer?.addSublayer(buttonLayer)
            sideButtonLayers.append(buttonLayer)
        }
        for spec in buttons.right {
            let buttonLayer = createGenericButtonLayer(spec: spec, deviceRect: deviceRect, deviceHeight: deviceHeight, isLeft: false)
            layer?.addSublayer(buttonLayer)
            sideButtonLayers.append(buttonLayer)
        }
    }

    private func createGenericButtonLayer(
        spec: DeviceModel.SideButtons.ButtonSpec,
        deviceRect: CGRect,
        deviceHeight: CGFloat,
        isLeft: Bool
    ) -> CALayer {
        let buttonHeight = deviceHeight * spec.heightRatio
        let buttonY = deviceRect.maxY - deviceHeight * spec.topRatio - buttonHeight

        let buttonRect = if isLeft {
            CGRect(x: deviceRect.minX - spec.width, y: buttonY, width: spec.width, height: buttonHeight)
        } else {
            CGRect(x: deviceRect.maxX, y: buttonY, width: spec.width, height: buttonHeight)
        }

        let layer = CAShapeLayer()
        let cornerRadius: CGFloat = spec.type == .silentSwitch ? buttonHeight / 2 : 1.5
        layer.path = NSBezierPath(roundedRect: buttonRect, xRadius: cornerRadius, yRadius: cornerRadius).cgPath
        layer.fillColor = NSColor(red: 0.12, green: 0.35, blue: 0.24, alpha: 1.0).cgColor
        layer.strokeColor = NSColor(red: 0.20, green: 0.45, blue: 0.32, alpha: 0.3).cgColor
        layer.lineWidth = 0.5
        return layer
    }

    // MARK: - 屏幕区域

    private var currentScreenCornerRadius: CGFloat = 0

    var screenFrame: CGRect {
        screenContentView.frame
    }

    /// 屏幕圆角半径（用于 Metal 渲染遮罩）
    var screenCornerRadius: CGFloat {
        currentScreenCornerRadius
    }
}

// MARK: - 顶部特征覆盖视图

private final class FeatureOverlayView: NSView {
    override func hitTest(_: NSPoint) -> NSView? {
        nil
    }
}

// MARK: - NSBezierPath CGPath 扩展

extension NSBezierPath {
    var cgPath: CGPath {
        let path = CGMutablePath()
        var points = [CGPoint](repeating: .zero, count: 3)

        for i in 0 ..< elementCount {
            let type = element(at: i, associatedPoints: &points)
            switch type {
            case .moveTo:
                path.move(to: points[0])
            case .lineTo:
                path.addLine(to: points[0])
            case .curveTo:
                path.addCurve(to: points[2], control1: points[0], control2: points[1])
            case .closePath:
                path.closeSubpath()
            case .cubicCurveTo:
                path.addCurve(to: points[2], control1: points[0], control2: points[1])
            case .quadraticCurveTo:
                path.addQuadCurve(to: points[1], control: points[0])
            @unknown default:
                break
            }
        }

        return path
    }
}
