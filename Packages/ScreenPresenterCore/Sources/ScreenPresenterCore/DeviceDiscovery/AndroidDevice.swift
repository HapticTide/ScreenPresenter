//
//  AndroidDevice.swift
//  ScreenPresenter
//
//  Created by Sun on 2025/12/22.
//
//  Android 设备模型
//  定义 Android 设备的数据结构和状态
//

import Foundation

// MARK: - Android 设备状态

public enum AndroidDeviceState: String, Equatable {
    case device // 已授权，可用
    case unauthorized // 未授权（需要在手机上点击允许）
    case offline // 离线
    case noPermissions = "no permissions" // 无权限
    case unknown // 未知状态

    /// 用户友好的状态描述
    public var displayName: String {
        switch self {
        case .device:
            L10n.android.state.device
        case .unauthorized:
            L10n.android.state.unauthorized
        case .offline:
            L10n.android.state.offline
        case .noPermissions:
            L10n.android.state.noPermissions
        case .unknown:
            L10n.android.state.unknown
        }
    }

    /// 状态颜色
    public var statusColor: String {
        switch self {
        case .device:
            "green"
        case .unauthorized:
            "orange"
        case .offline, .noPermissions, .unknown:
            "red"
        }
    }

    /// 下一步操作提示
    public var actionHint: String? {
        switch self {
        case .device:
            nil
        case .unauthorized:
            L10n.android.hint.unauthorized
        case .offline:
            L10n.android.hint.offline
        case .noPermissions:
            L10n.android.hint.noPermissions
        case .unknown:
            L10n.android.hint.unknown
        }
    }
}

// MARK: - Android 设备

public struct AndroidDevice: Identifiable, Equatable, Hashable {
    /// 设备序列号（唯一标识）
    public let serial: String

    /// 设备状态
    public var state: AndroidDeviceState

    /// 设备型号（ro.product.model，如 M2007J17C）
    public var model: String?

    /// 设备名称（device 字段）
    public var device: String?

    /// 产品名称
    public var product: String?

    /// 传输 ID
    public var transportId: String?

    /// 连接类型
    public var connectionType: ConnectionType = .usb

    // MARK: - 详细信息（通过 getprop 获取）

    /// 品牌（ro.product.brand，如 Xiaomi）
    public var brand: String?

    /// 市场名称（ro.product.marketname，如 Redmi Note 9 Pro）
    public var marketName: String?

    /// Android 版本（ro.build.version.release，如 12）
    public var androidVersion: String?

    /// SDK 版本（ro.build.version.sdk，如 31）
    public var sdkVersion: String?

    /// 定制系统名称（如 ColorOS, MIUI, One UI 等）
    public var customOsName: String?

    /// 定制系统版本（如 15, 14.0.1 等）
    public var customOsVersion: String?

    public var id: String { serial }

    /// 显示名称（标题）：优先使用市场名称
    public var displayName: String {
        // 优先使用市场名称
        if let marketName, !marketName.isEmpty {
            return marketName
        }
        // 其次使用品牌+型号组合
        if let brand, let model {
            let formattedModel = model.replacingOccurrences(of: "_", with: " ")
            return "\(brand) \(formattedModel)"
        }
        // 最后使用型号
        if let model {
            return model.replacingOccurrences(of: "_", with: " ")
        }
        return serial
    }

    /// 系统版本显示（如 "ColorOS 15(Android 15 · SDK 35)" 或 "Android 15(SDK 35)" 或 "Android 15"）
    public var displaySystemVersion: String? {
        guard let androidVersion else { return nil }

        // 如果有定制系统信息，显示 "CustomOS version(Android version · SDK xx)"
        if let customOsName, !customOsName.isEmpty {
            let customVersion = (customOsVersion != nil && !customOsVersion!.isEmpty) ? " \(customOsVersion!)" : ""
            if let sdkVersion, !sdkVersion.isEmpty {
                return "\(customOsName)\(customVersion)(Android \(androidVersion) · SDK \(sdkVersion))"
            }
            return "\(customOsName)\(customVersion)(Android \(androidVersion))"
        }

        // 没有定制系统，显示 "Android version(SDK xx)" 或 "Android version"
        if let sdkVersion, !sdkVersion.isEmpty {
            return "Android \(androidVersion)(SDK \(sdkVersion))"
        }
        return "Android \(androidVersion)"
    }

    /// 设备型号（用于 bezel 绘制）
    /// 基于 brand 精确识别，比仅使用 displayName 更准确
    public var deviceModel: DeviceModel {
        DeviceModel.from(brand: brand, model: model, marketName: marketName)
    }

    /// 连接类型
    public enum ConnectionType: String {
        case usb = "USB"
        case wifi = "Wi-Fi"
    }
}

// MARK: - 解析扩展

public extension AndroidDevice {
    /// 从 adb devices -l 输出解析设备
    /// 示例输出: "R5CT419NJXY device usb:1-1 product:p3s model:SM_G998B device:p3s transport_id:1"
    static func parse(from line: String) -> AndroidDevice? {
        let line = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty, !line.hasPrefix("List of devices") else { return nil }

        let components = line.split(separator: " ", omittingEmptySubsequences: true)
        guard components.count >= 2 else { return nil }

        let serial = String(components[0])
        let stateString = String(components[1])
        let state = AndroidDeviceState(rawValue: stateString) ?? .unknown

        var device = AndroidDevice(serial: serial, state: state)

        // 解析额外属性
        for component in components.dropFirst(2) {
            let keyValue = component.split(separator: ":", maxSplits: 1)
            guard keyValue.count == 2 else { continue }

            let key = String(keyValue[0])
            let value = String(keyValue[1])

            switch key {
            case "model":
                device.model = value
            case "device":
                device.device = value
            case "product":
                device.product = value
            case "transport_id":
                device.transportId = value
            case "usb":
                device.connectionType = .usb
            default:
                break
            }
        }

        // 如果 serial 包含 : 通常是 Wi-Fi 连接
        if serial.contains(":") {
            device.connectionType = .wifi
        }

        return device
    }
}
