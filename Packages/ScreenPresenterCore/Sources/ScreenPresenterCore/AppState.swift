//
//  AppState.swift
//  ScreenPresenter
//
//  Created by Sun on 2025/12/22.
//
//  全局应用状态
//  管理设备、捕获和渲染状态
//

import AppKit
import AVFoundation
import Combine
import CoreMedia
import Foundation

// MARK: - 全局应用状态

@MainActor
public final class AppState {
    // MARK: - 单例

    public static let shared = AppState()

    // MARK: - 状态

    /// 工具链管理器
    public private(set) var toolchainManager = ToolchainManager()

    /// iOS 设备提供者
    public private(set) var iosDeviceProvider = IOSDeviceProvider()

    /// Android 设备提供者
    public private(set) var androidDeviceProvider: AndroidDeviceProvider

    /// iOS 设备源
    public private(set) var iosDeviceSource: IOSDeviceSource?

    /// Android 设备源
    public private(set) var androidDeviceSource: ScrcpyDeviceSource?

    /// 录制服务
    public private(set) lazy var recordingService = RecordingService { [weak self] in
        self?.currentRecordingFrameSnapshots() ?? []
    }

    /// 是否正在初始化
    public private(set) var isInitializing = true

    // MARK: - 发布者

    public let stateChangedPublisher = PassthroughSubject<Void, Never>()

    // MARK: - 私有属性

    private var deviceObservationTask: Task<Void, Never>?
    private var cancellables = Set<AnyCancellable>()
    /// 已尝试自动捕获的设备标识（断开或切换设备后重置，避免手动停止或失败后反复拉起）
    private var autoCaptureAttemptedIOSDeviceID: String?
    private var autoCaptureAttemptedAndroidSerial: String?
    private var isAutoStartingIOS = false
    private var isAutoStartingAndroid = false

    // MARK: - 初始化

    private init() {
        androidDeviceProvider = AndroidDeviceProvider(toolchainManager: toolchainManager)
        setupDeviceProvidersObservation()
    }

    /// 监听设备提供者的变化
    private func setupDeviceProvidersObservation() {
        // 监听 iOS 设备列表变化（包括状态变化）
        iosDeviceProvider.$devices
            .dropFirst() // 跳过初始值
            .sink { [weak self] _ in
                self?.stateChangedPublisher.send()
            }
            .store(in: &cancellables)

        // 监听 Android 设备列表变化
        androidDeviceProvider.$devices
            .dropFirst()
            .sink { [weak self] _ in
                self?.stateChangedPublisher.send()
            }
            .store(in: &cancellables)
    }

    // MARK: - 公开方法

    /// 初始化应用
    public func initialize() async {
        AppLogger.app.info("开始初始化应用")

        // 初始化工具链
        await toolchainManager.setup()

        // 开始监控设备
        iosDeviceProvider.startMonitoring()
        androidDeviceProvider.startMonitoring()

        // 启动设备观察
        startDeviceObservation()

        isInitializing = false
        stateChangedPublisher.send()

        AppLogger.app.info("应用初始化完成")
    }

    /// 清理资源
    public func cleanup() async {
        AppLogger.app.info("开始清理资源")

        deviceObservationTask?.cancel()
        _ = await recordingService.stopRecording()

        // 断开所有设备
        if let source = iosDeviceSource {
            await source.stopCapture()
            await source.disconnect()
        }

        if let source = androidDeviceSource {
            await source.stopCapture()
            await source.disconnect()
        }

        // 停止监控
        iosDeviceProvider.stopMonitoring()
        androidDeviceProvider.stopMonitoring()

        AppLogger.app.info("资源清理完成")
    }

    /// 刷新设备
    public func refreshDevices() async {
        iosDeviceProvider.refreshDevices()
        await androidDeviceProvider.refreshDevices()
        stateChangedPublisher.send()
    }

    // MARK: - iOS 设备控制

    /// 启动 iOS 捕获
    public func startIOSCapture() async throws {
        if let avUniqueID = currentIOSDevice?.avUniqueID {
            autoCaptureAttemptedIOSDeviceID = avUniqueID
        }

        guard let source = iosDeviceSource else {
            if let device = iosDeviceProvider.devices.first {
                let newSource = IOSDeviceSource(device: device)
                iosDeviceSource = newSource
                try await newSource.connect()
                try await newSource.startCapture()
                stateChangedPublisher.send()
            } else {
                throw DeviceSourceError.connectionFailed(L10n.error.noDevice(L10n.platform.ios))
            }
            return
        }

        if source.state == .idle || source.state == .disconnected {
            try await source.connect()
        }

        try await source.startCapture()
        stateChangedPublisher.send()
    }

    /// 停止 iOS 捕获
    public func stopIOSCapture() async {
        guard let source = iosDeviceSource else { return }
        await source.stopCapture()
        stateChangedPublisher.send()
    }

    // MARK: - Android 设备控制

    /// 启动 Android 捕获
    public func startAndroidCapture() async throws {
        if let serial = currentAndroidDevice?.serial {
            autoCaptureAttemptedAndroidSerial = serial
        }

        guard let source = androidDeviceSource else {
            if let device = androidDeviceProvider.devices.first {
                let newSource = ScrcpyDeviceSource(
                    device: device,
                    toolchainManager: toolchainManager
                )
                androidDeviceSource = newSource
                try await newSource.connect()
                try await newSource.startCapture()
                stateChangedPublisher.send()
            } else {
                throw DeviceSourceError.connectionFailed(L10n.error.noDevice(L10n.platform.android))
            }
            return
        }

        if source.state == .idle || source.state == .disconnected {
            try await source.connect()
        }

        try await source.startCapture()
        stateChangedPublisher.send()
    }

    /// 停止 Android 捕获
    public func stopAndroidCapture() async {
        guard let source = androidDeviceSource else { return }
        await source.stopCapture()
        stateChangedPublisher.send()
    }

    // MARK: - 私有方法

    /// 启动设备观察
    private func startDeviceObservation() {
        deviceObservationTask?.cancel()
        deviceObservationTask = Task { [weak self] in
            guard let self else { return }

            while !Task.isCancelled {
                await checkAndUpdateDeviceSources()
                try? await Task.sleep(nanoseconds: 1_000_000_000) // 1秒
            }
        }
    }

    /// 检查并更新设备源
    private func checkAndUpdateDeviceSources() async {
        // 处理 iOS 设备变化
        await handleIOSDeviceChange()

        // 处理 Android 设备变化
        await handleAndroidDeviceChange()
    }

    /// 处理 iOS 设备变化
    private func handleIOSDeviceChange() async {
        let currentDevice = iosDeviceProvider.devices.first

        if let device = currentDevice {
            // 设备已连接
            // 使用 avUniqueID 比较设备（保持不变），而不是 id（可能从 avUniqueID 变成真实 UDID）
            // 这样当设备信息被 enriched() 增强时，不会错误地停止正在运行的捕获
            if iosDeviceSource == nil || iosDeviceSource?.iosDevice.avUniqueID != device.avUniqueID {
                // 断开旧设备
                if let oldSource = iosDeviceSource {
                    await oldSource.stopCapture()
                    await oldSource.disconnect()
                }
                autoCaptureAttemptedIOSDeviceID = nil

                // 创建新设备源
                let source = IOSDeviceSource(device: device)
                iosDeviceSource = source

                // 使用增强的设备信息记录日志
                var logMessage = "iOS 设备已连接: \(device.displayName)"
                if let modelName = device.displayModelName {
                    logMessage += " (\(modelName))"
                }
                AppLogger.device.info("\(logMessage)")

                // 如果有用户提示，单独记录
                if let prompt = device.userPrompt {
                    AppLogger.device.warning("iOS 设备状态: \(prompt)")
                }

                stateChangedPublisher.send()
            }

            triggerAutoCaptureForIOSIfNeeded(device: device)
        } else {
            // 设备已断开
            autoCaptureAttemptedIOSDeviceID = nil
            if let source = iosDeviceSource {
                await source.stopCapture()
                await source.disconnect()
                iosDeviceSource = nil

                AppLogger.device.info("iOS 设备已断开")
                stateChangedPublisher.send()
            }
        }
    }

    /// 处理 Android 设备变化
    private func handleAndroidDeviceChange() async {
        let currentDevice = androidDeviceProvider.devices.first

        if let device = currentDevice {
            // 设备已连接
            if androidDeviceSource == nil || androidDeviceSource?.deviceInfo?.id != device.serial {
                // 断开旧设备
                if let oldSource = androidDeviceSource {
                    await oldSource.stopCapture()
                    await oldSource.disconnect()
                }
                autoCaptureAttemptedAndroidSerial = nil

                // 创建新设备源
                let source = ScrcpyDeviceSource(
                    device: device,
                    toolchainManager: toolchainManager
                )
                androidDeviceSource = source

                AppLogger.device.info("Android 设备已连接: \(device.displayName)")
                stateChangedPublisher.send()
            }

            triggerAutoCaptureForAndroidIfNeeded(device: device)
        } else {
            // 设备已断开
            autoCaptureAttemptedAndroidSerial = nil
            if let source = androidDeviceSource {
                await source.stopCapture()
                await source.disconnect()
                androidDeviceSource = nil

                AppLogger.device.info("Android 设备已断开")
                stateChangedPublisher.send()
            }
        }
    }

    /// 自动捕获开启且 iOS 设备就绪时，自动开始投屏（同一连接周期内仅尝试一次）
    private func triggerAutoCaptureForIOSIfNeeded(device: IOSDevice) {
        guard
            UserPreferences.shared.autoStartCapture,
            device.isReadyForCapture,
            !iosCapturing,
            !isAutoStartingIOS,
            iosDeviceSource?.state != .connecting,
            autoCaptureAttemptedIOSDeviceID != device.avUniqueID
        else {
            return
        }

        autoCaptureAttemptedIOSDeviceID = device.avUniqueID
        isAutoStartingIOS = true
        AppLogger.capture.info("iOS 设备已就绪，自动开始投屏: \(device.displayName)")

        Task { [weak self] in
            guard let self else { return }
            defer { self.isAutoStartingIOS = false }
            do {
                try await self.startIOSCapture()
            } catch {
                AppLogger.capture.warning("iOS 自动投屏失败: \(error.localizedDescription)")
            }
        }
    }

    /// 自动捕获开启且 Android 设备已授权就绪时，自动开始投屏（同一连接周期内仅尝试一次）
    private func triggerAutoCaptureForAndroidIfNeeded(device: AndroidDevice) {
        guard
            UserPreferences.shared.autoStartCapture,
            device.state == .device,
            toolchainManager.scrcpyServerPath != nil,
            !androidCapturing,
            !isAutoStartingAndroid,
            androidDeviceSource?.state != .connecting,
            autoCaptureAttemptedAndroidSerial != device.serial
        else {
            return
        }

        autoCaptureAttemptedAndroidSerial = device.serial
        isAutoStartingAndroid = true
        AppLogger.capture.info("Android 设备已就绪，自动开始投屏: \(device.displayName)")

        Task { [weak self] in
            guard let self else { return }
            defer { self.isAutoStartingAndroid = false }
            do {
                try await self.startAndroidCapture()
            } catch {
                AppLogger.capture.warning("Android 自动投屏失败: \(error.localizedDescription)")
            }
        }
    }

    /// 获取当前可用于录制视频的投屏帧。
    /// 录制服务持续采样这里，因此录制开始后才启动投屏的设备也会自动加入。
    private func currentRecordingFrameSnapshots() -> [RecordingFrameSnapshot] {
        var snapshots: [RecordingFrameSnapshot] = []

        if
            let source = iosDeviceSource,
            source.state == .capturing,
            let pixelBuffer = source.latestFrame?.pixelBuffer {
            snapshots.append(RecordingFrameSnapshot(
                platform: .ios,
                deviceName: currentIOSDevice?.displayName ?? L10n.platform.ios,
                pixelBuffer: pixelBuffer
            ))
        }

        if
            let source = androidDeviceSource,
            source.state == .capturing,
            let pixelBuffer = source.latestPixelBuffer ?? source.latestFrame?.pixelBuffer {
            snapshots.append(RecordingFrameSnapshot(
                platform: .android,
                deviceName: currentAndroidDevice?.displayName ?? L10n.platform.android,
                pixelBuffer: pixelBuffer
            ))
        }

        return snapshots
    }

    // MARK: - 计算属性

    /// 当前 iOS 设备（用于获取完整设备信息）
    public var currentIOSDevice: IOSDevice? {
        iosDeviceProvider.devices.first
    }

    /// iOS 是否已连接
    public var iosConnected: Bool {
        currentIOSDevice != nil
    }

    /// iOS 设备名称（优先使用 FBDeviceControl 增强的名称）
    public var iosDeviceName: String? {
        currentIOSDevice?.displayName
    }

    /// iOS 设备型号名称
    public var iosDeviceModelName: String? {
        currentIOSDevice?.displayModelName
    }

    /// iOS 设备用户提示（信任状态、占用状态等）
    public var iosDeviceUserPrompt: String? {
        currentIOSDevice?.userPrompt
    }

    /// iOS 是否正在捕获
    public var iosCapturing: Bool {
        iosDeviceSource?.state == .capturing
    }

    /// Android 是否已连接
    public var androidConnected: Bool {
        !androidDeviceProvider.devices.isEmpty
    }

    /// 当前 Android 设备
    public var currentAndroidDevice: AndroidDevice? {
        androidDeviceProvider.devices.first
    }

    /// Android 设备名称
    public var androidDeviceName: String? {
        currentAndroidDevice?.displayName
    }

    /// Android 设备型号名称（用于副标题显示，如 "OnePlus PKX110"）
    public var androidDeviceModelName: String? {
        guard let device = currentAndroidDevice else { return nil }
        // 返回品牌 + 型号组合，与标题的 marketName 区分
        if let brand = device.brand, let model = device.model {
            let formattedModel = model.replacingOccurrences(of: "_", with: " ")
            return "\(brand) \(formattedModel)"
        }
        return device.model?.replacingOccurrences(of: "_", with: " ")
    }

    /// Android 系统版本
    public var androidDeviceSystemVersion: String? {
        currentAndroidDevice?.displaySystemVersion
    }

    /// Android SDK 版本（如 "31"）
    public var androidDeviceSdkVersion: String? {
        currentAndroidDevice?.sdkVersion
    }

    /// Android 设备状态
    public var androidDeviceState: AndroidDeviceState? {
        currentAndroidDevice?.state
    }

    /// Android 设备用户提示（授权状态等）
    public var androidDeviceUserPrompt: String? {
        currentAndroidDevice?.state.actionHint
    }

    /// Android 设备是否可捕获（已授权）
    public var androidDeviceReady: Bool {
        currentAndroidDevice?.state == .device
    }

    /// Android 是否正在捕获
    public var androidCapturing: Bool {
        androidDeviceSource?.state == .capturing
    }
}
