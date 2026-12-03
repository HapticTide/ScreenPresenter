//
//  CapturedFrame.swift
//  ScreenPresenter
//
//  Created by Sun on 2025/12/22.
//
//  帧数据结构
//  定义捕获帧的通用格式
//

import CoreImage
import CoreMedia
import CoreVideo
import Foundation
import QuartzCore

// MARK: - 帧数据

public struct CapturedFrame: Identifiable {
    public let id: UUID
    public let sourceID: UUID
    public let timestamp: CMTime
    public let size: CGSize

    /// 视频帧的像素缓冲区（内部使用）
    private let _pixelBuffer: CVPixelBuffer?

    /// 可选的原始采样缓冲区（内部使用）
    private let _sampleBuffer: CMSampleBuffer?

    /// 获取像素缓冲区（公开只读）
    public var pixelBuffer: CVPixelBuffer? { _pixelBuffer }

    /// 获取采样缓冲区（公开只读）
    public var sampleBuffer: CMSampleBuffer? { _sampleBuffer }

    /// 从 CMSampleBuffer 初始化
    public init(sourceID: UUID, sampleBuffer: CMSampleBuffer) {
        id = UUID()
        self.sourceID = sourceID
        _sampleBuffer = sampleBuffer
        _pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer)
        timestamp = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)

        if let formatDescription = CMSampleBufferGetFormatDescription(sampleBuffer) {
            let dimensions = CMVideoFormatDescriptionGetDimensions(formatDescription)
            size = CGSize(width: Int(dimensions.width), height: Int(dimensions.height))
        } else {
            size = .zero
        }
    }

    /// 从 CVPixelBuffer 初始化
    public init(pixelBuffer: CVPixelBuffer, presentationTime: CMTime, size: CGSize) {
        id = UUID()
        sourceID = UUID()
        _pixelBuffer = pixelBuffer
        _sampleBuffer = nil
        timestamp = presentationTime
        self.size = size
    }

    /// 转换为 CIImage
    public func toCIImage() -> CIImage? {
        if let pixelBuffer = _pixelBuffer {
            return CIImage(cvImageBuffer: pixelBuffer)
        }
        if let imageBuffer = _sampleBuffer.flatMap({ CMSampleBufferGetImageBuffer($0) }) {
            return CIImage(cvImageBuffer: imageBuffer)
        }
        return nil
    }

    /// 转换为 CGImage
    public func toCGImage() -> CGImage? {
        guard let ciImage = toCIImage() else { return nil }

        let context = CIContext(options: [.useSoftwareRenderer: false])
        return context.createCGImage(ciImage, from: ciImage.extent)
    }
}
