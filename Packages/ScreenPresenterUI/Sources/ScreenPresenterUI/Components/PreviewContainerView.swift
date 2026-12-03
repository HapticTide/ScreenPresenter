//
//  PreviewContainerView.swift
//  ScreenPresenter
//
//  Created by Sun on 2025/12/22.
//
//  预览容器视图
//  管理左右双设备（iOS + Android）预览区域及可选纯文本便签面板的布局
//

import AppKit
import ScreenPresenterCore

// MARK: - 预览容器视图

final class PreviewContainerView: NSView {
    // MARK: - UI 组件

    /// 左侧区域容器
    private let leftAreaView = NSView()
    /// 便签区域容器
    private let notesAreaView = NSView()
    /// 右侧区域容器
    private let rightAreaView = NSView()

    /// iOS 设备面板（默认在左侧）
    private(set) var iosPanelView = DevicePanelView()
    /// Android 设备面板（默认在右侧）
    private(set) var androidPanelView = DevicePanelView()

    /// 纯文本便签面板
    private(set) var notesPanelView = NotesPanelView()

    /// 交换按钮（保留用于 MainViewController 访问）
    private(set) var swapButton = NSButton(title: "", target: nil, action: nil)
    private let swapButtonIconLayer = CALayer()

    /// 录制中状态标识（覆盖在整个投屏区域左上角）
    private let recordingIndicatorView = NSView()
    private let recordingIndicatorDotLayer = CALayer()
    private let recordingIndicatorLabel = NSTextField(labelWithString: "")

    // MARK: - 状态

    /// 是否交换了左右面板
    private(set) var isSwapped: Bool = false

    /// 是否显示便签面板
    private(set) var isNotesPanelVisible: Bool = false

    /// 便签面板位置
    private(set) var notesPanelPosition: NotesPanelPosition = UserPreferences.shared.notesPanelPosition

    /// 是否全屏模式
    var isFullScreen: Bool = false {
        didSet {
            if oldValue != isFullScreen {
                updateLayout(animated: false)
            }
        }
    }

    /// 是否首次布局
    private var isInitialLayout: Bool = true

    // MARK: - 常量

    /// 非全屏时的垂直内边距
    private let verticalPadding: CGFloat = 24
    /// 便签面板占总宽度的比例（显示时）
    private let notesWidthRatio: CGFloat = 0.32
    /// 便签面板内边距
    private let notesInset: CGFloat = 12

    // MARK: - 回调

    /// 交换按钮点击回调
    var onSwapTapped: (() -> Void)?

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

        addSubview(leftAreaView)
        notesAreaView.isHidden = true
        addSubview(notesAreaView)
        addSubview(rightAreaView)

        notesPanelView.onCloseRequested = { [weak self] in
            self?.setNotesPanelVisible(false, animated: true)
        }
        notesAreaView.addSubview(notesPanelView)

        addSubview(iosPanelView)
        addSubview(androidPanelView)
        setupRecordingIndicator()
    }

    // MARK: - 公开方法

    /// 交换左右面板
    func swapPanels(animated: Bool = true) {
        isSwapped.toggle()
        updateLayout(animated: animated)
    }

    /// 更新布局
    func updateLayout(animated: Bool = true) {
        updateAreaFrames()

        let currentLeftPanel = isSwapped ? androidPanelView : iosPanelView
        let currentRightPanel = isSwapped ? iosPanelView : androidPanelView

        let leftPanelFrame = calculatePanelFrame(for: currentLeftPanel, in: leftAreaView.frame)
        let rightPanelFrame = calculatePanelFrame(for: currentRightPanel, in: rightAreaView.frame)

        if isInitialLayout || !animated {
            isInitialLayout = false
            currentLeftPanel.frame = leftPanelFrame
            currentRightPanel.frame = rightPanelFrame
        } else {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.35
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                context.allowsImplicitAnimation = true
                currentLeftPanel.animator().frame = leftPanelFrame
                currentRightPanel.animator().frame = rightPanelFrame
            }
        }
    }

    /// 更新 bezel 可见性
    func updateBezelVisibility() {
        let showBezel = UserPreferences.shared.showDeviceBezel
        iosPanelView.setBezelVisible(showBezel)
        androidPanelView.setBezelVisible(showBezel)
        updateLayout(animated: false)
    }

    /// 更新本地化文本
    func updateLocalizedTexts() {
        iosPanelView.updateLocalizedTexts()
        androidPanelView.updateLocalizedTexts()
        notesPanelView.updateLocalizedTexts()
    }

    /// 更新录制状态标识
    func setRecordingIndicatorVisible(_ visible: Bool, elapsedSeconds: Int) {
        recordingIndicatorView.isHidden = !visible
        guard visible else {
            recordingIndicatorDotLayer.removeAnimation(forKey: "recordingPulse")
            return
        }

        recordingIndicatorLabel.stringValue = L10n.recording.recordingWithElapsed(formatElapsedTime(elapsedSeconds))
        startRecordingPulseAnimationIfNeeded()
        layoutRecordingIndicator()
    }

    // MARK: - 纯文本便签面板

    /// 切换便签面板显示/隐藏
    func toggleNotesPanel(animated: Bool = true) {
        setNotesPanelVisible(!isNotesPanelVisible, animated: animated)
    }

    /// 设置便签面板显示/隐藏
    func setNotesPanelVisible(_ visible: Bool, animated: Bool = true) {
        guard isNotesPanelVisible != visible else { return }
        isNotesPanelVisible = visible
        UserPreferences.shared.notesPanelVisible = visible
        notesAreaView.isHidden = !visible

        if visible {
            updateAreaFrames()
            updateLayout(animated: animated)
            notesPanelView.focusTextView()
        } else {
            window?.makeFirstResponder(nil)
            updateLayout(animated: animated)
        }
    }

    /// 恢复上次会话的便签可见性
    func restoreNotesPanelVisibility() {
        let visible = UserPreferences.shared.notesPanelVisible
        notesPanelPosition = UserPreferences.shared.notesPanelPosition
        isNotesPanelVisible = visible
        notesAreaView.isHidden = !visible
        updateLayout(animated: false)
    }

    /// 设置便签面板位置
    func setNotesPanelPosition(_ position: NotesPanelPosition, animated: Bool = true) {
        guard notesPanelPosition != position else { return }
        notesPanelPosition = position
        UserPreferences.shared.notesPanelPosition = position

        if isNotesPanelVisible {
            updateLayout(animated: animated)
        }
    }

    // MARK: - 布局计算

    private func calculatePanelFrame(for panel: DevicePanelView, in areaRect: CGRect) -> CGRect {
        guard areaRect.width > 0, areaRect.height > 0 else { return .zero }

        let vPadding: CGFloat = isFullScreen ? 0 : verticalPadding
        let showBezel = UserPreferences.shared.showDeviceBezel
        let shouldFillHeight = isFullScreen && !showBezel

        let availableHeight = max(0, shouldFillHeight ? areaRect.height : (areaRect.height - vPadding * 2))
        guard availableHeight > 0 else { return .zero }

        let aspectRatio = panel.deviceAspectRatio
        let panelHeight = availableHeight
        let panelWidth = panelHeight * aspectRatio

        let finalWidth = min(panelWidth, areaRect.width)
        let finalHeight = finalWidth / aspectRatio

        let x = areaRect.origin.x + (areaRect.width - finalWidth) / 2
        let y = areaRect.origin.y + (areaRect.height - finalHeight) / 2

        return CGRect(x: x, y: y, width: finalWidth, height: finalHeight)
    }

    private func updatePanelFrames() {
        let currentLeftPanel = isSwapped ? androidPanelView : iosPanelView
        let currentRightPanel = isSwapped ? iosPanelView : androidPanelView

        currentLeftPanel.frame = calculatePanelFrame(for: currentLeftPanel, in: leftAreaView.frame)
        currentRightPanel.frame = calculatePanelFrame(for: currentRightPanel, in: rightAreaView.frame)
    }

    private func updateAreaFrames() {
        let fullBounds = bounds

        if isNotesPanelVisible {
            let notesWidth = max(220, min(460, fullBounds.width * notesWidthRatio))
            let deviceWidth = max(0, (fullBounds.width - notesWidth) / 2)

            switch notesPanelPosition {
            case .center:
                leftAreaView.frame = CGRect(x: 0, y: 0, width: deviceWidth, height: fullBounds.height)
                notesAreaView.frame = CGRect(x: deviceWidth, y: 0, width: notesWidth, height: fullBounds.height)
                rightAreaView.frame = CGRect(x: deviceWidth + notesWidth, y: 0, width: deviceWidth, height: fullBounds.height)
            case .left:
                notesAreaView.frame = CGRect(x: 0, y: 0, width: notesWidth, height: fullBounds.height)
                leftAreaView.frame = CGRect(x: notesWidth, y: 0, width: deviceWidth, height: fullBounds.height)
                rightAreaView.frame = CGRect(x: notesWidth + deviceWidth, y: 0, width: deviceWidth, height: fullBounds.height)
            case .right:
                leftAreaView.frame = CGRect(x: 0, y: 0, width: deviceWidth, height: fullBounds.height)
                rightAreaView.frame = CGRect(x: deviceWidth, y: 0, width: deviceWidth, height: fullBounds.height)
                notesAreaView.frame = CGRect(x: deviceWidth * 2, y: 0, width: notesWidth, height: fullBounds.height)
            }

            let vInset: CGFloat = isFullScreen ? 12 : verticalPadding
            let panelWidth = max(0, notesAreaView.bounds.width - notesInset * 2)
            let panelHeight = max(0, notesAreaView.bounds.height - vInset * 2)
            if panelWidth > 0, panelHeight > 0 {
                notesPanelView.frame = CGRect(x: notesInset, y: vInset, width: panelWidth, height: panelHeight)
            }
            return
        }

        let halfWidth = fullBounds.width / 2
        leftAreaView.frame = CGRect(x: 0, y: 0, width: halfWidth, height: fullBounds.height)
        rightAreaView.frame = CGRect(x: halfWidth, y: 0, width: halfWidth, height: fullBounds.height)
    }

    // MARK: - 录制指示器

    private func setupRecordingIndicator() {
        recordingIndicatorView.wantsLayer = true
        recordingIndicatorView.layer?.cornerRadius = 8
        recordingIndicatorView.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.72).cgColor
        recordingIndicatorView.layer?.shadowColor = NSColor.black.cgColor
        recordingIndicatorView.layer?.shadowOpacity = 0.18
        recordingIndicatorView.layer?.shadowOffset = CGSize(width: 0, height: -2)
        recordingIndicatorView.layer?.shadowRadius = 8
        recordingIndicatorView.isHidden = true

        recordingIndicatorDotLayer.backgroundColor = NSColor.systemRed.cgColor
        recordingIndicatorDotLayer.cornerRadius = 4
        recordingIndicatorView.layer?.addSublayer(recordingIndicatorDotLayer)

        recordingIndicatorLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        recordingIndicatorLabel.textColor = .white
        recordingIndicatorLabel.alignment = .left
        recordingIndicatorLabel.lineBreakMode = .byTruncatingTail
        recordingIndicatorLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        recordingIndicatorView.addSubview(recordingIndicatorLabel)

        addSubview(recordingIndicatorView)
    }

    private func layoutRecordingIndicator() {
        guard !recordingIndicatorView.isHidden else { return }

        let horizontalPadding: CGFloat = 10
        let verticalPadding: CGFloat = 7
        let dotSize: CGFloat = 8
        let spacing: CGFloat = 8
        let labelSize = recordingIndicatorLabelSize()
        let width = min(
            bounds.width - 24,
            horizontalPadding * 2 + dotSize + spacing + labelSize.width
        )
        let height = max(28, verticalPadding * 2 + labelSize.height)
        let labelWidth = max(0, width - horizontalPadding * 2 - dotSize - spacing)

        recordingIndicatorView.frame = CGRect(
            x: 12,
            y: bounds.height - height - 12,
            width: width,
            height: height
        )

        recordingIndicatorDotLayer.frame = CGRect(
            x: horizontalPadding,
            y: (height - dotSize) / 2,
            width: dotSize,
            height: dotSize
        )
        recordingIndicatorLabel.frame = CGRect(
            x: horizontalPadding + dotSize + spacing,
            y: (height - labelSize.height) / 2,
            width: labelWidth,
            height: labelSize.height
        )
    }

    private func recordingIndicatorLabelSize() -> CGSize {
        let font = recordingIndicatorLabel.font ?? NSFont.systemFont(ofSize: 12, weight: .semibold)
        let attributes: [NSAttributedString.Key: Any] = [.font: font]
        let textSize = (recordingIndicatorLabel.stringValue as NSString).size(withAttributes: attributes)
        return CGSize(width: ceil(textSize.width) + 8, height: ceil(textSize.height))
    }

    private func startRecordingPulseAnimationIfNeeded() {
        guard recordingIndicatorDotLayer.animation(forKey: "recordingPulse") == nil else { return }

        let opacity = CABasicAnimation(keyPath: "opacity")
        opacity.fromValue = 0.95
        opacity.toValue = 0.45

        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = 1.0
        scale.toValue = 1.18

        let group = CAAnimationGroup()
        group.animations = [opacity, scale]
        group.duration = 1.4
        group.autoreverses = true
        group.repeatCount = .infinity
        group.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        recordingIndicatorDotLayer.add(group, forKey: "recordingPulse")
    }

    private func formatElapsedTime(_ seconds: Int) -> String {
        let clamped = max(0, seconds)
        let minutes = clamped / 60
        let remainingSeconds = clamped % 60
        return String(format: "%02d:%02d", minutes, remainingSeconds)
    }

    override func layout() {
        super.layout()
        updateAreaFrames()
        if !isInitialLayout {
            updatePanelFrames()
        }
        layoutRecordingIndicator()
    }

    override func mouseDown(with event: NSEvent) {
        super.mouseDown(with: event)
        let clickPoint = convert(event.locationInWindow, from: nil)
        if isNotesPanelVisible, !notesAreaView.frame.contains(clickPoint) {
            window?.makeFirstResponder(nil)
        }
    }
}
