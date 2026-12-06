//
//  Helpers.swift
//  Sforza
//

import CoreImage
import SwiftUI
import UIKit

extension Color {
    /// A colour from "#rrggbb".
    nonisolated init(hex: String) {
        let digits = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        let value = UInt64(digits, radix: 16) ?? 0
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }

    /// "#rrggbb" of this colour.
    var hex: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        let clamp = { (v: CGFloat) in Int((max(0, min(1, v)) * 255).rounded()) }
        return String(format: "#%02x%02x%02x", clamp(r), clamp(g), clamp(b))
    }
}

/// A binding that edits a "#rrggbb" string through a `Color`.
func hexBinding(_ hex: Binding<String>) -> Binding<Color> {
    Binding(get: { Color(hex: hex.wrappedValue) }, set: { hex.wrappedValue = $0.hex })
}

/// A binding that shows an optional value through a fallback and writes it back as set.
func optionalBinding<T>(_ value: Binding<T?>, fallback: T) -> Binding<T> {
    Binding(get: { value.wrappedValue ?? fallback }, set: { value.wrappedValue = $0 })
}

extension Date {
    /// "12 Sep", or "12 Sep 2025" outside the current year.
    var shortLabel: String {
        let sameYear = Calendar.current.isDate(self, equalTo: .now, toGranularity: .year)
        return sameYear ? formatted(.dateTime.day().month(.abbreviated)) : formatted(.dateTime.day().month(.abbreviated).year())
    }

    /// Days from today (negative = past).
    var daysFromToday: Int {
        let calendar = Calendar.current
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: .now), to: calendar.startOfDay(for: self)).day ?? 0
    }
}

/// Markdown of one line, bold and italics kept.
func inlineMarkdown(_ text: String) -> AttributedString {
    (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
}

/// A simple left-to-right wrapping layout for chips and contact lines.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6
    var lineSpacing: CGFloat = 4
    var alignment: HorizontalAlignment = .leading

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(for: subviews, width: proposal.width ?? .infinity)
        let height = rows.reduce(0) { $0 + $1.height } + CGFloat(max(0, rows.count - 1)) * lineSpacing
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(for: subviews, width: bounds.width) {
            var x = alignment == .center ? bounds.minX + (bounds.width - row.width) / 2 : bounds.minX
            for index in row.indices {
                let size = fittedSize(subviews[index], width: bounds.width)
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + lineSpacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func rows(for subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for index in subviews.indices {
            let size = fittedSize(subviews[index], width: width)
            let added = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            if added > width, !row.indices.isEmpty {
                rows.append(row)
                row = Row()
            }
            row.width = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
        }
        if !row.indices.isEmpty { rows.append(row) }
        return rows
    }

    /// A subview's natural size, narrowed to the available width when it is wider (it then truncates or wraps).
    private func fittedSize(_ subview: LayoutSubview, width: CGFloat) -> CGSize {
        let natural = subview.sizeThatFits(.unspecified)
        guard width.isFinite, natural.width > width else { return natural }
        return subview.sizeThatFits(ProposedViewSize(width: width, height: nil))
    }
}

/// Renders an A4 view (595 pt wide) into a PDF, cut into pages, and returns the file.
@MainActor
func renderPDF<Content: View>(_ content: Content, fileName: String) -> URL? {
    let pageSize = CGSize(width: 595, height: 842)
    let renderer = ImageRenderer(content: content.frame(width: pageSize.width))
    renderer.proposedSize = ProposedViewSize(width: pageSize.width, height: nil)
    let safeName = fileName.replacing(/[\/\\:?*"<>|]/, with: "-")
    let url = URL.temporaryDirectory.appending(path: "\(safeName).pdf")
    var result: URL?
    renderer.render { size, draw in
        var box = CGRect(origin: .zero, size: pageSize)
        guard let pdf = CGContext(url as CFURL, mediaBox: &box, nil) else { return }
        let pages = max(1, Int((size.height / pageSize.height).rounded(.up)))
        for page in 0..<pages {
            pdf.beginPDFPage(nil)
            // PDF space starts at the bottom; shift so that this page's slice of the content is in view.
            pdf.translateBy(x: 0, y: pageSize.height - size.height + CGFloat(page) * pageSize.height)
            draw(pdf)
            pdf.endPDFPage()
        }
        pdf.closePDF()
        result = url
    }
    return result
}

/// An image scaled down so its longer side is at most `maxSide` pixels, as PNG (logos) or JPEG (photos).
func fitImage(_ data: Data, maxSide: CGFloat, jpeg: Bool = false) -> Data? {
    guard let image = UIImage(data: data) else { return nil }
    let scale = min(1, maxSide / max(image.size.width, image.size.height))
    let size = CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
        image.draw(in: CGRect(origin: .zero, size: size))
    }
    return jpeg ? resized.jpegData(compressionQuality: 0.85) : resized.pngData()
}

/// A company logo, or the first letter of its name on a tinted square.
struct LogoView: View {
    let data: Data?
    let name: String
    var size: CGFloat = 40

    /// A tint that stays the same for a name across launches (unlike `hashValue`).
    private var hue: Double {
        Double(name.unicodeScalars.reduce(0) { ($0 * 31 + Int($1.value)) % 360 }) / 360
    }

    var body: some View {
        Group {
            if let data, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .padding(size * 0.08)
                    .background(.white)
            } else {
                Text(String(name.trimmingCharacters(in: .whitespaces).prefix(1)).uppercased())
                    .font(.system(size: size * 0.45, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(hue: hue, saturation: 0.45, brightness: 0.7).gradient)
            }
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: size * 0.22))
        .overlay(RoundedRectangle(cornerRadius: size * 0.22).strokeBorder(.quaternary))
    }
}

/// A ring that fills as far as a 0–100 score, red to green.
struct ScoreRing: View {
    let value: Int
    var size: CGFloat = 36
    var lineWidth: CGFloat = 3.5

    var body: some View {
        ZStack {
            Circle().stroke(.quaternary, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: Double(max(0, min(100, value))) / 100)
                .stroke(KnowledgeScore.color(for: value), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(value)")
                .font(.system(size: size * 0.34, weight: .semibold, design: .rounded))
                .monospacedDigit()
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel("Score \(value) of 100")
    }
}

/// Hides the keyboard when the user taps anywhere outside a text field, everywhere in the app (sheets included).
@MainActor
enum KeyboardDismissal {
    private final class Delegate: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            // Taps in a field (to move the cursor) and in web pages (the AI chat) keep the keyboard.
            var view = touch.view
            while let current = view {
                if current is UITextField || current is UITextView || current is UISearchBar { return false }
                if String(describing: type(of: current)).hasPrefix("WK") { return false }
                view = current.superview
            }
            return true
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            true
        }
    }

    private static let delegate = Delegate()
    private static var installed = Set<ObjectIdentifier>()

    static func install() {
        for window in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).flatMap(\.windows) {
            guard !installed.contains(ObjectIdentifier(window)) else { continue }
            let tap = UITapGestureRecognizer(target: window, action: #selector(UIView.endEditing(_:)))
            // The tap still reaches buttons and rows; it only also closes the keyboard.
            tap.cancelsTouchesInView = false
            tap.delegate = delegate
            window.addGestureRecognizer(tap)
            installed.insert(ObjectIdentifier(window))
        }
    }

    static func dismiss() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

/// A "Done" key above the keyboard and dragging the list down to hide it.
struct KeyboardDoneBar: ViewModifier {
    func body(content: Content) -> some View {
        content
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { KeyboardDismissal.dismiss() }
                        .fontWeight(.semibold)
                }
            }
    }
}

/// A photo of a handwritten signature as ink on a transparent background, so it sits on any page colour.
func signatureCutout(_ data: Data, maxWidth: CGFloat = 900) -> Data? {
    guard let source = UIImage(data: data), var image = CIImage(image: source) else { return nil }
    let scale = min(1, maxWidth / image.extent.width)
    image = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
    // Ink becomes opaque, paper transparent: grey, stretch the contrast, invert, then use brightness as alpha.
    let grey = image.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0, kCIInputContrastKey: 2.2, kCIInputBrightnessKey: 0.08])
    let mask = grey.applyingFilter("CIColorInvert").applyingFilter("CIMaskToAlpha")
    let ink = CIImage(color: CIColor(red: 0.08, green: 0.1, blue: 0.22)).cropped(to: image.extent)
    let clear = CIImage(color: .clear).cropped(to: image.extent)
    let result = ink.applyingFilter("CIBlendWithAlphaMask", parameters: [kCIInputBackgroundImageKey: clear, kCIInputMaskImageKey: mask])
    let context = CIContext()
    guard let cgImage = context.createCGImage(result, from: result.extent) else { return nil }
    return UIImage(cgImage: cgImage).pngData()
}
