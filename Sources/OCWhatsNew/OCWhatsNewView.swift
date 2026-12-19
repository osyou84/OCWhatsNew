//
//  OCWhatsNewView.swift
//  OCWhatsNew
//

// ページ送り TabView (.page スタイル) は AppKit (macOS) には存在しないため、
// 対応プラットフォームのみでビルドする
#if os(iOS) || os(tvOS) || os(watchOS) || os(visionOS)

import SwiftUI

// MARK: - whatsNewSheet モディファイア

public extension View {
    /// 未読の What's New があれば、この View の表示時に自動でシート表示する。
    ///
    /// 事前に `OCWhatsNew.configure(items:)` でカタログを登録しておくこと。
    /// 表示判定・初回起動の既読化・確定時の既読記録はすべてライブラリ側が処理する。
    ///
    /// ```swift
    /// MainView()
    ///     .whatsNewSheet(
    ///         title: "WhatsNew Title",
    ///         nextButton: "WhatsNew Next",
    ///         startButton: "WhatsNew Start"
    ///     )
    /// ```
    func whatsNewSheet(
        title: LocalizedStringKey = "What's New",
        nextButton: LocalizedStringKey = "Next",
        startButton: LocalizedStringKey = "Continue",
        style: OCWhatsNewStyle = OCWhatsNewStyle()
    ) -> some View {
        modifier(OCWhatsNewSheetModifier(
            title: title,
            nextButton: nextButton,
            startButton: startButton,
            style: style
        ))
    }
}

/// `.sheet(item:)` でデータとともに原子的に提示するためのラッパー。
/// isPresented ＋別 State だと提示時に空配列を読み取ることがあるため item 方式にする
private struct OCWhatsNewPresentation: Identifiable {
    let id = UUID()
    let items: [OCWhatsNewItem]
}

private struct OCWhatsNewSheetModifier: ViewModifier {
    let title: LocalizedStringKey
    let nextButton: LocalizedStringKey
    let startButton: LocalizedStringKey
    let style: OCWhatsNewStyle

    @State private var presentation: OCWhatsNewPresentation?
    @State private var didCheck = false

    func body(content: Content) -> some View {
        content
            .onAppear {
                // onAppear は再表示などで複数回呼ばれうるため、判定は一度だけ行う
                guard !didCheck else { return }
                didCheck = true
                let items = OCWhatsNew.takeItemsToPresent()
                guard !items.isEmpty else { return }
                presentation = OCWhatsNewPresentation(items: items)
            }
            .sheet(item: $presentation) { presentation in
                OCWhatsNewView(
                    items: presentation.items,
                    title: title,
                    nextButton: nextButton,
                    startButton: startButton,
                    style: style,
                    dismiss: { self.presentation = nil }
                )
            }
    }
}

// MARK: - OCWhatsNewView

/// 新機能を紹介するシート本体。`whatsNewSheet` モディファイア経由でのみ生成される。
/// 各ページのトグル選択と既読バージョンは、最終ページのボタン確定時に保存される
struct OCWhatsNewView: View {
    @StateObject private var viewModel = OCWhatsNewViewModel()
    let items: [OCWhatsNewItem]
    let title: LocalizedStringKey
    let nextButton: LocalizedStringKey
    let startButton: LocalizedStringKey
    let style: OCWhatsNewStyle
    let dismiss: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $viewModel.currentIndex) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    pageView(item)
                        .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            VStack(spacing: 20) {
                if items.count > 1 {
                    GeometryReader { geometry in
                        Capsule()
                            .fill(style.foregroundColor.opacity(0.25))
                            .overlay(alignment: .leading) {
                                Capsule()
                                    .fill(style.foregroundColor)
                                    .frame(width: geometry.size.width * CGFloat(viewModel.currentIndex + 1) / CGFloat(items.count))
                            }
                    }
                    .frame(height: 4)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("\(viewModel.currentIndex + 1) / \(items.count)"))
                    .accessibilityAdjustableAction { direction in
                        switch direction {
                        case .increment:
                            viewModel.currentIndex = min(viewModel.currentIndex + 1, items.count - 1)
                        case .decrement:
                            viewModel.currentIndex = max(viewModel.currentIndex - 1, 0)
                        @unknown default: break
                        }
                    }
                }
                bottomButton
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)
            .padding(.bottom, 20)
            .frame(maxWidth: 600)
        }
        .background(style.background)
        .interactiveDismissDisabled()
        .onAppear { viewModel.prepare(items: items) }
    }

    private var titleView: some View {
        Text(title)
            .font(style.titleFont)
            .foregroundStyle(style.foregroundColor)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(maxWidth: 552)
    }

    private func pageView(_ item: OCWhatsNewItem) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                titleView
                    .padding(.top, titleTopInset)
                ZStack {
                    RoundedRectangle(cornerRadius: 32, style: .continuous)
                        .fill(style.foregroundColor.opacity(0.1))
                    Circle()
                        .stroke(style.accentColor.opacity(0.65), lineWidth: 18)
                        .frame(width: illustrationRingSize, height: illustrationRingSize)
                    Circle()
                        .fill(style.foregroundColor.opacity(0.14))
                        .frame(width: illustrationCircleSize, height: illustrationCircleSize)
                    Image(systemName: item.iconSystemName)
                        .font(.system(size: illustrationIconSize, weight: .medium))
                        .foregroundStyle(style.foregroundColor)
                        .accessibilityHidden(true)
                }
                #if os(watchOS)
                .frame(height: 110)
                #else
                .frame(height: 160)
                #endif

                VStack(alignment: .leading, spacing: 12) {
                    Text(LocalizedStringKey(item.title))
                        .font(style.headlineFont)
                        .foregroundStyle(style.foregroundColor)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(LocalizedStringKey(item.detail))
                        .font(style.bodyFont)
                        .foregroundStyle(style.secondaryForegroundColor)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let note = item.note {
                    Text(LocalizedStringKey(note))
                        .font(style.captionFont)
                        .foregroundStyle(style.secondaryForegroundColor)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.leading, 14)
                        .overlay(alignment: .leading) {
                            Capsule().fill(style.foregroundColor.opacity(0.45)).frame(width: 3)
                        }
                }

                if let toggle = item.toggle {
                    Toggle(isOn: viewModel.toggleBinding(for: item.id)) {
                        Text(LocalizedStringKey(toggle.title))
                            .font(style.bodyFont)
                            .foregroundStyle(style.foregroundColor)
                    }
                    .tint(style.accentColor)
                    .padding(18)
                    .background(style.foregroundColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
            }
            .frame(maxWidth: 552, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            .padding(.bottom, 16)
        }
    }

    #if os(watchOS)
    private let titleTopInset: CGFloat = 4
    private let illustrationRingSize: CGFloat = 72
    private let illustrationCircleSize: CGFloat = 54
    private let illustrationIconSize: CGFloat = 28
    #else
    private let titleTopInset: CGFloat = 36
    private let illustrationRingSize: CGFloat = 132
    private let illustrationCircleSize: CGFloat = 108
    private let illustrationIconSize: CGFloat = 52
    #endif

    private var bottomButton: some View {
        Button {
            if viewModel.isLastPage(pageCount: items.count) {
                viewModel.commit(items: items, store: OCWhatsNew.store)
                dismiss()
            } else {
                withAnimation { viewModel.advance(pageCount: items.count) }
            }
        } label: {
            Text(viewModel.isLastPage(pageCount: items.count) ? startButton : nextButton)
                .font(style.headlineFont)
                .foregroundStyle(style.accentColor)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(style.foregroundColor, in: RoundedRectangle(cornerRadius: 16))
        }
    }
}

#if DEBUG
/// プレビュー専用。トグルの状態を `@Sendable` クロージャ越しに保持するための箱
private final class OCWhatsNewPreviewToggleBox: @unchecked Sendable {
    var isEnabled = true
}

#Preview {
    let toggleBox = OCWhatsNewPreviewToggleBox()
    return Text("")
        .sheet(isPresented: .constant(true)) {
            OCWhatsNewView(
                items: [
                    OCWhatsNewItem(
                        version: "1.1.0",
                        iconSystemName: "flag.checkered",
                        title: "New Feature",
                        detail: "Describe the new feature here.",
                        note: "Optional supplementary note.",
                        toggle: OCWhatsNewToggle(
                            title: "Enable this feature",
                            get: { [toggleBox] in toggleBox.isEnabled },
                            set: { [toggleBox] in toggleBox.isEnabled = $0 }
                        )
                    ),
                    OCWhatsNewItem(
                        version: "1.1.0",
                        iconSystemName: "flag.checkered",
                        title: "New Feature",
                        detail: "Describe the new feature here.",
                        note: "Optional supplementary note.",
                        toggle: OCWhatsNewToggle(
                            title: "Enable this feature",
                            get: { [toggleBox] in toggleBox.isEnabled },
                            set: { [toggleBox] in toggleBox.isEnabled = $0 }
                        )
                    )
                ],
                title: "What's New",
                nextButton: "Next",
                startButton: "Continue",
                style: OCWhatsNewStyle(),
                dismiss: {}
            )
        }
}
#endif

#endif
