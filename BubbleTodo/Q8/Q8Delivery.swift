#if os(iOS)
import Foundation
import UIKit
import Combine
import os

enum Q8Source {
    // Immutable versions of the same pair. CDN links expire, so only persist the stable bases.
    static let modelScope = URL(string: "https://modelscope.cn/models/iolzyy/BubbleTodo-MiniCPM-V-4_7-1B-V4-Q8-GGUF/resolve/6bcb5972465b737fda4f3aa7518a99c7d99861d1/")!
    static let huggingFace = URL(string: "https://huggingface.co/Hygge030710/BubbleTodo-MiniCPM-V-4_7-1B-V4-Q8-GGUF/resolve/7873081ffac77976c32cdc849dffe59824b4bad7/")!
    static let updateKey = "" // Optional signed update index, separate from the two pinned mirrors.
    static var defaultURL: String {
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-Q8LocalFixture") { return "http://127.0.0.1:18743/" }
        #endif
        return modelScope.absoluteString
    }

    static var preference: String {
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-Q8LocalFixture") { return defaultURL }
        #endif
        guard let saved = UserDefaults.standard.string(forKey: "q8.source"),
              let url = try? validate(saved), url.scheme == "https" else { return defaultURL }
        return saved
    }

    static func accepts(_ final: URL, base: URL, requested: URL) -> Bool {
        if final == requested { return true }
        // Background URLSessions follow redirects themselves. Check the returned origin
        // before moving the body, then verify its exact byte count and SHA-256.
        guard final.scheme == "https", final.user == nil, final.password == nil,
              final.port == nil || final.port == 443, let host = final.host?.lowercased() else { return false }
        if base == modelScope { return host == "modelscope.cn" || host.hasSuffix(".modelscope.cn") }
        if base == huggingFace {
            return host == "huggingface.co" || host.hasSuffix(".huggingface.co") || host.hasSuffix(".hf.co")
        }
        return false
    }

    static func canSwitch(after error: Error) -> Bool {
        if let error = error as? DeliveryError {
            switch error {
            case .server, .address, .corrupt: return true
            default: return false
            }
        }
        guard let network = error as? URLError else { return false }
        switch network.code {
        case .cancelled, .cannotCreateFile, .cannotOpenFile, .cannotCloseFile,
             .cannotWriteToFile, .cannotRemoveFile, .cannotMoveFile, .dataNotAllowed: return false
        default: return true
        }
    }

    static func validate(_ value: String) throws -> URL {
        guard let url = URL(string: value.trimmingCharacters(in: .whitespacesAndNewlines)),
              let host = url.host, !host.isEmpty, url.user == nil, url.password == nil,
              url.query == nil, url.fragment == nil else { throw DeliveryError.address }
        #if DEBUG && targetEnvironment(simulator)
        if url.scheme == "http", host == "127.0.0.1" { return url }
        #endif
        guard url.scheme == "https" else { throw DeliveryError.address }
        return url
    }
}

extension Q8Store.Plan {
    var automatic: Bool { source == Q8Source.modelScope && slot.package == .initial }
    var onBackup: Bool { automatic && switchedToHF == true }
    var downloadBase: URL { onBackup ? Q8Source.huggingFace : source }
    func transferKey(_ index: Int) -> String {
        slot.id.uuidString + ":" + String(index) + (onBackup ? ":hf" : "")
    }
    func requestURL(_ file: Q8Asset) -> URL {
        let url = slot.package.url(at: downloadBase, for: file)
        #if DEBUG && targetEnvironment(simulator)
        // Exercise the real HTTP failure path in isolated UI tests. No mock fallback.
        let missing = onBackup ? "-Q8MissingBackup" : "-Q8MissingPrimary"
        if automatic && ProcessInfo.processInfo.arguments.contains(missing) {
            return url.appendingPathExtension("missing-test")
        }
        #endif
        return url
    }
}

@MainActor
final class Q8BackgroundDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String,
                     completionHandler: @escaping () -> Void) {
        guard identifier == Q8Delivery.identifier else { completionHandler(); return }
        Q8Delivery.shared.reconnect(completionHandler)
    }
}

// URLSession delivers all callbacks on OperationQueue.main. Only file verification and
// model initialization run elsewhere. A transfer never owns a screenshot or any user data.
@MainActor
final class Q8Delivery: NSObject, ObservableObject, @preconcurrency URLSessionDownloadDelegate {
    static let shared = Q8Delivery()
    static let identifier = "com.hygge.BubbleTodo.weights.v1"
    enum Phase: Equatable { case boot, waiting, preparing, fetching, pausing, paused, verifying, loading, ready, failed }
    @Published private(set) var phase: Phase = .boot
    @Published private(set) var current: Q8Slot?
    @Published private(set) var previous: Q8Slot?
    @Published private(set) var offer: Q8Package?
    @Published private(set) var message = ""
    @Published private(set) var progress: Int64 = 0
    @Published private(set) var eta = ""
    @Published private(set) var fileIndex = 0
    @Published private(set) var plan: Q8Store.Plan?
    @Published private(set) var checking = false
    @Published var source = Q8Source.preference
    private let log = Logger(subsystem: "com.hygge.BubbleTodo", category: "Q8Download")
    var sourceLabel: String {
        if plan?.onBackup == true {
            return phase == .failed ? "备用源 · Hugging Face" : "已自动切换至 Hugging Face"
        }
        if source == Q8Source.modelScope.absoluteString {
            return "首选魔搭 · 失败时自动切换至 Hugging Face"
        }
        return source == Q8Source.huggingFace.absoluteString ? "下载源 · Hugging Face" : "下载源 · 自定义"
    }
    @Published var wifiOnly = true
    var target: Q8Package { plan?.slot.package ?? offer ?? current?.package ?? .initial }
    var busy: Bool { [.preparing, .fetching, .pausing, .verifying, .loading].contains(phase) }
    var canEnter: Bool { current != nil }
    private var didStart = false
    private var task: URLSessionDownloadTask?
    private var completion: (() -> Void)?
    private var backgroundWork: UIBackgroundTaskIdentifier = .invalid

    private func beginVerificationTime() {
        guard backgroundWork == .invalid else { return }
        backgroundWork = UIApplication.shared.beginBackgroundTask(withName: "Q8 文件验证") { [weak self] in
            self?.endVerificationTime()
        }
    }

    private func endVerificationTime() {
        guard backgroundWork != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundWork)
        backgroundWork = .invalid
    }

    private var baseline = Date()
    private var startingBytes: Int64 = 0
    private var lastTick = Date.distantPast

    private lazy var session: URLSession = {
        let config = URLSessionConfiguration.background(withIdentifier: Self.identifier)
        config.isDiscretionary = false
        config.sessionSendsLaunchEvents = true
        config.httpMaximumConnectionsPerHost = 1
        config.timeoutIntervalForResource = 86_400
        config.timeoutIntervalForRequest = 60
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.httpShouldSetCookies = false
        config.urlCache = nil
        return URLSession(configuration: config, delegate: self, delegateQueue: .main)
    }()

    func reconnect(_ handler: @escaping () -> Void) {
        completion = handler
        start()
        _ = session
    }
    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        let callback = completion
        completion = nil
        callback?()
    }

    func start() {
        guard !didStart else { return }
        didStart = true
        if let receipt = Q8Store.installation {
            previous = receipt.previous
            if (try? receipt.active.stamp()) == receipt.dates {
                current = receipt.active
            } else {
                message = "本地模型缺失或已更改，请重新下载。待办数据不受影响。"
            }
        }
        phase = current == nil ? .waiting : .ready
        guard let saved = Q8Store.plan else { return }
        plan = saved
        source = saved.source.absoluteString
        wifiOnly = saved.wifiOnly
        fileIndex = saved.slot.package.files.firstIndex { !$0.matches(saved.slot.path($0)) } ?? 1
        progress = saved.slot.package.files.prefix(fileIndex).reduce(0) { $0 + $1.bytes }
        if saved.paused { progress = min(target.total, max(saved.received ?? 0, progress)) }
        phase = saved.paused ? .paused : .preparing
        Task {
            let transfers = await session.allTasks
            guard plan?.slot.id == saved.slot.id, task == nil else { return }
            for existing in transfers {
                if !saved.paused, let transfer = existing as? URLSessionDownloadTask,
                   let index = fileNumber(transfer, saved), task == nil {
                    attach(transfer, index: index)
                    if transfer.state == .suspended { transfer.resume() }
                } else { existing.cancel() }
            }
            if phase == .preparing && task == nil && !saved.paused { advance() }
        }
    }

    func checkForUpdate() {
        guard !checking, !busy, plan == nil, let current else { return }
        checking = true
        message = ""
        Task {
            defer { checking = false }
            do {
                guard !Q8Source.updateKey.isEmpty, let key = Data(base64Encoded: Q8Source.updateKey) else {
                    throw DeliveryError.missingKey
                }
                let base = try Q8Source.validate(source)
                let url = base.appendingPathComponent("current.json")
                var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
                request.allowsCellularAccess = !wifiOnly
                let (body, response) = try await URLSession.shared.bytes(for: request)
                guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                      http.url == url else { throw DeliveryError.metadata }
                var data = Data()
                for try await byte in body {
                    guard data.count < 16_384 else { throw DeliveryError.metadata }
                    data.append(byte)
                }
                let package = try Q8Package.update(data, publicKey: key)
                guard package.revision > current.package.revision else {
                    message = "当前已是最新版本。"
                    return
                }
                offer = package
                message = "发现新版本 r\(package.revision)，可以下载更新。"
            } catch { message = error.localizedDescription }
        }
    }

    func begin() {
        guard !busy, !checking, phase != .boot else { return }
        message = ""
        do {
            let url = try Q8Source.validate(source)
            try Q8Store.prepare()
            UserDefaults.standard.set(url.absoluteString, forKey: "q8.source")
            let slot = plan?.slot ?? Q8Slot(id: UUID(), package: target)
            let sameTransfer = plan?.source == url && plan?.wifiOnly == wifiOnly
            if !sameTransfer {
                try? FileManager.default.removeItem(at: slot.resumeURL)
            }
            try FileManager.default.createDirectory(at: slot.directory, withIntermediateDirectories: true)
            let next = Q8Store.Plan(slot: slot, source: url, wifiOnly: wifiOnly, paused: false,
                                    switchedToHF: sameTransfer && phase == .paused ? plan?.switchedToHF : nil)
            try next.save()
            plan = next
            progress = 0
            fileIndex = 0
            advance()
        } catch { fail(error) }
    }

    // Only skip previously verified prefixes when continuing in the very same process.
    private func advance(verifiedCount: Int = 0) {
        guard let plan, !plan.paused else { return }
        phase = .preparing
        let slot = plan.slot
        let reusable = current
        Task {
            do {
                _ = try Q8Source.validate(plan.source.absoluteString)
                let next = try await Task.detached(priority: .userInitiated) {
                    try Self.prepareNext(slot, from: reusable, verifiedCount: verifiedCount)
                }.value
                guard let index = next else {
                    phase = .loading
                    try await self.activate(slot)
                    return
                }
                let file = slot.package.files[index]
                let url = plan.requestURL(file)
                let transfer: URLSessionDownloadTask
                if let data = try? Data(contentsOf: slot.resumeURL), !data.isEmpty {
                    transfer = session.downloadTask(withResumeData: data)
                    try? FileManager.default.removeItem(at: slot.resumeURL)
                } else {
                    var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
                    req.allowsCellularAccess = !plan.wifiOnly
                    req.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
                    transfer = session.downloadTask(with: req)
                }
                transfer.taskDescription = plan.transferKey(index)
                transfer.countOfBytesClientExpectsToReceive = file.bytes
                attach(transfer, index: index)
                transfer.resume()
                endVerificationTime()
            } catch { fail(error) }
        }
    }

    private nonisolated static func prepareNext(_ slot: Q8Slot, from active: Q8Slot?, verifiedCount: Int) throws -> Int? {
        let fm = FileManager.default
        // If the app was terminated during verification the temporary body has no trust yet.
        let temporary = slot.directory.appendingPathComponent("incoming.tmp")
        if fm.fileExists(atPath: temporary.path) { try fm.removeItem(at: temporary) }
        var missing: [Int] = []
        for (i, file) in slot.package.files.enumerated() {
            let url = slot.path(file)
            if i < verifiedCount, file.matches(url) { continue }
            if fm.fileExists(atPath: url.path) {
                if (try? file.verify(url)) != nil { continue }
                try fm.removeItem(at: url)
            }
            // A repair explicitly downloads a fresh pair. An update can share unchanged files.
            if let active, slot.package.revision != active.package.revision,
               active.package.files.contains(file), (try? file.verify(active.path(file))) != nil,
               (try? fm.linkItem(at: active.path(file), to: url)) != nil { continue }
            missing.append(i)
        }
        if !missing.isEmpty {
            let available = try? slot.directory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            let bytes = missing.reduce(Int64.zero) { $0 + slot.package.files[$1].bytes }
            try Q8Store.checkSpace(bytes, available: available?.volumeAvailableCapacityForImportantUsage)
        }
        return missing.first
    }

    private func attach(_ transfer: URLSessionDownloadTask, index: Int) {
        task = transfer
        fileIndex = index
        phase = .fetching
        baseline = Date()
        lastTick = .distantPast
        startingBytes = max(0, transfer.countOfBytesReceived)
        eta = "正在连接…"
        progress = target.files.prefix(index).reduce(0) { $0 + $1.bytes } + startingBytes
    }

    private func fileNumber(_ t: URLSessionTask, _ plan: Q8Store.Plan) -> Int? {
        plan.slot.package.files.indices.first { t.taskDescription == plan.transferKey($0) }
    }

    private func owns(_ t: URLSessionDownloadTask) -> Bool {
        guard let plan, !plan.paused, let index = fileNumber(t, plan) else { return false }
        if task == nil && phase == .preparing { attach(t, index: index) }
        return task?.taskIdentifier == t.taskIdentifier && phase == .fetching
    }

    func pause() {
        guard let task, phase == .fetching, var saved = plan else { return }
        saved.paused = true
        saved.received = progress
        do { try saved.save() } catch { message = error.localizedDescription; return }
        self.task = nil
        plan = saved
        phase = .pausing
        Task {
            let data = await task.cancelByProducingResumeData()
            if let data { try? data.write(to: saved.slot.resumeURL, options: .atomic) }
            phase = .paused
            eta = ""
        }
    }

    func urlSession(_ session: URLSession, taskIsWaitingForConnectivity task: URLSessionTask) {
        guard task.taskIdentifier == self.task?.taskIdentifier else { return }
        eta = wifiOnly ? "正在等待 Wi-Fi" : "正在等待网络"
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didResumeAtOffset fileOffset: Int64, expectedTotalBytes: Int64) {
        guard owns(downloadTask) else { return }
        startingBytes = max(0, fileOffset)
        baseline = Date()
        eta = "正在估算…"
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard owns(downloadTask), Date().timeIntervalSince(lastTick) >= 0.15 else { return }
        lastTick = Date()
        progress = target.files.prefix(fileIndex).reduce(0) { $0 + $1.bytes } +
                   min(target.files[fileIndex].bytes, max(0, totalBytesWritten))
        let elapsed = lastTick.timeIntervalSince(baseline)
        // Exclude the handshake and the initial small chunk from the rate estimate.
        if elapsed < 3 || totalBytesWritten - startingBytes < 1_000_000 {
            eta = "正在估算…"
        } else {
            let seconds = max(1, Int(Double(target.total - progress) * elapsed / Double(totalBytesWritten - startingBytes)))
            eta = seconds < 60 ? "约剩 \(seconds) 秒" : "约剩 \((seconds + 59) / 60) 分钟"
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        guard owns(downloadTask), let plan else { return }
        task = nil
        let slot = plan.slot
        let file = slot.package.files[fileIndex]
        do {
            guard let http = downloadTask.response as? HTTPURLResponse, [200, 206].contains(http.statusCode) else {
                throw DeliveryError.server((downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0)
            }
            guard let final = http.url, Q8Source.accepts(final, base: plan.downloadBase,
                                                      requested: plan.requestURL(file)) else {
                throw DeliveryError.address
            }
            let temporary = slot.directory.appendingPathComponent("incoming.tmp")
            try? FileManager.default.removeItem(at: temporary)
            try FileManager.default.moveItem(at: location, to: temporary)
            progress = slot.package.files.prefix(fileIndex + 1).reduce(0) { $0 + $1.bytes }
            phase = .verifying
            beginVerificationTime()
            Task {
                do {
                    try await Task.detached(priority: .userInitiated) {
                        do {
                            try file.verify(temporary)
                            try FileManager.default.moveItem(at: temporary, to: slot.path(file))
                        } catch {
                            try? FileManager.default.removeItem(at: temporary)
                            throw error
                        }
                    }.value
                    let host = final.host ?? ""
                    log.notice("Verified \(file.name, privacy: .public) from \(host, privacy: .public)")
                    advance(verifiedCount: fileIndex + 1)
                } catch { transferFailed(error) }
            }
        } catch { transferFailed(error) }
    }

    func urlSession(_ session: URLSession, task transfer: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error, let t = transfer as? URLSessionDownloadTask, owns(t), let plan else { return }
        task = nil
        if let data = (error as NSError).userInfo[NSURLSessionDownloadTaskResumeData] as? Data {
            try? data.write(to: plan.slot.resumeURL, options: .atomic)
        }
        transferFailed(error)
    }

    private func transferFailed(_ error: Error) {
        guard var next = plan, next.automatic, Q8Source.canSwitch(after: error) else {
            fail(error)
            return
        }
        // Resume data belongs to a single URL and must never be replayed on another CDN.
        do {
            let resume = next.slot.resumeURL
            if FileManager.default.fileExists(atPath: resume.path) { try FileManager.default.removeItem(at: resume) }
            let verified = next.slot.package.files.prefix(fileIndex).reduce(Int64.zero) { $0 + $1.bytes }
            progress = verified
            next.received = verified
            if next.onBackup {
                next.switchedToHF = nil
                plan = next
                fail(error)
                message = "魔搭与 Hugging Face 均未完成下载。已校验的文件已保留，请稍后重试。"
                return
            }
            let code: Int
            if case DeliveryError.server(let status) = error { code = status }
            else { code = (error as NSError).code }
            log.notice("Switching from ModelScope to Hugging Face at index \(self.fileIndex) after \(code)")
            next.switchedToHF = true
            try next.save()
            plan = next
            message = ""
            eta = ""
            advance(verifiedCount: fileIndex)
        } catch { fail(error) }
    }

    private func fail(_ error: Error) {
        task = nil
        endVerificationTime()
        if let network = error as? URLError {
            switch network.code {
            case .notConnectedToInternet, .networkConnectionLost, .timedOut:
                message = "网络连接中断，请检查网络后继续下载。"
            default:
                #if DEBUG && targetEnvironment(simulator)
                if source.hasPrefix("http://127.0.0.1:") {
                    message = "无法连接 Mac。请启动本地测试服务后重试。"
                } else { message = "无法连接模型服务，请检查地址和网络后重试。" }
                #else
                message = "无法连接模型服务，请检查地址和网络后重试。"
                #endif
            }
        } else { message = error.localizedDescription }
        phase = .failed
        if var saved = plan {
            saved.paused = true
            saved.received = progress
            try? saved.save()
            plan = saved
        }
    }

    private func activate(_ slot: Q8Slot) async throws {
        // Files have passed streaming SHA-256. Probe using the real engine in isolation.
        let pair = try slot.package.locate(in: slot.directory)
        try await Q8Engine.shared.probe(pair)
        let keep = current ?? previous
        try Q8Store.activate(slot, keep: keep)
        previous = keep
        current = slot
        plan = nil
        offer = nil
        message = ""
        phase = .ready
        endVerificationTime()
    }

    func discardPending() {
        guard !busy, !checking, let pending = plan, pending.slot.id != current?.id,
              pending.slot.id != previous?.id else { return }
        do {
            try FileManager.default.removeItem(at: Q8Store.pending)
            try? FileManager.default.removeItem(at: pending.slot.directory)
            plan = nil
            progress = 0
            eta = ""
            message = ""
            phase = current == nil ? .waiting : .ready
        } catch { message = error.localizedDescription }
    }

    func removePrevious() {
        guard let current, previous != nil, !busy, !checking, plan == nil else { return }
        do {
            guard let receipt = Q8Store.installation, receipt.active == current,
                  try current.stamp() == receipt.dates else { throw DeliveryError.corrupt }
            try Q8Store.activate(current, keep: nil)
            previous = nil
        } catch { message = error.localizedDescription }
    }

    func rollback() {
        guard let previous, plan == nil, !busy, !checking else { return }
        phase = .verifying
        message = ""
        Task {
            do {
                _ = try await Task.detached { try previous.verifyAll() }.value
                phase = .loading
                try await activate(previous)
            } catch { fail(error) }
        }
    }
}
#endif
