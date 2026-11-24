import Combine
import Foundation
import SwiftUI

struct AppRootView: View {
    @Environment(\.scenePhase) private var scenePhase

    // Bump the key when the onboarding design changes so existing development
    // installs can see the revised screen once without reinstalling the app.
    @AppStorage("hasCompletedScheduleOnboardingV2") private var hasCompletedOnboarding = false
    @State private var shortcutImportPayload: ShortcutImportPayload?
    @State private var shortcutImportError: String?
    @State private var isConsumingImport = false
    @State private var pendingImportCount = 0
#if DEBUG
    @State private var demoHasStarted = false
    @State private var demoIsStarting = false
    @State private var demoScreenshotData: Data?
#endif

    var body: some View {
        NavigationStack {
#if DEBUG
            if ShortcutAutoSaveDemo.isEnabled, !demoHasStarted {
                ShortcutDemoSourceView(isStarting: demoIsStarting) {
                    Task { await startShortcutDemo() }
                }
            } else if hasCompletedOnboarding {
                timeline
            } else {
                OnboardingView {
                    hasCompletedOnboarding = true
                }
            }
#else
            if hasCompletedOnboarding {
                timeline
            } else {
                OnboardingView {
                    hasCompletedOnboarding = true
                }
            }
#endif
        }
        .tint(.brandAccent)
        .preferredColorScheme(.light)
        .fullScreenCover(
            item: $shortcutImportPayload,
            onDismiss: {
                Task { await consumePendingShortcutImport() }
            }
        ) { payload in
            ImportFlowView(
                initialImageData: payload.imageData,
                entryMode: .shortcutAutomatic,
                queuedImportID: payload.id
            )
        }
        .task {
#if DEBUG
            guard !ShortcutAutoSaveDemo.isEnabled else { return }
#endif
            await consumePendingShortcutImport()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await consumePendingShortcutImport() }
        }
        .onReceive(NotificationCenter.default.publisher(for: ShortcutImportStore.importAvailable)) { _ in
            Task { await consumePendingShortcutImport() }
        }
        .alert("无法读取快捷指令截图", isPresented: Binding(
            get: { shortcutImportError != nil },
            set: { if !$0 { shortcutImportError = nil } }
        )) {
            Button("继续其他截图") {
                shortcutImportError = nil
                Task { await consumePendingShortcutImport() }
            }
            Button("稍后", role: .cancel) { shortcutImportError = nil }
        } message: {
            Text(shortcutImportError ?? "请重新运行快捷指令。")
        }
    }

    @MainActor
    private func resumePendingImports() {
        Task {
            do {
                try await ShortcutImportStore.shared.resumeAll()
                await consumePendingShortcutImport()
            } catch { shortcutImportError = error.localizedDescription }
        }
    }

    private var timeline: some View {
#if DEBUG
        TimelineView(pendingImportCount: pendingImportCount,
            onResumeImports: resumePendingImports,
            debugReimport: ShortcutAutoSaveDemo.isEnabled &&
                ProcessInfo.processInfo.arguments.contains("-test-import-reliability")
                ? { Task { await startShortcutDemo() } } : nil)
#else
        TimelineView(pendingImportCount: pendingImportCount,
            onResumeImports: resumePendingImports)
#endif
    }

    @MainActor
    private func consumePendingShortcutImport() async {
#if DEBUG
        if ShortcutAutoSaveDemo.isEnabled, !demoHasStarted { return }
#endif
        guard shortcutImportPayload == nil, !isConsumingImport else { return }
        isConsumingImport = true
        defer { isConsumingImport = false }

        do {
            pendingImportCount = try await ShortcutImportStore.shared.pendingCount()
            guard let payload = try await ShortcutImportStore.shared.takePendingImport() else {
                return
            }

            hasCompletedOnboarding = true
            shortcutImportPayload = payload
        } catch {
            shortcutImportError = (error as? LocalizedError)?.errorDescription
                ?? error.localizedDescription
        }
    }

#if DEBUG
    @MainActor
    private func startShortcutDemo() async {
        guard !demoIsStarting else { return }
        demoIsStarting = true

        guard let imageData = demoScreenshotData ?? ShortcutAutoSaveDemo.makeScreenshotData() else {
            shortcutImportError = "演示截图暂时无法生成，请重新运行测试。"
            demoIsStarting = false
            return
        }

        do {
            demoScreenshotData = imageData
            demoHasStarted = true
            hasCompletedOnboarding = true
            try await ShortcutImportStore.shared.enqueue(
                imageData: imageData,
                originalFilename: "产品项目群聊天截图.png"
            )
            await consumePendingShortcutImport()
        } catch {
            demoHasStarted = false
            shortcutImportError = (error as? LocalizedError)?.errorDescription
                ?? error.localizedDescription
        }

        demoIsStarting = false
    }
#endif
}

private struct OnboardingView: View {
    let complete: () -> Void

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    ScheduleBrandMark()
                        .frame(maxWidth: .infinity, alignment: .leading)

                    ScheduleWelcomeIllustration()
                        .frame(maxWidth: .infinity)
                        .padding(.top, 14)

                    Text("聊天里的约定\n别再漏掉")
                        .font(.largeTitle.weight(.bold))
                        .foregroundStyle(WelcomePalette.ink)
                        .multilineTextAlignment(.leading)
                        .lineSpacing(-2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 18)

                    Text("把聊天截图交给泡泡，自动找出时间和要做的事，整理进一条清晰的时间轴，到点提醒你。")
                        .font(.body)
                        .foregroundStyle(WelcomePalette.muted)
                        .multilineTextAlignment(.leading)
                        .lineSpacing(5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 18)

                    HStack(spacing: 12) {
                        trustCard(
                            symbol: "bolt.fill",
                            title: "无需注册账号"
                        )
                        trustCard(
                            symbol: "scope",
                            title: "全程设备端处理"
                        )
                    }
                    .padding(.top, 24)

                    Button(action: complete) {
                        HStack(spacing: 10) {
                            Text("开始整理")
                            Image(systemName: "arrow.right")
                        }
                    }
                    .buttonStyle(ScheduleWelcomeButtonStyle())
                    .padding(.top, 24)

                    Text("全程在本机处理，仅在选图或开启提醒时申请对应权限")
                        .font(.caption)
                        .foregroundStyle(WelcomePalette.tertiary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 18)
                        .padding(.bottom, 26)
                }
                .frame(maxWidth: 440)
                .padding(.horizontal, 26)
                .padding(.top, 18)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: .top)
            }
            .scrollIndicators(.hidden)
            .background(WelcomePalette.cream.ignoresSafeArea())
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private func trustCard(symbol: String, title: String) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Image(systemName: symbol)
                .font(.headline.weight(.semibold))
                .foregroundStyle(WelcomePalette.ink)

            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(WelcomePalette.ink)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, minHeight: 86, alignment: .leading)
        .padding(.horizontal, 14)
        .background(
            WelcomePalette.surface,
            in: RoundedRectangle(cornerRadius: 17, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 17, style: .continuous)
                .stroke(WelcomePalette.line, lineWidth: 1)
        }
    }
}

private enum WelcomePalette {
    static let cream = Color(red: 1, green: 248 / 255, blue: 232 / 255)
    static let surface = Color(red: 1, green: 254 / 255, blue: 251 / 255)
    static let ink = Color(red: 36 / 255, green: 34 / 255, blue: 29 / 255)
    static let muted = Color(red: 120 / 255, green: 114 / 255, blue: 103 / 255)
    static let tertiary = Color(red: 157 / 255, green: 148 / 255, blue: 131 / 255)
    static let line = Color(red: 233 / 255, green: 223 / 255, blue: 204 / 255)
    static let yellow = Color(red: 1, green: 212 / 255, blue: 71 / 255)
    static let yellowDeep = Color(red: 247 / 255, green: 189 / 255, blue: 18 / 255)
    static let coral = Color(red: 1, green: 110 / 255, blue: 85 / 255)
    static let cyan = Color(red: 84 / 255, green: 189 / 255, blue: 210 / 255)
    static let purple = Color(red: 147 / 255, green: 119 / 255, blue: 231 / 255)
}

private struct ScheduleBrandMark: View {
    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(WelcomePalette.yellow)
                Circle()
                    .stroke(WelcomePalette.ink, lineWidth: 1.6)

                Canvas { context, size in
                    var smile = Path()
                    smile.move(to: CGPoint(x: size.width * 0.27, y: size.height * 0.48))
                    smile.addCurve(
                        to: CGPoint(x: size.width * 0.73, y: size.height * 0.48),
                        control1: CGPoint(x: size.width * 0.31, y: size.height * 0.78),
                        control2: CGPoint(x: size.width * 0.69, y: size.height * 0.78)
                    )
                    context.stroke(smile, with: .color(WelcomePalette.ink), lineWidth: 1.7)
                }
                .padding(5)
            }
            .frame(width: 32, height: 32)

            Text("泡泡待办")
                .font(.title3.weight(.bold))
                .foregroundStyle(WelcomePalette.ink)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct ScheduleWelcomeButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.bold))
            .foregroundStyle(WelcomePalette.ink)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(WelcomePalette.yellowDeep)
                        .offset(y: configuration.isPressed ? 2 : 6)

                    LinearGradient(
                        colors: [
                            Color(red: 1, green: 218 / 255, blue: 81 / 255),
                            Color(red: 1, green: 202 / 255, blue: 46 / 255)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .opacity(configuration.isPressed ? 0.84 : 1)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
            )
            .offset(y: configuration.isPressed ? 3 : 0)
            .scaleEffect(reduceMotion ? 1 : (configuration.isPressed ? 0.99 : 1))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

private struct ScheduleWelcomeIllustration: View {
    var body: some View {
        Canvas { context, size in
            let designWidth: CGFloat = 338
            let designHeight: CGFloat = 230
            let scale = min(size.width / designWidth, size.height / designHeight)
            let origin = CGPoint(
                x: (size.width - designWidth * scale) / 2,
                y: (size.height - designHeight * scale) / 2
            )

            func rect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
                CGRect(
                    x: origin.x + x * scale,
                    y: origin.y + y * scale,
                    width: width * scale,
                    height: height * scale
                )
            }

            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: origin.x + x * scale, y: origin.y + y * scale)
            }

            func strokeLine(_ start: CGPoint, _ end: CGPoint, width: CGFloat = 2) {
                var line = Path()
                line.move(to: start)
                line.addLine(to: end)
                context.stroke(line, with: .color(WelcomePalette.ink), lineWidth: width * scale)
            }

            // Decorative blue tile.
            var blueTile = Path(roundedRect: rect(18, 34, 92, 92), cornerRadius: 22 * scale)
            let blueCenter = point(64, 80)
            blueTile = blueTile.applying(
                CGAffineTransform(translationX: blueCenter.x, y: blueCenter.y)
                    .rotated(by: -0.22)
                    .translatedBy(x: -blueCenter.x, y: -blueCenter.y)
            )
            context.fill(blueTile, with: .color(WelcomePalette.cyan))
            context.stroke(blueTile, with: .color(WelcomePalette.ink), lineWidth: 2.2 * scale)

            // Calendar card with a small clockwise tilt.
            let calendarCenter = point(267, 70)
            var calendarContext = context
            calendarContext.translateBy(x: calendarCenter.x, y: calendarCenter.y)
            calendarContext.rotate(by: .degrees(8))
            calendarContext.translateBy(x: -calendarCenter.x, y: -calendarCenter.y)

            let calendarShadow = Path(roundedRect: rect(215, 19, 112, 128), cornerRadius: 18 * scale)
            calendarContext.fill(calendarShadow, with: .color(WelcomePalette.ink.opacity(0.12)))

            let calendarBody = Path(roundedRect: rect(212, 15, 112, 128), cornerRadius: 18 * scale)
            calendarContext.fill(calendarBody, with: .color(WelcomePalette.surface))
            calendarContext.stroke(calendarBody, with: .color(WelcomePalette.ink), lineWidth: 2.2 * scale)

            let calendarHeader = Path(roundedRect: rect(212, 15, 112, 46), cornerRadius: 18 * scale)
            calendarContext.fill(calendarHeader, with: .color(WelcomePalette.coral))
            calendarContext.fill(Path(rect(212, 42, 112, 20)), with: .color(WelcomePalette.coral))
            calendarContext.stroke(
                Path { path in
                    path.move(to: point(212, 61))
                    path.addLine(to: point(324, 61))
                },
                with: .color(WelcomePalette.ink),
                lineWidth: 2.1 * scale
            )

            let now = Date.now
            let calendar = Calendar.current
            let monthText = "\(calendar.component(.month, from: now))月"
            let dayText = "\(calendar.component(.day, from: now))"

            calendarContext.draw(
                Text(monthText)
                    .font(.system(size: 16 * scale, weight: .bold))
                    .foregroundStyle(Color.white),
                at: point(268, 39),
                anchor: .center
            )
            calendarContext.draw(
                Text(dayText)
                    .font(.system(size: 38 * scale, weight: .black))
                    .foregroundStyle(WelcomePalette.ink),
                at: point(268, 91),
                anchor: .center
            )

            // Mascot limbs sit behind the round body.
            strokeLine(point(106, 155), point(130, 143), width: 2.2)
            strokeLine(point(208, 141), point(234, 150), width: 2.2)
            strokeLine(point(157, 196), point(154, 225), width: 2.2)
            strokeLine(point(184, 196), point(192, 224), width: 2.2)

            let mascot = Path(ellipseIn: rect(127, 105, 88, 92))
            context.fill(mascot, with: .color(WelcomePalette.yellow))
            context.stroke(mascot, with: .color(WelcomePalette.ink), lineWidth: 2.2 * scale)

            context.fill(Path(rect(157, 142, 4, 10)), with: .color(WelcomePalette.ink))
            context.fill(Path(rect(184, 140, 4, 10)), with: .color(WelcomePalette.ink))

            var smile = Path()
            smile.move(to: point(158, 166))
            smile.addCurve(
                to: point(189, 162),
                control1: point(165, 181),
                control2: point(181, 181)
            )
            context.stroke(smile, with: .color(WelcomePalette.ink), lineWidth: 2.2 * scale)

            // Purple pebble.
            var pebble = Path()
            pebble.move(to: point(282, 164))
            pebble.addCurve(to: point(326, 182), control1: point(305, 155), control2: point(326, 165))
            pebble.addCurve(to: point(311, 222), control1: point(330, 199), control2: point(323, 216))
            pebble.addCurve(to: point(274, 208), control1: point(299, 225), control2: point(279, 218))
            pebble.addCurve(to: point(282, 164), control1: point(265, 194), control2: point(267, 175))
            pebble.closeSubpath()
            context.fill(pebble, with: .color(WelcomePalette.purple))
            context.stroke(pebble, with: .color(WelcomePalette.ink), lineWidth: 2.2 * scale)
        }
        .frame(height: 236)
        .accessibilityHidden(true)
    }
}

#Preview {
    AppRootView()
        .modelContainer(for: [TodoItem.self, ImportReceipt.self], inMemory: true)
}
