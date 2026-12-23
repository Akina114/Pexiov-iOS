import SwiftUI
import UIKit
import PexiovCore

/// 阅读设置面板：翻页方式、字号、行距、段距、字体、字重、边距、缩进、注音、常亮。
@MainActor
struct NovelReaderSettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pexiovColors) private var colors
    @ObservedObject private var settings = NovelReaderSettings.shared

    private var style: ReaderStyle { settings.style }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    modeSection
                    textSection
                    layoutSection
                    switchesSection
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
            .background(colors.pageBackground)
            .navigationTitle(I18n.t("阅读设置"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(I18n.t("关闭")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(I18n.t("恢复默认")) {
                        settings.reset()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var modeSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle(I18n.t("翻页方式"))
            Picker(I18n.t("翻页方式"), selection: Binding(
                get: { style.paged },
                set: { value in settings.update { $0.paged = value } }
            )) {
                Text(I18n.t("左右翻页")).tag(true)
                Text(I18n.t("上下滚动")).tag(false)
            }
            .pickerStyle(.segmented)
        }
    }

    private var textSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(I18n.t("字号与行距"))
            HStack {
                Text(I18n.t("字号"))
                    .font(.system(size: 14))
                Spacer()
                Stepper(
                    "\(style.fontSize)",
                    value: Binding(
                        get: { style.fontSize },
                        set: { value in settings.update { $0.fontSize = value } }
                    ),
                    in: ReaderStyle.minFont...ReaderStyle.maxFont
                )
                .labelsHidden()
                Text("\(style.fontSize)")
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: 28, alignment: .trailing)
            }
            Picker(I18n.t("行距"), selection: Binding(
                get: { style.lineSpacing },
                set: { value in settings.update { $0.lineSpacing = value } }
            )) {
                Text(I18n.t("紧")).tag(1.6)
                Text(I18n.t("标准")).tag(1.9)
                Text(I18n.t("松")).tag(2.2)
            }
            .pickerStyle(.segmented)
            Picker(I18n.t("段距"), selection: Binding(
                get: { style.paragraphSpacing },
                set: { value in settings.update { $0.paragraphSpacing = value } }
            )) {
                Text(I18n.t("小")).tag(6)
                Text(I18n.t("中")).tag(12)
                Text(I18n.t("大")).tag(20)
            }
            .pickerStyle(.segmented)
            Picker(I18n.t("字体"), selection: Binding(
                get: { style.font },
                set: { value in settings.update { $0.font = value } }
            )) {
                ForEach(ReaderFont.allCases, id: \.self) { font in
                    Text(font.label).tag(font)
                }
            }
            .pickerStyle(.segmented)
            Picker(I18n.t("字重"), selection: Binding(
                get: { style.weight },
                set: { value in settings.update { $0.weight = value } }
            )) {
                Text(I18n.t("细")).tag(300)
                Text(I18n.t("常规")).tag(400)
                Text(I18n.t("中粗")).tag(500)
                Text(I18n.t("粗")).tag(700)
            }
            .pickerStyle(.segmented)
        }
    }

    private var layoutSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(I18n.t("边距"))
            HStack {
                Text(I18n.t("左右边距"))
                    .font(.system(size: 14))
                Spacer()
                Stepper(
                    "\(style.horizontalMargin)",
                    value: Binding(
                        get: { style.horizontalMargin },
                        set: { value in settings.update { $0.horizontalMargin = value } }
                    ),
                    in: ReaderStyle.minHorizontalMargin...ReaderStyle.maxHorizontalMargin
                )
                .labelsHidden()
                Text("\(style.horizontalMargin)")
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: 28, alignment: .trailing)
            }
            HStack {
                Text(I18n.t("上下边距"))
                    .font(.system(size: 14))
                Spacer()
                Stepper(
                    "\(style.verticalMargin)",
                    value: Binding(
                        get: { style.verticalMargin },
                        set: { value in settings.update { $0.verticalMargin = value } }
                    ),
                    in: ReaderStyle.minVerticalMargin...ReaderStyle.maxVerticalMargin
                )
                .labelsHidden()
                Text("\(style.verticalMargin)")
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: 28, alignment: .trailing)
            }
        }
    }

    private var switchesSection: some View {
        VStack(spacing: 0) {
            Toggle(I18n.t("段首缩进"), isOn: Binding(
                get: { style.indent },
                set: { value in settings.update { $0.indent = value } }
            ))
            .padding(.vertical, 8)
            Divider()
            Toggle(I18n.t("注音与着重号"), isOn: Binding(
                get: { style.showRuby },
                set: { value in settings.update { $0.showRuby = value } }
            ))
            .padding(.vertical, 8)
            Divider()
            Toggle(I18n.t("阅读时常亮"), isOn: Binding(
                get: { style.keepScreenOn },
                set: { value in settings.update { $0.keepScreenOn = value } }
            ))
            .padding(.vertical, 8)
        }
        .font(.system(size: 14))
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(colors.onSurfaceVariant)
    }
}
