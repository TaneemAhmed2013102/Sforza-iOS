//
//  PreviewDrawer.swift
//  Sforza
//
//  The live page at the bottom of the CV and letter editors: a handle to drag it up to half or most of the screen,
//  so the page and the fields are in view together and every change shows at once.
//

import SwiftUI

enum DrawerDetent: CaseIterable {
    case collapsed, half, full

    func height(in container: CGFloat) -> CGFloat {
        switch self {
        case .collapsed: 64
        case .half: container * 0.48
        case .full: container * 0.86
        }
    }
}

/// Shows the drawer under the view it is attached to; the view keeps the space above it.
struct PreviewDrawerModifier<Page: View>: ViewModifier {
    @Binding var detent: DrawerDetent
    let title: String
    let pdf: URL?
    @ViewBuilder var page: () -> Page

    @State private var containerHeight: CGFloat = 800

    func body(content: Content) -> some View {
        content
            // The fields above make room only once the drawer settles, never while it is dragged, so nothing
            // but the drawer itself moves under the finger.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Color.clear.frame(height: detent.height(in: containerHeight))
            }
            .overlay(alignment: .bottom) {
                PreviewDrawer(detent: $detent, containerHeight: containerHeight, title: title, pdf: pdf, page: page)
                    .ignoresSafeArea(.keyboard)
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { containerHeight = $0 }
    }
}

extension View {
    func previewDrawer<Page: View>(detent: Binding<DrawerDetent>, title: String, pdf: URL?, @ViewBuilder page: @escaping () -> Page) -> some View {
        modifier(PreviewDrawerModifier(detent: detent, title: title, pdf: pdf, page: page))
    }
}

private struct PreviewDrawer<Page: View>: View {
    @Binding var detent: DrawerDetent
    let containerHeight: CGFloat
    let title: String
    let pdf: URL?
    @ViewBuilder var page: () -> Page

    @Environment(\.theme) private var theme
    /// How far the finger has moved the drawer (up is negative).
    @State private var drag: CGFloat = 0

    private static var settle: Animation { .spring(response: 0.38, dampingFraction: 0.86) }

    private var full: CGFloat { DrawerDetent.full.height(in: containerHeight) }
    private var collapsed: CGFloat { DrawerDetent.collapsed.height(in: containerHeight) }

    /// The visible height, with a soft resistance past the ends.
    private var visible: CGFloat {
        let raw = detent.height(in: containerHeight) - drag
        if raw > full { return full + (raw - full) * 0.25 }
        if raw < collapsed { return collapsed - (collapsed - raw) * 0.25 }
        return raw
    }

    var body: some View {
        VStack(spacing: 0) {
            header
                .contentShape(.rect)
                .gesture(dragGesture)
                .onTapGesture {
                    withAnimation(Self.settle) { detent = detent == .collapsed ? .half : .collapsed }
                }
            // The page stays in place at every height; only the drawer slides, which keeps the drag smooth.
            PagePreview { page() }
                .clipShape(.rect(cornerRadius: 12))
                .padding(.horizontal, 8)
                .padding(.bottom, 8)
                .opacity(visible > collapsed + 24 ? 1 : 0)
                .allowsHitTesting(detent != .collapsed)
        }
        .frame(height: full + 40, alignment: .top)
        .frame(maxWidth: .infinity)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 22, topTrailingRadius: 22)
                .fill(.regularMaterial)
                .overlay(UnevenRoundedRectangle(topLeadingRadius: 22, topTrailingRadius: 22).strokeBorder(theme.border))
                .shadow(color: .black.opacity(0.18), radius: 14, y: -2)
                .ignoresSafeArea(edges: .bottom)
        }
        // Slide, don't resize: the drawer is always full height and moves down out of view.
        .offset(y: full - visible)
        .frame(height: full, alignment: .top)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .allowsHitTesting(true)
        .compositingGroup()
    }

    private var header: some View {
        VStack(spacing: 6) {
            Capsule()
                .fill(theme.mutedForeground.opacity(0.5))
                .frame(width: 38, height: 5)
                .padding(.top, 7)
            HStack {
                Label(title, systemImage: "doc.richtext")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if let pdf {
                    ShareLink(item: pdf) {
                        Label("PDF", systemImage: "square.and.arrow.up")
                            .font(.subheadline)
                    }
                }
                Button {
                    withAnimation(Self.settle) { detent = detent == .full ? .collapsed : (detent == .collapsed ? .half : .full) }
                } label: {
                    Image(systemName: detent == .full ? "chevron.down" : "chevron.up")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 30, height: 30)
                }
                .accessibilityLabel(detent == .full ? "Lower the preview" : "Raise the preview")
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
        .accessibilityElement(children: .contain)
        .accessibilityHint("Drag up to see the page while you edit")
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .global)
            .onChanged { value in
                // Follows the finger exactly, without animation.
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) { drag = value.translation.height }
            }
            .onEnded { value in
                // Where the drawer would come to rest with the finger's speed, then the nearest stop.
                let projected = detent.height(in: containerHeight) - value.predictedEndTranslation.height
                let nearest = DrawerDetent.allCases.min {
                    abs($0.height(in: containerHeight) - projected) < abs($1.height(in: containerHeight) - projected)
                } ?? .collapsed
                // The spring starts from where the finger let go, so there is no jump.
                withAnimation(Self.settle) {
                    detent = nearest
                    drag = 0
                }
            }
    }
}

/// The CV being edited, shared with the section and entry screens so their drawer shows the same live page.
@Observable
final class CVLivePreview {
    let resume: ResumeDocument
    var lang: Lang
    var content: ResumeContent
    var detent: DrawerDetent = .collapsed
    var pdf: URL?

    init(resume: ResumeDocument, lang: Lang, content: ResumeContent) {
        self.resume = resume
        self.lang = lang
        self.content = content
    }

    var title: String { "Live preview · \(lang.short)" }
}

extension EnvironmentValues {
    @Entry var cvLivePreview: CVLivePreview?
}

/// Adds the CV drawer when a CV is being edited higher up (section and entry screens).
struct CVPreviewDrawer: ViewModifier {
    @Environment(\.cvLivePreview) private var live

    func body(content: Content) -> some View {
        if let live {
            @Bindable var live = live
            content.previewDrawer(detent: $live.detent, title: live.title, pdf: live.pdf) {
                ResumePageView(resume: live.resume, lang: live.lang, content: live.content)
            }
        } else {
            content
        }
    }
}
