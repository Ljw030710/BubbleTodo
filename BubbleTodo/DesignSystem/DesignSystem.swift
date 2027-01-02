import SwiftUI

extension Color {
    static let brandAccent = Color("AccentColor")
    static let primaryButtonFill = Color("PrimaryButtonFill")
    static let brandCream = Color("BrandCream")
    static let brandYellow = Color("BrandYellow")
    static let accentCyan = Color("AccentCyan")
    /// Decorative fills only. Text and links use `brandAccent`.
    static let accentPurple = Color("AccentPurple")
    static let brandOrange = Color("BrandOrange")
    static let successGreen = Color("SuccessGreen")

    static let bubbleInk = Color("BubbleInk")
    static let bubbleOnYellow = Color("BubbleOnYellow")
    static let bubbleMuted = Color("BubbleMuted")
    static let bubbleTertiary = Color("BubbleTertiary")
    static let bubbleSurface = Color("BubbleSurface")
    static let bubbleField = Color("BubbleField")
    static let bubbleLine = Color("BubbleLine")
    /// Orange dark enough for text. `brandOrange` is for icons and tints only.
    static let bubbleWarning = Color("BubbleWarning")
    static let bubbleDanger = Color("BubbleDanger")
    static let completedGray = Color("CompletedGray")
    static let welcomeCoral = Color("WelcomeCoral")
}

enum BubbleLayout {
    static let pagePadding: CGFloat = 20
    static let cardRadius: CGFloat = 18
    static let controlRadius: CGFloat = 14
    static let primaryHeight: CGFloat = 54
}

struct PrimaryActionButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.bold))
            .foregroundStyle(Color.bubbleOnYellow.opacity(isEnabled ? 1 : 0.45))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: BubbleLayout.primaryHeight)
            .padding(.horizontal, 18)
            .background {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.primaryButtonFill.opacity(isEnabled ? (configuration.isPressed ? 0.82 : 1) : 0.42))
                    .shadow(
                        color: Color.brandOrange.opacity(isEnabled ? 0.28 : 0),
                        radius: configuration.isPressed ? 1 : 0,
                        y: configuration.isPressed ? 1 : 4
                    )
            }
            .offset(y: configuration.isPressed ? 2 : 0)
            .scaleEffect(reduceMotion ? 1 : (configuration.isPressed ? 0.985 : 1))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

struct SecondaryActionButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.bubbleInk.opacity(isEnabled ? 1 : 0.42))
            .frame(minHeight: 46)
            .padding(.horizontal, 16)
            .background {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.bubbleSurface.opacity(configuration.isPressed ? 0.76 : 1))
                    .shadow(color: Color.bubbleInk.opacity(0.07), radius: 5, y: 3)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.bubbleLine.opacity(0.55), lineWidth: 1)
            }
            .scaleEffect(reduceMotion ? 1 : (configuration.isPressed ? 0.98 : 1))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct BrandCardModifier: ViewModifier {
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .bubbleSurface(cornerRadius: BubbleLayout.cardRadius)
            .overlay {
                RoundedRectangle(cornerRadius: BubbleLayout.cardRadius, style: .continuous)
                    .stroke(Color.bubbleLine.opacity(0.45), lineWidth: 1)
            }
    }
}

extension View {
    func brandCard(padding: CGFloat = 16) -> some View {
        modifier(BrandCardModifier(padding: padding))
    }

    /// The shadow belongs to the shape. Applied to the whole view it would also blur
    /// behind every text and field inside the card.
    func bubbleSurface(
        cornerRadius: CGFloat,
        shadowOpacity: Double = 0.09,
        shadowRadius: CGFloat = 7,
        shadowY: CGFloat = 4
    ) -> some View {
        background {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(Color.bubbleSurface)
                .shadow(color: Color.bubbleInk.opacity(shadowOpacity), radius: shadowRadius, y: shadowY)
        }
    }

    /// Top bars have a fixed width to share, so they stop growing where system bars do.
    func bubbleTopBar() -> some View {
        dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    /// Compact date pickers never wrap or shrink, so beyond this size they push the page
    /// wider than the screen.
    func bubbleDatePicker() -> some View {
        dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    func bubblePage() -> some View {
        foregroundStyle(Color.bubbleInk)
            .background(Color.brandCream.ignoresSafeArea())
    }
}

/// Side by side when it fits, stacked when large text or a narrow screen would clip it.
struct AdaptiveRow<Content: View>: View {
    var spacing: CGFloat = 12
    @ViewBuilder let content: Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: spacing) { content }
            VStack(alignment: .leading, spacing: spacing) { content }
        }
    }
}

struct BubblePill: View {
    let text: String
    let color: Color
    var foreground: Color = .bubbleInk

    var body: some View {
        Text(text)
            .font(.caption.weight(.bold))
            .foregroundStyle(foreground)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(color, in: Capsule())
            .fixedSize()
    }
}

struct BubbleBrandMark: View {
    var body: some View {
        HStack(spacing: 9) {
            ZStack {
                Circle().fill(Color.brandYellow)
                Circle().stroke(Color.bubbleOnYellow, lineWidth: 1.25)
                Image(systemName: "checkmark")
                    .font(.caption.weight(.black))
                    .foregroundStyle(Color.bubbleOnYellow)
            }
            .frame(width: 30, height: 30)

            Text("泡泡待办")
                .font(.subheadline)
                .fontWeight(.regular)
        }
        .accessibilityElement(children: .combine)
    }
}

struct BubbleMascotIllustration: View {
    var compact = false

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / 350, size.height / 185)
            let originX = (size.width - 350 * scale) / 2
            let originY = (size.height - 185 * scale) / 2

            func rect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
                CGRect(
                    x: originX + x * scale,
                    y: originY + y * scale,
                    width: width * scale,
                    height: height * scale
                )
            }

            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: originX + x * scale, y: originY + y * scale)
            }

            func line(from start: CGPoint, to end: CGPoint, width: CGFloat = 2) {
                var path = Path()
                path.move(to: start)
                path.addLine(to: end)
                context.stroke(path, with: .color(.bubbleInk), lineWidth: width * scale)
            }

            // Arms, connectors and legs are drawn first so they sit behind the body.
            line(from: point(91, 84), to: point(130, 101))
            line(from: point(219, 102), to: point(250, 88))
            line(from: point(162, 143), to: point(155, 173))
            line(from: point(191, 143), to: point(199, 173))

            let bubble = Path(roundedRect: rect(20, 49, 72, 62), cornerRadius: 16 * scale)
            context.fill(bubble, with: .color(.accentCyan))
            context.stroke(bubble, with: .color(.bubbleInk), lineWidth: 2 * scale)

            let bodyRect = rect(126, 57, 96, 96)
            let body = Path(ellipseIn: bodyRect)
            context.fill(body, with: .color(.brandYellow))
            context.stroke(body, with: .color(.bubbleOnYellow), lineWidth: 2 * scale)

            context.fill(Path(ellipseIn: rect(157, 94, 6, 9)), with: .color(.bubbleOnYellow))
            context.fill(Path(ellipseIn: rect(187, 94, 6, 9)), with: .color(.bubbleOnYellow))

            var smile = Path()
            smile.move(to: point(161, 116))
            smile.addLine(to: point(174, 124))
            smile.addLine(to: point(190, 113))
            context.stroke(smile, with: .color(.bubbleOnYellow), lineWidth: 2.3 * scale)

            let cardShadow = Path(roundedRect: rect(252, 37, 101, 137), cornerRadius: 14 * scale)
            context.fill(cardShadow, with: .color(.bubbleLine.opacity(0.5)))

            let card = Path(roundedRect: rect(249, 31, 101, 137), cornerRadius: 14 * scale)
            context.fill(card, with: .color(.bubbleSurface))

            let cardHeader = Path(roundedRect: rect(249, 31, 101, 34), cornerRadius: 17 * scale)
            context.fill(cardHeader, with: .color(.accentPurple))

            context.draw(
                Text("待办")
                    .font(.caption2)
                    .foregroundStyle(Color.white),
                at: point(299.5, 48),
                anchor: .center
            )

            for (index, lineWidth) in [CGFloat(67), CGFloat(54), CGFloat(63)].enumerated() {
                let rowY = 79 + CGFloat(index) * 28
                let ring = Path(ellipseIn: rect(262, rowY, 12, 12))
                context.stroke(ring, with: .color(.successGreen), lineWidth: 1.25 * scale)
                let rule = Path(roundedRect: rect(282, rowY + 1, lineWidth, 10), cornerRadius: 5 * scale)
                context.fill(rule, with: .color(.completedGray.opacity(0.22)))
            }
        }
        .frame(width: compact ? 280 : 350, height: compact ? 148 : 185)
        .accessibilityHidden(true)
    }
}

struct BubbleTopButton: View {
    let title: String
    var icon: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon {
                    Image(systemName: icon)
                }
                Text(title)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.bubbleInk)
            .frame(minHeight: 40)
            .padding(.horizontal, 13)
            .bubbleSurface(cornerRadius: 13, shadowOpacity: 0.07, shadowRadius: 5, shadowY: 2)
        }
        .buttonStyle(.plain)
    }
}
