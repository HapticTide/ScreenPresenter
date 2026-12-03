//
//  SettingsSliderRow.swift
//  ScreenPresenterUI
//
//  Created by Sun on 2026/12/3.
//
//  设置表单用带数值显示与范围边界的滑块行
//

import SwiftUI

struct SettingsSliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double?
    var valueText: ((Double) -> String)?
    let boundsText: (Double) -> String

    var body: some View {
        LabeledContent {
            if let step {
                Slider(value: $value, in: range, step: step) {} minimumValueLabel: {
                    boundsLabel(range.lowerBound)
                } maximumValueLabel: {
                    boundsLabel(range.upperBound)
                }
            } else {
                Slider(value: $value, in: range) {} minimumValueLabel: {
                    boundsLabel(range.lowerBound)
                } maximumValueLabel: {
                    boundsLabel(range.upperBound)
                }
            }
        } label: {
            Text(title)
            if let valueText {
                Text(valueText(value))
                    .monospacedDigit()
            }
        }
    }

    private func boundsLabel(_ bound: Double) -> some View {
        Text(boundsText(bound))
            .font(.subheadline)
            .foregroundStyle(.secondary)
    }
}
