//
//  SingleDeviceRenderView.swift
//  ScreenPresenter
//
//  Created by Sun on 2025/12/23.
//
//  单设备 Metal 渲染视图
//  嵌入到 DeviceBezelView 的 screenContentView 中，画面跟随设备边框动画
//

import AppKit
import CoreVideo
import Metal
import QuartzCore

// MARK: - 单设备渲染视图

public final class SingleDeviceRenderView: NSView {
    // MARK: - Metal 组件

    private var metalLayer: CAMetalLayer?
    private var device: MTLDevice?
    private var commandQueue: MTLCommandQueue?
    private var pipelineState: MTLRenderPipelineState?
    private var textureCache: CVMetalTextureCache?
    private var samplerState: MTLSamplerState?

    // MARK: - 纹理（保持对 CVMetalTexture 的强引用，防止 MTLTexture 失效）

    private var currentCVTexture: CVMetalTexture?
    private var currentTexture: MTLTexture?
    private let textureLock = NSLock()

    // MARK: - 渲染状态

    public private(set) var isRendering = false
    private let renderQueue = DispatchQueue(label: "com.screenPresenter.singleRender", qos: .userInteractive)

    /// 标记是否有新帧需要渲染
    private var needsRender = false

    // MARK: - 配置

    /// 屏幕圆角半径（使用系统的连续曲率圆角）
    public var cornerRadius: CGFloat = 0 {
        didSet {
            metalLayer?.cornerRadius = cornerRadius
            metalLayer?.cornerCurve = .continuous
        }
    }

    /// 电视演示增强开关（由 UserPreferences 同步）
    private var tvEnhanceEnabled: Bool = UserPreferences.shared.tvPresentationEnhanceEnabled
    private let tvEnhanceLock = NSLock()

    // MARK: - 统计

    private var frameTimestamps: [CFAbsoluteTime] = []
    private var _fps: Double = 0
    private let fpsLock = NSLock()

    /// 当前 FPS（线程安全）
    public var fps: Double {
        get {
            fpsLock.lock()
            defer { fpsLock.unlock() }
            return _fps
        }
        set {
            fpsLock.lock()
            _fps = newValue
            fpsLock.unlock()
        }
    }

    // MARK: - 调试统计

    /// 渲染次数（周期内）
    private var renderCountInPeriod: Int = 0

    /// 纹理更新次数（周期内）
    private var textureUpdateCountInPeriod: Int = 0

    /// 上次统计时间
    private var lastRenderStatsTime = CFAbsoluteTimeGetCurrent()

    /// 渲染耗时累计
    private var totalRenderTime: Double = 0

    /// 最大渲染耗时
    private var maxRenderTime: Double = 0

    /// 纹理更新耗时累计
    private var totalTextureUpdateTime: Double = 0

    /// 最大纹理更新耗时
    private var maxTextureUpdateTime: Double = 0

    /// 纹理更新间隔
    private var lastTextureUpdateTime = CFAbsoluteTimeGetCurrent()

    /// 最大纹理更新间隔
    private var maxTextureUpdateInterval: Double = 0

    // MARK: - 初始化

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupMetal()
        observeTVEnhanceSetting()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupMetal()
        observeTVEnhanceSetting()
    }

    private func observeTVEnhanceSetting() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleTVEnhanceSettingChanged),
            name: .tvPresentationEnhanceDidChange,
            object: nil
        )
    }

    @objc private func handleTVEnhanceSettingChanged() {
        let enabled = UserPreferences.shared.tvPresentationEnhanceEnabled
        tvEnhanceLock.lock()
        tvEnhanceEnabled = enabled
        tvEnhanceLock.unlock()

        renderQueue.async { [weak self] in
            guard let self else { return }
            self.needsRender = true
            self.renderFrame()
        }
    }

    deinit {
        stopRendering()
        // 清理纹理缓存
        if let cache = textureCache {
            CVMetalTextureCacheFlush(cache, 0)
        }
    }

    // MARK: - 视图生命周期

    public override func makeBackingLayer() -> CALayer {
        let layer = CAMetalLayer()
        layer.device = MTLCreateSystemDefaultDevice()
        layer.pixelFormat = .bgra8Unorm
        layer.framebufferOnly = true
        layer.isOpaque = false
        layer.contentsScale = NSScreen.main?.backingScaleFactor ?? 2.0
        // 禁用 vsync 等待，允许帧立即呈现
        // 这可以减少延迟，但可能导致撕裂（在投屏场景中可接受）
        layer.presentsWithTransaction = false
        // 允许 triple buffering 以提高吞吐量
        layer.maximumDrawableCount = 3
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
        // 尺寸变化时需要重新渲染
        scheduleRender()
    }

    public override func setBoundsSize(_ newSize: NSSize) {
        super.setBoundsSize(newSize)
        updateDrawableSize()
        scheduleRender()
    }

    // MARK: - 设置

    private func setupMetal() {
        // 强制使用 layer-backed 视图
        wantsLayer = true

        // 创建并设置 CAMetalLayer
        let metal = CAMetalLayer()
        layer = metal
        metalLayer = metal

        guard let device = MTLCreateSystemDefaultDevice() else {
            AppLogger.rendering.error("无法创建 Metal 设备")
            return
        }
        self.device = device

        metal.device = device
        metal.pixelFormat = .bgra8Unorm
        metal.framebufferOnly = true
        metal.isOpaque = false
        metal.contentsScale = NSScreen.main?.backingScaleFactor ?? 2.0
        metal.masksToBounds = true

        // 创建命令队列
        guard let commandQueue = device.makeCommandQueue() else {
            AppLogger.rendering.error("无法创建命令队列")
            return
        }
        self.commandQueue = commandQueue

        // 创建纹理缓存
        var cache: CVMetalTextureCache?
        let status = CVMetalTextureCacheCreate(
            kCFAllocatorDefault,
            nil,
            device,
            nil,
            &cache
        )
        guard status == kCVReturnSuccess else {
            AppLogger.rendering.error("无法创建纹理缓存: \(status)")
            return
        }
        textureCache = cache

        // 创建渲染管线
        guard let pipelineState = createPipelineState(device: device) else {
            AppLogger.rendering.error("无法创建渲染管线")
            return
        }
        self.pipelineState = pipelineState

        // 创建采样器
        let samplerDescriptor = MTLSamplerDescriptor()
        samplerDescriptor.minFilter = .linear
        samplerDescriptor.magFilter = .linear
        samplerDescriptor.sAddressMode = .clampToEdge
        samplerDescriptor.tAddressMode = .clampToEdge

        guard let sampler = device.makeSamplerState(descriptor: samplerDescriptor) else {
            AppLogger.rendering.error("无法创建采样器")
            return
        }
        samplerState = sampler

        AppLogger.rendering.info("SingleDeviceRenderView Metal 初始化成功")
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

    public func startRendering() {
        guard !isRendering else { return }
        isRendering = true
    }

    public func stopRendering() {
        guard isRendering else { return }
        isRendering = false
    }

    // MARK: - 按需渲染

    private func scheduleRender() {
        guard isRendering else { return }
        needsRender = true
        renderQueue.async { [weak self] in
            // 使用 autoreleasepool 确保每帧渲染过程中创建的临时对象及时释放
            autoreleasepool {
                self?.renderIfNeeded()
            }
        }
    }

    private func renderIfNeeded() {
        guard needsRender else { return }
        needsRender = false
        renderFrame()
    }

    // MARK: - 纹理更新

    public func updateTexture(from pixelBuffer: CVPixelBuffer) {
        let updateStartTime = CFAbsoluteTimeGetCurrent()

        guard isRendering, let cache = textureCache else {
            return
        }

        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)

        var cvTexture: CVMetalTexture?
        let status = CVMetalTextureCacheCreateTextureFromImage(
            kCFAllocatorDefault,
            cache,
            pixelBuffer,
            nil,
            .bgra8Unorm,
            width,
            height,
            0,
            &cvTexture
        )

        guard status == kCVReturnSuccess, let texture = cvTexture else { return }
        guard let mtlTexture = CVMetalTextureGetTexture(texture) else { return }

        textureLock.lock()
        // 保持对 CVMetalTexture 的强引用，确保 MTLTexture 不会失效
        currentCVTexture = texture
        currentTexture = mtlTexture
        textureLock.unlock()

        // 每帧刷新纹理缓存，立即释放不再使用的纹理
        CVMetalTextureCacheFlush(cache, 0)

        // 更新 FPS 统计
        let now = CFAbsoluteTimeGetCurrent()
        frameTimestamps.append(now)
        frameTimestamps = frameTimestamps.filter { now - $0 < 1.0 }
        fps = Double(frameTimestamps.count)

        // 调试统计
        let updateTime = (now - updateStartTime) * 1000
        textureUpdateCountInPeriod += 1
        totalTextureUpdateTime += updateTime
        maxTextureUpdateTime = max(maxTextureUpdateTime, updateTime)

        // 计算更新间隔（保留用于内部统计）
        let updateInterval = (now - lastTextureUpdateTime) * 1000
        if textureUpdateCountInPeriod > 1 {
            maxTextureUpdateInterval = max(maxTextureUpdateInterval, updateInterval)
        }
        lastTextureUpdateTime = now

        // 每 5 秒重置统计（保留内部统计逻辑，移除日志输出）
        let elapsed = now - lastRenderStatsTime
        if elapsed >= 5.0 {
            // 重置统计
            lastRenderStatsTime = now
            textureUpdateCountInPeriod = 0
            renderCountInPeriod = 0
            totalTextureUpdateTime = 0
            maxTextureUpdateTime = 0
            totalRenderTime = 0
            maxRenderTime = 0
            maxTextureUpdateInterval = 0
        }

        // 触发渲染
        scheduleRender()
    }

    public func clearTexture() {
        textureLock.lock()
        currentCVTexture = nil
        currentTexture = nil
        textureLock.unlock()

        fps = 0
        frameTimestamps.removeAll()

        // 刷新纹理缓存
        if let cache = textureCache {
            CVMetalTextureCacheFlush(cache, 0)
        }

        // 清除画面
        scheduleRender()
    }

    // MARK: - 渲染

    private func renderFrame() {
        let renderStartTime = CFAbsoluteTimeGetCurrent()

        guard let metalLayer, let commandQueue, let pipelineState, let samplerState else { return }

        let drawableSize = metalLayer.drawableSize
        guard drawableSize.width > 0, drawableSize.height > 0 else { return }

        guard let drawable = metalLayer.nextDrawable() else { return }
        guard let commandBuffer = commandQueue.makeCommandBuffer() else { return }

        let renderPassDescriptor = MTLRenderPassDescriptor()
        renderPassDescriptor.colorAttachments[0].texture = drawable.texture
        renderPassDescriptor.colorAttachments[0].loadAction = .clear
        renderPassDescriptor.colorAttachments[0].clearColor = MTLClearColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 0.0)
        renderPassDescriptor.colorAttachments[0].storeAction = .store

        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: renderPassDescriptor) else { return }

        textureLock.lock()
        let texture = currentTexture
        textureLock.unlock()

        if let texture {
            encoder.setRenderPipelineState(pipelineState)
            encoder.setFragmentSamplerState(samplerState, index: 0)

            // 计算保持纵横比的顶点
            let textureAspect = CGFloat(texture.width) / CGFloat(texture.height)
            let viewAspect = drawableSize.width / drawableSize.height

            var scaleX: Float = 1.0
            var scaleY: Float = 1.0

            if textureAspect > viewAspect {
                scaleY = Float(viewAspect / textureAspect)
            } else {
                scaleX = Float(textureAspect / viewAspect)
            }

            let vertices: [Float] = [
                -scaleX, -scaleY, 0.0, 1.0,
                scaleX, -scaleY, 1.0, 1.0,
                -scaleX, scaleY, 0.0, 0.0,
                scaleX, scaleY, 1.0, 0.0,
            ]

            encoder.setVertexBytes(vertices, length: vertices.count * MemoryLayout<Float>.size, index: 0)
            encoder.setFragmentTexture(texture, index: 0)

            tvEnhanceLock.lock()
            var enhanceFlag: Int32 = tvEnhanceEnabled ? 1 : 0
            tvEnhanceLock.unlock()
            encoder.setFragmentBytes(&enhanceFlag, length: MemoryLayout<Int32>.size, index: 0)

            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        }

        encoder.endEncoding()
        commandBuffer.present(drawable)
        commandBuffer.commit()

        // 统计渲染耗时
        let renderTime = (CFAbsoluteTimeGetCurrent() - renderStartTime) * 1000
        renderCountInPeriod += 1
        totalRenderTime += renderTime
        maxRenderTime = max(maxRenderTime, renderTime)
    }

    // MARK: - 着色器

    private func createPipelineState(device: MTLDevice) -> MTLRenderPipelineState? {
        let shaderSource = """
        #include <metal_stdlib>
        using namespace metal;

        struct VertexOut {
            float4 position [[position]];
            float2 texCoord;
        };

        vertex VertexOut vertexShader(uint vertexID [[vertex_id]],
                                       constant float4 *vertices [[buffer(0)]]) {
            VertexOut out;
            float4 v = vertices[vertexID];
            out.position = float4(v.xy, 0.0, 1.0);
            out.texCoord = v.zw;
            return out;
        }

        fragment float4 fragmentShader(VertexOut in [[stage_in]],
                                        texture2d<float> texture [[texture(0)]],
                                        sampler textureSampler [[sampler(0)]],
                                        constant int &tvEnhanceEnabled [[buffer(0)]]) {
            float4 center = texture.sample(textureSampler, in.texCoord);
            if (tvEnhanceEnabled == 0) {
                return center;
            }

            float3 rgb = center.rgb;
            float2 texel = float2(1.0 / float(texture.get_width()), 1.0 / float(texture.get_height()));
            float3 lumaWeight = float3(0.2126, 0.7152, 0.0722);

            // 1. 局部微反差增强（仅针对弱反差边界：分割线、卡片阴影）
            float3 n1 = texture.sample(textureSampler, in.texCoord + float2( texel.x, 0.0)).rgb;
            float3 n2 = texture.sample(textureSampler, in.texCoord + float2(-texel.x, 0.0)).rgb;
            float3 n3 = texture.sample(textureSampler, in.texCoord + float2(0.0,  texel.y)).rgb;
            float3 n4 = texture.sample(textureSampler, in.texCoord + float2(0.0, -texel.y)).rgb;
            float3 blur = (n1 + n2 + n3 + n4) * 0.25;

            float lumaCenter = dot(rgb, lumaWeight);
            float lumaBlur = dot(blur, lumaWeight);
            float detail = lumaCenter - lumaBlur;
            // 高反差文字边缘（|detail| > 0.14）衰减权重，避免出现白边或振铃
            float lowContrastMask = 1.0 - smoothstep(0.04, 0.16, abs(detail));
            float boost = clamp(detail * 0.55 * lowContrastMask, -0.055, 0.055);
            rgb += float3(boost);

            // 2. 高光/暗部防裁切（给电视高亮和暗部留出层次，不改整体色相）
            // 极亮区 [0.90, 1.0] 轻度压暗 1.5%~3%，让 #F2F2F7 与 #FFFFFF 在电视上保持清晰分离
            float highlightPull = smoothstep(0.86, 0.99, lumaCenter) * (1.0 - smoothstep(0.99, 1.0, lumaCenter));
            rgb -= float3(highlightPull * 0.028);
            // 极暗区 [0.02, 0.16] 轻度提亮，让深色模式卡片阴影/分隔线可见
            float shadowLift = smoothstep(0.01, 0.05, lumaCenter) * (1.0 - smoothstep(0.08, 0.18, lumaCenter));
            rgb += float3(shadowLift * 0.022);

            return float4(clamp(rgb, 0.0, 1.0), center.a);
        }
        """

        do {
            let library = try device.makeLibrary(source: shaderSource, options: nil)
            let vertexFunction = library.makeFunction(name: "vertexShader")
            let fragmentFunction = library.makeFunction(name: "fragmentShader")

            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = vertexFunction
            descriptor.fragmentFunction = fragmentFunction
            descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
            descriptor.colorAttachments[0].isBlendingEnabled = true
            descriptor.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
            descriptor.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
            descriptor.colorAttachments[0].sourceAlphaBlendFactor = .one
            descriptor.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha

            return try device.makeRenderPipelineState(descriptor: descriptor)
        } catch {
            AppLogger.rendering.error("编译着色器失败: \(error.localizedDescription)")
            return nil
        }
    }
}
