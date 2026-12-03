//
//  RecordingFrameSnapshot.swift
//  ScreenPresenter
//
//  Created by Sun on 2026/06/30.
//
//  录制画面快照
//  描述当前可写入视频的一台投屏设备
//

import CoreVideo
import Foundation

// MARK: - 录制画面快照

public struct RecordingFrameSnapshot {
    public let platform: DevicePlatform
    public let deviceName: String
    public let pixelBuffer: CVPixelBuffer

    public init(platform: DevicePlatform, deviceName: String, pixelBuffer: CVPixelBuffer) {
        self.platform = platform
        self.deviceName = deviceName
        self.pixelBuffer = pixelBuffer
    }
}
