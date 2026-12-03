//
//  MetalRenderView.swift
//  ScreenPresenter
//
//  Created by Sun on 2025/12/22.
//
//  Metal 渲染视图
//  使用 CAMetalLayer 作为渲染表面的 NSView
//

import AppKit
import CoreVideo
import Metal
import QuartzCore

// MARK: - Metal 渲染视图

public final class MetalRenderView: NSView {
    // MARK: - Metal 组件

    private var metalLayer: CAMetalLayer?
    private var renderer: MetalRenderer?
    private var displayLink: CVDisplayLink?

    // MARK: - 渲染队列

    /// 专用渲染队列（避免主线程渲染）
    private let renderQueue = DispatchQueue(label: "com.screenPresenter.render", qos: .userInteractive)

    // MARK: - 状态

    public private(set) var isRendering = false
    private let renderLock = NSLock()

    // MARK: - 回调

    public var onRenderFrame: (() -> Void)?

    // MARK: - 初始化

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupMetal()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupMetal()
    }

    deinit {
        stopRendering()
    }

    // MARK: - 视图生命周期

    public override func makeBackingLayer() -> CALayer {
        let layer = CAMetalLayer()
        layer.device = MTLCreateSystemDefaultDevice()
        layer.pixelFormat = .bgra8Unorm
        layer.framebufferOnly = true
        layer.isOpaque = false
        layer.contentsScale = NSScreen.main?.backingScaleFactor ?? 2.0
        return layer
    }

    public override var wantsUpdateLayer: Bool { true }

    public override func updateLayer() {
        metalLayer?.contentsScale = window?.backingScaleFactor ?? 2.0
    }

    public override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()

        if window != nil {
            metalLayer?.contentsScale = window?.backingScaleFactor ?? 2.0
            updateDrawableSize()
        }
    }

    public override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        updateDrawableSize()
    }

    public override func setBoundsSize(_ newSize: NSSize) {
        super.setBoundsSize(newSize)
        updateDrawableSize()
    }

    // MARK: - 设置

    private func setupMetal() {
        wantsLayer = true
        layerContentsRedrawPolicy = .duringViewResize

        let resolvedLayer = (layer as? CAMetalLayer) ?? CAMetalLayer()
        metalLayer = resolvedLayer
        layer = resolvedLayer

        resolvedLayer.device = MTLCreateSystemDefaultDevice()
        resolvedLayer.pixelFormat = .bgra8Unorm
        resolvedLayer.framebufferOnly = true
        resolvedLayer.isOpaque = false
        resolvedLayer.contentsScale = NSScreen.main?.backingScaleFactor ?? 2.0

        // 创建渲染器
        renderer = MetalRenderer()

        AppLogger.rendering.info("Metal 渲染视图已初始化")
    }

    private func updateDrawableSize() {
        guard let metalLayer else { return }

        let scale = window?.backingScaleFactor ?? 2.0
        let size = CGSize(
            width: bounds.width * scale,
            height: bounds.height * scale
        )

        if size.width > 0, size.height > 0 {
            metalLayer.drawableSize = size
        }
    }

    // MARK: - 渲染控制

    /// 开始渲染
    public func startRendering() {
        guard !isRendering else { return }

        isRendering = true
        setupDisplayLink()

        AppLogger.rendering.info("开始渲染")
    }

    /// 停止渲染
    public func stopRendering() {
        guard isRendering else { return }

        isRendering = false
        stopDisplayLink()

        AppLogger.rendering.info("停止渲染")
    }

    /// 手动触发一次渲染
    public func renderOnce() {
        renderFrame()
    }

    // MARK: - Display Link

    private func setupDisplayLink() {
        var link: CVDisplayLink?
        CVDisplayLinkCreateWithActiveCGDisplays(&link)

        guard let displayLink = link else {
            AppLogger.rendering.error("无法创建 CVDisplayLink")
            return
        }

        // 设置输出回调
        let callback: CVDisplayLinkOutputCallback = { _, _, _, _, _, userInfo -> CVReturn in
            guard let userInfo else { return kCVReturnSuccess }
            let view = Unmanaged<MetalRenderView>.fromOpaque(userInfo).takeUnretainedValue()
            view.displayLinkCallback()
            return kCVReturnSuccess
        }

        let userInfo = Unmanaged.passUnretained(self).toOpaque()
        CVDisplayLinkSetOutputCallback(displayLink, callback, userInfo)

        // 设置当前显示
        if let screen = window?.screen {
            let displayID = screen
                .deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? CGMainDisplayID()
            CVDisplayLinkSetCurrentCGDisplay(displayLink, displayID)
        }

        CVDisplayLinkStart(displayLink)
        self.displayLink = displayLink
    }

    private func stopDisplayLink() {
        if let displayLink {
            CVDisplayLinkStop(displayLink)
        }
        displayLink = nil
    }

    private func displayLinkCallback() {
        renderLock.lock()
        defer { renderLock.unlock() }

        guard isRendering else { return }

        // 在专用渲染队列执行渲染，避免阻塞主线程
        renderQueue.async { [weak self] in
            self?.renderFrame()
        }
    }

    // MARK: - 渲染

    private func renderFrame() {
        guard let renderer, let metalLayer else { return }

        // 通知外部获取新帧（可能需要在主线程执行）
        if let callback = onRenderFrame {
            DispatchQueue.main.async {
                callback()
            }
        }

        // 在渲染队列执行 Metal 渲染（线程安全）
        renderer.render(to: metalLayer)
    }

    // MARK: - 纹理更新

    /// 更新左侧纹理
    public func updateLeftTexture(from pixelBuffer: CVPixelBuffer) {
        renderer?.updateLeftTexture(from: pixelBuffer)
    }

    /// 更新右侧纹理
    public func updateRightTexture(from pixelBuffer: CVPixelBuffer) {
        renderer?.updateRightTexture(from: pixelBuffer)
    }

    /// 清除所有纹理
    public func clearTextures() {
        renderer?.clearTextures()
    }

    // MARK: - 布局

    /// 设置是否交换位置
    public func setSwapped(_ swapped: Bool) {
        renderer?.isSwapped = swapped
        needsDisplay = true
        AppLogger.rendering.info("交换状态已切换: \(swapped)")
    }

    /// 设置主屏幕区域（用于渲染左侧/上方设备）
    public func setPrimaryScreenFrame(_ frame: CGRect) {
        renderer?.primaryScreenFrame = frame
    }

    /// 设置次屏幕区域（用于渲染右侧/下方设备）
    public func setSecondaryScreenFrame(_ frame: CGRect) {
        renderer?.secondaryScreenFrame = frame
    }

    /// 设置主屏幕圆角半径（用于渲染左侧/上方设备）
    public func setPrimaryScreenCornerRadius(_ radius: CGFloat) {
        renderer?.primaryScreenCornerRadius = radius
    }

    /// 设置次屏幕圆角半径（用于渲染右侧/下方设备）
    public func setSecondaryScreenCornerRadius(_ radius: CGFloat) {
        renderer?.secondaryScreenCornerRadius = radius
    }

    // MARK: - 统计

    /// 左侧帧率
    public var leftFPS: Double {
        renderer?.leftFPS ?? 0
    }

    /// 右侧帧率
    public var rightFPS: Double {
        renderer?.rightFPS ?? 0
    }
}
