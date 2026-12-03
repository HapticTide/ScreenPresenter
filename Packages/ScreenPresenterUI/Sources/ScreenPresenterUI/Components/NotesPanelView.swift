//
//  NotesPanelView.swift
//  ScreenPresenter
//
//  Created by Sun on 2026/12/3.
//
//  纯文本便签面板
//  用于演示/走查过程中的旁路提词与临时记录，内容自动持久化到 UserDefaults
//

import AppKit
import ScreenPresenterCore

// MARK: - 纯文本便签面板

final class NotesPanelView: NSView {
    // MARK: - UI 组件

    private let cardView = NSView()
    private let headerView = NSView()
    private let headerIconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: L10n.notes.title)
    private let clearButton = NSButton()
    private let closeButton = NSButton()
    private let dividerView = NSView()
    private let scrollView = NSScrollView()
    private let textView = NSTextView()
    private let placeholderLabel = NSTextField(labelWithString: L10n.notes.placeholder)

    // MARK: - 回调

    var onCloseRequested: (() -> Void)?

    // MARK: - 属性

    private var saveWorkItem: DispatchWorkItem?
    private let bodyFont = NSFont.systemFont(ofSize: 13.5, weight: .regular)

    var text: String {
        get { textView.string }
        set {
            guard textView.string != newValue else { return }
            textView.string = newValue
            updateEmptyStateUI()
        }
    }

    // MARK: - 初始化

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupUI()
        loadSavedContent()
        applyAppearance()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupUI()
        loadSavedContent()
        applyAppearance()
    }

    deinit {
        saveWorkItem?.cancel()
        persistImmediately()
    }

    // MARK: - 外观自适应

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyAppearance()
    }

    private func applyAppearance() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua

            // 卡片底色与边框：与主窗口/偏好设置卡片保持同一原生 macOS 层次
            cardView.layer?.backgroundColor = (
                isDark
                    ? NSColor.controlBackgroundColor.withAlphaComponent(0.72)
                    : NSColor.textBackgroundColor
            ).cgColor
            cardView.layer?.borderColor = NSColor.separatorColor.withAlphaComponent(isDark ? 0.45 : 0.65).cgColor

            // 外层柔和阴影
            layer?.shadowColor = NSColor.black.cgColor
            layer?.shadowOpacity = isDark ? 0.35 : 0.08
            layer?.shadowRadius = isDark ? 12 : 8
            layer?.shadowOffset = CGSize(width: 0, height: -2)

            dividerView.layer?.backgroundColor = NSColor.separatorColor.withAlphaComponent(0.35).cgColor
            headerIconView.contentTintColor = .secondaryLabelColor
            clearButton.contentTintColor = .secondaryLabelColor
            closeButton.contentTintColor = .secondaryLabelColor
            textView.textColor = .labelColor
            placeholderLabel.textColor = .placeholderTextColor
        }
    }

    // MARK: - 公开方法

    func focusTextView() {
        window?.makeFirstResponder(textView)
    }

    func updateLocalizedTexts() {
        titleLabel.stringValue = L10n.notes.title
        placeholderLabel.stringValue = L10n.notes.placeholder
        clearButton.toolTip = L10n.notes.clearTooltip
        closeButton.toolTip = L10n.notes.closeTooltip
    }

    // MARK: - UI 设置

    private func setupUI() {
        wantsLayer = true
        layer?.masksToBounds = false

        cardView.wantsLayer = true
        cardView.layer?.cornerRadius = 12
        cardView.layer?.cornerCurve = .continuous
        cardView.layer?.masksToBounds = true
        cardView.layer?.borderWidth = 1
        addSubview(cardView)

        cardView.addSubview(headerView)

        let iconConfig = NSImage.SymbolConfiguration(pointSize: 12, weight: .medium)
        headerIconView.image = NSImage(systemSymbolName: "note.text", accessibilityDescription: nil)?
            .withSymbolConfiguration(iconConfig)
        headerView.addSubview(headerIconView)

        titleLabel.font = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
        titleLabel.textColor = .labelColor
        headerView.addSubview(titleLabel)

        let actionIconConfig = NSImage.SymbolConfiguration(pointSize: 11.5, weight: .medium)

        clearButton.bezelStyle = .texturedRounded
        clearButton.isBordered = false
        clearButton.image = NSImage(systemSymbolName: "trash", accessibilityDescription: L10n.notes.clearTooltip)?
            .withSymbolConfiguration(actionIconConfig)
        clearButton.toolTip = L10n.notes.clearTooltip
        clearButton.target = self
        clearButton.action = #selector(handleClearTapped)
        headerView.addSubview(clearButton)

        closeButton.bezelStyle = .texturedRounded
        closeButton.isBordered = false
        closeButton.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: L10n.notes.closeTooltip)?
            .withSymbolConfiguration(actionIconConfig)
        closeButton.toolTip = L10n.notes.closeTooltip
        closeButton.target = self
        closeButton.action = #selector(handleCloseTapped)
        headerView.addSubview(closeButton)

        dividerView.wantsLayer = true
        cardView.addSubview(dividerView)

        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        cardView.addSubview(scrollView)

        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = 4

        textView.isRichText = false
        textView.importsGraphics = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.allowsUndo = true
        textView.drawsBackground = false
        textView.font = bodyFont
        textView.defaultParagraphStyle = paragraphStyle
        textView.typingAttributes = [
            .font: bodyFont,
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraphStyle,
        ]
        textView.insertionPointColor = .appAccent
        textView.textContainerInset = NSSize(width: 14, height: 14)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        textView.delegate = self

        scrollView.documentView = textView

        placeholderLabel.font = bodyFont
        placeholderLabel.textColor = .placeholderTextColor
        placeholderLabel.isSelectable = false
        placeholderLabel.lineBreakMode = .byTruncatingTail
        cardView.addSubview(placeholderLabel)
    }

    override func layout() {
        super.layout()
        guard bounds.width > 0, bounds.height > 0 else { return }

        cardView.frame = bounds

        let headerHeight: CGFloat = 36
        let dividerHeight: CGFloat = 1
        let width = cardView.bounds.width
        let height = cardView.bounds.height

        headerView.frame = CGRect(
            x: 0,
            y: max(0, height - headerHeight),
            width: width,
            height: min(headerHeight, height)
        )

        let iconSize: CGFloat = 14
        headerIconView.frame = CGRect(
            x: 14,
            y: (headerView.bounds.height - iconSize) / 2,
            width: iconSize,
            height: iconSize
        )

        let buttonSize: CGFloat = 24
        let buttonY = (headerView.bounds.height - buttonSize) / 2
        closeButton.frame = CGRect(
            x: max(0, width - 10 - buttonSize),
            y: buttonY,
            width: buttonSize,
            height: buttonSize
        )
        clearButton.frame = CGRect(
            x: max(0, closeButton.frame.minX - 4 - buttonSize),
            y: buttonY,
            width: buttonSize,
            height: buttonSize
        )

        titleLabel.sizeToFit()
        let titleX = headerIconView.frame.maxX + 6
        let titleMaxWidth = max(0, clearButton.frame.minX - titleX - 8)
        let titleHeight = titleLabel.frame.height
        titleLabel.frame = CGRect(
            x: titleX,
            y: (headerView.bounds.height - titleHeight) / 2,
            width: min(titleLabel.frame.width, titleMaxWidth),
            height: titleHeight
        )

        let dividerY = max(0, headerView.frame.minY - dividerHeight)
        dividerView.frame = CGRect(x: 0, y: dividerY, width: width, height: dividerHeight)

        let scrollHeight = max(0, dividerY)
        scrollView.frame = CGRect(x: 0, y: 0, width: width, height: scrollHeight)

        placeholderLabel.sizeToFit()
        let placeholderHeight = placeholderLabel.frame.height
        let placeholderWidth = max(0, width - 33)
        placeholderLabel.frame = CGRect(
            x: 19,
            y: max(0, dividerY - 14 - placeholderHeight),
            width: placeholderWidth,
            height: placeholderHeight
        )
    }

    // MARK: - 持久化

    private func loadSavedContent() {
        textView.string = UserPreferences.shared.notesContent
        updateEmptyStateUI()
    }

    private func scheduleSave() {
        saveWorkItem?.cancel()
        let content = textView.string
        let workItem = DispatchWorkItem {
            UserPreferences.shared.notesContent = content
        }
        saveWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: workItem)
    }

    private func persistImmediately() {
        UserPreferences.shared.notesContent = textView.string
    }

    private func updateEmptyStateUI() {
        let isEmpty = textView.string.isEmpty
        clearButton.isHidden = isEmpty
        placeholderLabel.isHidden = !isEmpty
    }

    // MARK: - Actions

    @objc
    private func handleClearTapped() {
        textView.string = ""
        persistImmediately()
        updateEmptyStateUI()
        focusTextView()
    }

    @objc
    private func handleCloseTapped() {
        persistImmediately()
        onCloseRequested?()
    }
}

// MARK: - NSTextViewDelegate

extension NotesPanelView: NSTextViewDelegate {
    func textDidChange(_: Notification) {
        updateEmptyStateUI()
        scheduleSave()
    }
}
