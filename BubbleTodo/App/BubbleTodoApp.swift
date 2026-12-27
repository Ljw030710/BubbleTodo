import SwiftData
import SwiftUI

@main
struct BubbleTodoApp: App {
    @UIApplicationDelegateAdaptor(Q8BackgroundDelegate.self) var backgroundDelegate
    @StateObject private var delivery = Q8Delivery.shared
    @StateObject private var persistence: PersistenceBootstrapper

    init() {
#if DEBUG
        let useInMemory = Self.isIsolatedUITest
        _persistence = StateObject(
            wrappedValue: PersistenceBootstrapper {
                useInMemory
                    ? try PersistenceContainerFactory.makeInMemory()
                    : try PersistenceContainerFactory.makePersistent()
            }
        )
#else
        _persistence = StateObject(wrappedValue: PersistenceBootstrapper())
#endif
    }

    // Only isolated simulator UI tests can enter an empty, in-memory timeline.
    private static var isIsolatedUITest: Bool {
#if DEBUG && targetEnvironment(simulator)
        return ShortcutAutoSaveDemo.isEnabled || ProcessInfo.processInfo.arguments.contains("-TestInMemoryTimeline")
#else
        return false
#endif
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if delivery.canEnter || Self.isIsolatedUITest {
                    PersistenceRootView(bootstrapper: persistence)
                } else {
                    Q8SetupView(model: delivery)
                }
            }
            .task { delivery.start() }
        }
    }
}

@MainActor
final class PersistenceBootstrapper: ObservableObject {
    enum State {
        case loading
        case ready(ModelContainer)
        case unavailable(PersistenceStartupFailure)
    }

    @Published private(set) var state: State = .loading

    private let makeContainer: () throws -> ModelContainer

    init(makeContainer: @escaping () throws -> ModelContainer = PersistenceContainerFactory.makePersistent) {
        self.makeContainer = makeContainer
        retry()
    }

    func retry() {
        state = .loading

        do {
            state = .ready(try makeContainer())
        } catch {
            state = .unavailable(PersistenceStartupFailure(error: error))
        }
    }
}

enum PersistenceContainerFactory {
    static func makePersistent() throws -> ModelContainer {
        let schema = Schema([TodoItem.self, ImportReceipt.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    // Preview and test code can continue to create an isolated container without changing
    // the production startup path or masking a persistent-store failure.
    static func makeInMemory() throws -> ModelContainer {
        let schema = Schema([TodoItem.self, ImportReceipt.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [configuration])
    }
}

struct PersistenceStartupFailure {
    let debugDescription: String

    init(error: Error) {
        debugDescription = String(describing: error)
    }
}

private struct PersistenceRootView: View {
    @ObservedObject var bootstrapper: PersistenceBootstrapper

    var body: some View {
        switch bootstrapper.state {
        case .loading:
            ProgressView("正在打开本地数据…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.brandCream.opacity(0.18))

        case .ready(let modelContainer):
            AppRootView()
                .modelContainer(modelContainer)

        case .unavailable(let failure):
            PersistenceUnavailableView(failure: failure, retry: bootstrapper.retry)
        }
    }
}

private struct PersistenceUnavailableView: View {
    let failure: PersistenceStartupFailure
    let retry: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Image(systemName: "externaldrive.badge.exclamationmark")
                    .font(.system(size: 44, weight: .semibold))
                    .foregroundStyle(Color.brandOrange)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 8) {
                    Text("本地数据暂时不可用")
                        .font(.largeTitle.bold())

                    Text("泡泡待办无法安全打开本机数据库。为了避免覆盖已有待办，本次没有切换到临时存储。")
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Label("你的本机待办没有被清空", systemImage: "checkmark.shield")
                    Label("可以先重试打开本地数据", systemImage: "arrow.clockwise")
                }
                .font(.subheadline.weight(.semibold))
                .brandCard()

                Button("重试打开本地数据", action: retry)
                    .buttonStyle(PrimaryActionButtonStyle())

                VStack(alignment: .leading, spacing: 8) {
                    Text("如果重试仍然失败")
                        .font(.headline)
                    Text("请打开 App 切换器，将泡泡待办向上划掉以完全退出，然后重新打开。请不要卸载 App；卸载会删除保存在这台设备上的待办。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

#if DEBUG
                DisclosureGroup("开发诊断信息") {
                    Text(failure.debugDescription)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .padding(.top, 6)
                }
#endif
            }
            .frame(maxWidth: 560, alignment: .leading)
            .padding(24)
        }
        .background(Color.brandCream.opacity(0.18))
        .tint(.brandAccent)
    }
}
