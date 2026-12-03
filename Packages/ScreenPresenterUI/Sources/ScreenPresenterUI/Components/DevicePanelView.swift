//
//  DevicePanelView.swift
//  ScreenPresenter
//
//  Created by Sun on 2025/12/23.
//
//  设备面板视图
//  包含设备边框和状态信息的完整设备展示
//  设备类型通过边框外观区分，不显示设备图标
//

import AppKit
import ScreenPresenterCore

// MARK: - 带内边距的按钮

/// 支持内边距的自定义按钮
final class PaddedButton: NSButton {
    private let horizontalPadding: CGFloat
    private let verticalPadding: CGFloat

    init(horizontalPadding: CGFloat = 12, verticalPadding: CGFloat = 6) {
        self.horizontalPadding = horizontalPadding
        self.verticalPadding = verticalPadding
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var intrinsicContentSize: NSSize {
        let baseSize = super.intrinsicContentSize
        return NSSize(
            width: baseSize.width + horizontalPadding * 2,
            height: baseSize.height + verticalPadding * 2
        )
    }
}

// MARK: - 设备面板视图

final class DevicePanelView: NSView {
    // MARK: - UI 组件

    /// 设备边框视图
    private let bezelView = DeviceBezelView()

    /// Metal 渲染视图（显示设备画面，嵌入到 screenContentView 中）
    private(set) var renderView = SingleDeviceRenderView()

    /// 状态视图（显示在边框屏幕区域内）
    private let statusView = DeviceStatusView()

    // MARK: - 回调

    private var onStartAction: (() -> Void)?
    private var onStopAction: (() -> Void)?
    private var onInstallAction: (() -> Void)?
    private var onRefreshAction: ((@escaping () -> Void) -> Void)?

    /// 当前设备状态提示（用于 Toast 显示）
    private var currentUserPrompt: String?

    // MARK: - 状态

    private enum PanelState {
        case loading
        case disconnected
        case connected
        case capturing
        case toolchainMissing
    }

    private var currentState: PanelState = .loading
    private var currentPlatform: DevicePlatform = .ios

    // MARK: - Bezel 可见性

    /// 是否显示设备边框
    private(set) var showBezel: Bool = true

    // MARK: - 初始化

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupUI()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupUI()
    }

    // MARK: - UI 设置

    private func setupUI() {
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        setupBezelView()
        setupStatusContent()
    }

    private func setupBezelView() {
        addSubview(bezelView)
        bezelView.screenContentView.addSubview(renderView)
    }

    private func setupStatusContent() {
        bezelView.screenContentView.addSubview(statusView)

        statusView.onActionTapped = { [weak self] in
            self?.startActionLoading()
            self?.onStartAction?()
        }

        statusView.onRefreshTapped = { [weak self] completion in
            self?.onRefreshAction?(completion)
        }

        statusView.onStatusTapped = { [weak self] in
            guard let self, let prompt = currentUserPrompt, !prompt.isEmpty else { return }
            ToastView.warning(prompt, in: window)
        }
    }

    // MARK: - 公开方法

    /// 显示断开状态
    func showDisconnected(platform: DevicePlatform, connectionGuide: String) {
        currentState = .disconnected
        currentPlatform = platform
        currentCaptureResolution = .zero
        currentUserPrompt = nil

        configureBezel(for: platform, deviceName: nil)

        renderView.isHidden = true
        statusView.isHidden = false

        let title = platform == .ios ? L10n.overlayUI.waitingForIPhone : L10n.overlayUI.waitingForAndroid
        statusView.showDisconnected(title: title, subtitle: connectionGuide)
    }

    /// 显示已连接状态
    func showConnected(
        device: IOSDevice,
        onStart: @escaping () -> Void,
        onRefresh: ((@escaping () -> Void) -> Void)? = nil
    ) {
        showConnected(
            deviceName: device.displayName,
            platform: .ios,
            modelName: device.displayModelName,
            systemVersion: device.productVersion,
            buildVersion: device.buildVersion,
            userPrompt: device.userPrompt,
            deviceState: device.state,
            iosDevice: device,
            onStart: onStart,
            onRefresh: onRefresh
        )
    }

    /// 显示已连接状态（通用方式）
    func showConnected(
        deviceName: String,
        platform: DevicePlatform,
        modelName: String? = nil,
        systemVersion: String? = nil,
        buildVersion: String? = nil,
        sdkVersion: String? = nil,
        userPrompt: String? = nil,
        deviceState: IOSDevice.State? = nil,
        iosDevice: IOSDevice? = nil,
        androidDevice: AndroidDevice? = nil,
        onStart: @escaping () -> Void,
        onRefresh: ((@escaping () -> Void) -> Void)? = nil
    ) {
        let wasCapturing = currentState == .capturing

        currentState = .connected
        currentPlatform = platform
        onStartAction = onStart
        onRefreshAction = onRefresh
        currentUserPrompt = userPrompt

        if !wasCapturing {
            if let device = iosDevice {
                configureBezel(for: device)
            } else if let device = androidDevice {
                configureBezel(for: device)
            } else {
                configureBezel(for: platform, deviceName: deviceName)
            }
        }

        renderView.isHidden = true
        statusView.isHidden = false

        let statusColor: NSColor
        let hasWarning: Bool
        if userPrompt != nil {
            statusColor = if let state = deviceState {
                IOSDeviceStateMapper.statusColor(for: state)
            } else {
                .systemOrange
            }
            hasWarning = true
        } else {
            statusColor = .systemGreen
            hasWarning = false
        }

        let detailInfo = buildDeviceDetailInfo(
            platform: platform,
            modelName: modelName,
            systemVersion: systemVersion,
            buildVersion: buildVersion,
            sdkVersion: sdkVersion
        )

        statusView.showConnected(
            deviceName: deviceName,
            statusText: userPrompt ?? L10n.overlayUI.deviceDetected,
            statusColor: statusColor,
            hasWarning: hasWarning,
            subtitle: detailInfo,
            showRefresh: onRefresh != nil
        )
    }

    private func buildDeviceDetailInfo(
        platform: DevicePlatform,
        modelName: String?,
        systemVersion: String?,
        buildVersion: String?,
        sdkVersion _: String? = nil
    ) -> String {
        var parts: [String] = []

        if let model = modelName, !model.isEmpty {
            parts.append(model)
        }

        if let version = systemVersion, !version.isEmpty {
            if platform == .ios {
                if let build = buildVersion, !build.isEmpty {
                    parts.append("iOS \(version) (\(build))")
                } else {
                    parts.append("iOS \(version)")
                }
            } else {
                parts.append(version)
            }
        }

        if parts.isEmpty {
            return platform == .ios
                ? L10n.overlayUI.captureIOSHint
                : L10n.overlayUI.captureAndroidHint
        }

        return parts.joined(separator: " · ")
    }

    /// 显示 iOS 设备捕获中状态
    func showCapturing(
        device _: IOSDevice,
        fps _: Double,
        resolution: CGSize,
        onStop: @escaping () -> Void
    ) {
        let wasCapturing = currentState == .capturing && currentPlatform == .ios

        stopActionLoading()

        currentState = .capturing
        currentPlatform = .ios
        onStopAction = onStop

        let resolutionValid = resolution.width > 0 && resolution.height > 0
        let resolutionChanged = abs(resolution.width - currentCaptureResolution.width) > 1 ||
            abs(resolution.height - currentCaptureResolution.height) > 1

        if resolutionValid, !wasCapturing || resolutionChanged {
            bezelView.updateResolution(resolution)
            currentCaptureResolution = resolution
        }

        if wasCapturing {
            return
        }

        renderView.isHidden = false
        statusView.isHidden = true
    }

    /// 显示捕获中状态（通用方式）
    func showCapturing(
        deviceName _: String,
        modelName _: String?,
        systemVersion _: String? = nil,
        sdkVersion _: String? = nil,
        platform: DevicePlatform,
        fps _: Double,
        resolution: CGSize,
        androidDevice _: AndroidDevice? = nil,
        onStop: @escaping () -> Void
    ) {
        let wasCapturing = currentState == .capturing && currentPlatform == platform

        stopActionLoading()

        currentState = .capturing
        currentPlatform = platform
        onStopAction = onStop

        let resolutionValid = resolution.width > 0 && resolution.height > 0
        let resolutionChanged = abs(resolution.width - currentCaptureResolution.width) > 1 ||
            abs(resolution.height - currentCaptureResolution.height) > 1

        if resolutionValid, !wasCapturing || resolutionChanged {
            bezelView.updateResolution(resolution)
            currentCaptureResolution = resolution
        }

        if wasCapturing {
            return
        }

        renderView.isHidden = false
        statusView.isHidden = true
    }

    /// 显示加载状态
    func showLoading(platform: DevicePlatform) {
        currentState = .loading
        currentPlatform = platform
        currentCaptureResolution = .zero
        currentUserPrompt = nil

        configureBezel(for: platform, deviceName: nil)

        renderView.isHidden = true
        statusView.isHidden = false

        statusView.showLoading(title: L10n.common.loading)
    }

    /// 显示工具链缺失状态
    func showToolchainMissing(toolName: String, onInstall: @escaping () -> Void) {
        currentState = .toolchainMissing
        currentCaptureResolution = .zero
        onInstallAction = onInstall
        onStartAction = onInstall
        currentUserPrompt = nil

        configureBezel(for: .android, deviceName: nil)

        renderView.isHidden = true
        statusView.isHidden = false

        statusView.showToolchainMissing(
            toolName: toolName,
            hint: L10n.toolchain.installScrcpyHint
        )
    }

    // MARK: - 按钮控制

    func setActionButtonEnabled(_ enabled: Bool) {
        statusView.setActionButtonEnabled(enabled)
    }

    func updateFPS(_: Double) {}

    /// 更新捕获分辨率（在捕获过程中分辨率变化时调用）
    func updateCaptureResolution(_ resolution: CGSize) {
        guard currentState == .capturing else { return }

        let resolutionChanged = abs(resolution.width - currentCaptureResolution.width) > 1 ||
            abs(resolution.height - currentCaptureResolution.height) > 1
        guard resolutionChanged else { return }

        currentCaptureResolution = resolution

        if resolution.width > 0, resolution.height > 0 {
            bezelView.updateResolution(resolution)
        }

        needsLayout = true
    }

    /// 获取边框屏幕区域的位置
    var screenFrame: CGRect {
        if showBezel {
            let bezelScreenFrame = bezelView.screenFrame
            return bezelView.convert(bezelScreenFrame, to: self)
        } else {
            return bounds
        }
    }

    /// 获取设备的宽高比（宽度/高度）
    var deviceAspectRatio: CGFloat {
        if showBezel {
            let ratio = bezelView.aspectRatio
            return ratio > 0.1 ? ratio : 0.46
        } else {
            let ratio = bezelView.screenAspectRatio
            return ratio > 0.1 ? ratio : 0.46
        }
    }

    /// 获取屏幕圆角半径
    var screenCornerRadius: CGFloat {
        showBezel ? bezelView.screenCornerRadius : 0
    }

    /// 获取顶部特征（刘海/灵动岛/摄像头开孔）的底部距离
    var topFeatureBottomInset: CGFloat {
        showBezel ? bezelView.topFeatureBottomInset : 0
    }

    /// 设置 bezel 可见性
    func setBezelVisible(_ visible: Bool) {
        guard showBezel != visible else { return }
        showBezel = visible
        updateBezelVisibility()
    }

    private func updateBezelVisibility() {
        if showBezel {
            bezelView.isHidden = false

            renderView.removeFromSuperview()
            bezelView.screenContentView.addSubview(renderView)

            statusView.removeFromSuperview()
            bezelView.screenContentView.addSubview(statusView)
        } else {
            bezelView.isHidden = true

            renderView.removeFromSuperview()
            addSubview(renderView)

            statusView.removeFromSuperview()
            addSubview(statusView)
        }

        needsLayout = true
        layoutSubtreeIfNeeded()
    }

    private func updateContentFrames() {
        let containerView: NSView = showBezel ? bezelView.screenContentView : self
        let targetFrame = containerView.bounds
        renderView.frame = targetFrame
        statusView.frame = targetFrame
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bezelView.frame = bounds
        bezelView.layoutSubtreeIfNeeded()
        updateContentFrames()
        CATransaction.commit()
    }

    // MARK: - 私有方法

    private var currentDeviceName: String?
    private var currentCaptureResolution: CGSize = .zero

    private func configureBezel(for platform: DevicePlatform, deviceName: String? = nil, aspectRatio: CGSize? = nil) {
        currentDeviceName = deviceName
        if let size = aspectRatio, size.width > 0, size.height > 0 {
            bezelView.configure(deviceName: deviceName, platform: platform, aspectRatio: size.width / size.height)
        } else {
            bezelView.configure(deviceName: deviceName, platform: platform)
        }
    }

    private func configureBezel(for device: IOSDevice, aspectRatio: CGSize? = nil) {
        currentDeviceName = device.displayName
        if let size = aspectRatio, size.width > 0, size.height > 0 {
            bezelView.configure(device: device, aspectRatio: size.width / size.height)
        } else {
            bezelView.configure(device: device)
        }
    }

    private func configureBezel(for device: AndroidDevice, aspectRatio: CGSize? = nil) {
        currentDeviceName = device.displayName
        if let size = aspectRatio, size.width > 0, size.height > 0 {
            bezelView.configure(device: device, aspectRatio: size.width / size.height)
        } else {
            bezelView.configure(device: device)
        }
    }

    // MARK: - 操作按钮状态控制

    func startActionLoading() {
        statusView.startActionLoading()
    }

    func stopActionLoading() {
        statusView.stopActionLoading()
    }

    // MARK: - 语言变更

    func updateLocalizedTexts() {
        statusView.updateLocalizedTexts()

        switch currentState {
        case .loading:
            statusView.showLoading(title: L10n.common.loading)

        case .disconnected:
            let title = currentPlatform == .ios
                ? L10n.overlayUI.waitingForIPhone
                : L10n.overlayUI.waitingForAndroid
            let subtitle = currentPlatform == .ios
                ? L10n.overlayUI.connectIOS
                : L10n.overlayUI.connectAndroid
            statusView.showDisconnected(title: title, subtitle: subtitle)

        case .connected, .capturing:
            break

        case .toolchainMissing:
            statusView.showToolchainMissing(
                toolName: "scrcpy",
                hint: L10n.toolchain.installScrcpyHint
            )
        }
    }
}
