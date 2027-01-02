import XCTest
import ImageIO
import CryptoKit
@testable import BubbleTodo

final class Q8Tests: XCTestCase {
    private func clock(_ imported: String, confirmed: Bool = true) throws -> Q8Clock {
        let fmt = ISO8601DateFormatter()
        let start = try XCTUnwrap(fmt.date(from: "2026-03-30T06:25:00+08:00"))
        return try Q8Clock(anchor: confirmed ? start : nil, captured: start,
                           imported: XCTUnwrap(fmt.date(from: imported)),
                           zone: XCTUnwrap(TimeZone(identifier: "Asia/Shanghai")))
    }

    private let pair = Data(#"{"items":[{"title":"提交场地申请","date":"2026-03-31","time":"10:45","note":""},{"title":"送去作品登记表","date":"2026-03-31","time":"14:00","note":""}]}"#.utf8)

    func testSameScreenshotPromptAndIndependentExpiry() throws {
        let at = try clock("2026-03-31T10:45:00+08:00")
        let later = try clock("2026-03-31T10:45:01+08:00")
        XCTAssertEqual(try at.prompt(group: true), try later.prompt(group: true))
        XCTAssertNotEqual(try at.prompt(group: false), try at.prompt(group: true))
        XCTAssertEqual(try Q8Engine.reconcile(pair, lines: [], clock: at).drafts.count, 2)
        let one = try Q8Engine.reconcile(pair, lines: [], clock: later)
        XCTAssertEqual(one.drafts.map(\.title), ["送去作品登记表"])
        XCTAssertEqual(one.filtered, 1)
        XCTAssertEqual(try Q8Engine.reconcile(pair, lines: [], clock: clock("2026-03-31T14:01:00+08:00")).drafts.count, 0)
    }

    func testUnconfirmedDateAndInvalidModelResults() throws {
        let unknown = try clock("2026-03-31T11:00:00+08:00", confirmed: false)
        let result = try Q8Engine.reconcile(pair, lines: [], clock: unknown)
        XCTAssertTrue(result.unknownTime)
        XCTAssertTrue(result.drafts.allSatisfy { $0.dueDay == nil && $0.dueTimeMinutes == nil })
        XCTAssertTrue(try unknown.prompt(group: false).contains(#""captured_at":null"#))
        XCTAssertThrowsError(try Q8Engine.reconcile(Data("bad".utf8), lines: [], clock: unknown))
        XCTAssertThrowsError(try Q8Weights.locate(in: nil))
        XCTAssertThrowsError(try clock("2026-03-29T00:00:00+08:00").prompt(group: false))
    }

    func testCancellationAndAmbiguousWording() throws {
        let t = try clock("2026-03-30T12:00:00+08:00")
        let lines = ["提交场地申请我选明天10:45去","送去作品登记表我选3月31日14:00去","提交场地申请取消了"]
            .map { Q8Line(text: $0, green: 0.85, confidence: 1) }
        let corrected = try Q8Engine.reconcile(pair, lines: lines, clock: t, cancellations: ["提交场地申请取消了"])
        XCTAssertTrue(corrected.cancellationMentioned)
        XCTAssertEqual(corrected.drafts.map(\.title), ["送去作品登记表"])
        XCTAssertEqual(corrected.drafts.map(\.isPreselected), [true])
        let extra = Q8Line(text: "送去作品登记表不取消", green: 0.9, confidence: 1)
        XCTAssertNil(Q8Evidence.collect(lines + [extra], clock: t))
    }

    private func green(_ texts: String...) -> [Q8Line] {
        texts.map { Q8Line(text: $0, green: 0.85, confidence: 1) }
    }

    func testItemsWithoutAClockTimeSurviveTextCorrection() throws {
        let t = try clock("2026-03-30T12:00:00+08:00")
        let raw = Data(#"{"items":[{"title":"买牛奶","date":"2026-03-31","time":null,"note":""},{"title":"提交报告","date":"2026-04-01","time":"09:00","note":""},{"title":"和小李开会","date":"2026-04-02","time":null,"note":""}]}"#.utf8)
        let result = try Q8Engine.reconcile(raw, lines: green("明天我去买牛奶", "后天09:30提交报告"), clock: t)

        // The text still corrects the time it proves, and nothing disappears.
        XCTAssertEqual(result.drafts.map(\.title), ["提交报告", "买牛奶", "和小李开会"])
        XCTAssertEqual(result.drafts.map(\.dueTimeMinutes), [570, nil, nil])
        XCTAssertEqual(result.drafts.map(\.dueDay), ["2026-04-01", "2026-03-31", "2026-04-02"])
        XCTAssertEqual(result.drafts.map(\.concern), [nil, .unverified, .unverified])
        // Only the item a green bubble mentions is selected for the user.
        XCTAssertEqual(result.drafts.map(\.isPreselected), [true, true, false])
        XCTAssertTrue(result.summary.contains("有 2 条未能用气泡文字核对"))
    }

    func testTextCorrectionStillDropsCancelledAndRewordedItems() throws {
        let t = try clock("2026-03-30T12:00:00+08:00")
        let cancelled = try Q8Engine.reconcile(pair, lines: green("提交场地申请我选明天10:45去",
            "送去作品登记表我选明天14:00去", "提交场地申请取消了"), clock: t, cancellations: ["提交场地申请取消了"])
        XCTAssertEqual(cancelled.drafts.map(\.title), ["送去作品登记表"])
        XCTAssertEqual(cancelled.drafts.map(\.isPreselected), [true])

        let handedOver = try Q8Engine.reconcile(pair, lines: green("提交场地申请是你去", "送去作品登记表我选明天14:00去"), clock: t)
        XCTAssertEqual(handedOver.drafts.map(\.title), ["送去作品登记表"])

        let raw = Data(#"{"items":[{"title":"还蓝牙音箱","date":"2026-03-31","time":"12:15","note":""}]}"#.utf8)
        let reworded = try Q8Engine.reconcile(raw, lines: green("好的", "归还蓝牙音箱明天19:45去"), clock: t)
        XCTAssertEqual(reworded.drafts.map(\.title), ["归还蓝牙音箱"])
        XCTAssertEqual(reworded.drafts.map(\.dueTimeMinutes), [1185])
    }

    func testCourtesiesAreNotCancellations() {
        for text in ["不用谢", "不用 客气", "不用担心", "不用着急", "活动不取消", "放心，没取消", "别取消", "不会取消的"] {
            XCTAssertFalse(Q8Evidence.mentionsCancellation(text), text)
        }
        for text in ["会议取消了", "明天不用去了", "要不取消吧", "能不能取消", "要不要取消", "我不去了", "改由小李负责",
                     "不用谢，不过会议取消了"] {
            XCTAssertTrue(Q8Evidence.mentionsCancellation(text), text)
        }
    }

    func testCancellationOnlyUnselectsTheItemItNames() throws {
        let t = try clock("2026-03-30T12:00:00+08:00")
        let named = try Q8Engine.reconcile(pair, lines: [], clock: t, cancellations: ["场地申请不用交了"])
        XCTAssertEqual(named.drafts.map(\.isPreselected), [false, true])
        XCTAssertEqual(named.drafts.map(\.concern), [.possiblyCancelled, nil])

        // A cancellation that names nothing could mean any item.
        let vague = try Q8Engine.reconcile(pair, lines: [], clock: t, cancellations: ["那个不用去了"])
        XCTAssertEqual(vague.drafts.map(\.isPreselected), [false, false])
        let none = try Q8Engine.reconcile(pair, lines: [], clock: t)
        XCTAssertEqual(none.drafts.map(\.isPreselected), [true, true])
    }

    func testLowConfidenceIntroductionDoesNotHideRescheduledItem() throws {
        let url = try XCTUnwrap(Bundle(for: Q8Tests.self).url(forResource: "Reschedule", withExtension: "png"))
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        let frame = try Q8Frame(image)
        let stamp = try clock("2026-03-30T10:00:00+08:00")
        let entries = try XCTUnwrap(Q8Evidence.collect(frame.lines, clock: stamp), String(describing: frame.lines)).drafts
        XCTAssertEqual(entries.map(\.title), ["领取参会证","归还蓝牙音箱"])
        XCTAssertEqual(entries.compactMap(\.dueTimeMinutes), [570,1185])
        let lowTrustAction = Q8Line(text: "归还钥匙明天12:00", green: 0.9, confidence: 0.5)
        XCTAssertNil(Q8Evidence.collect([lowTrustAction] + frame.lines, clock: stamp))
    }

    @MainActor
    func testInstalledWeightsOnSyntheticScreenshot() async throws {
        try XCTSkipUnless(Q8Store.active != nil, "本机尚未安装模型，请先运行首次下载界面测试。")
        let url = try XCTUnwrap(Bundle(for: Q8Tests.self).url(forResource: "TwoTasks", withExtension: "png"))
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        _ = try Q8Weights.locate()
        let frame = try await Q8Engine.shared.prepare(image: image)
        let t = try clock("2026-03-31T11:00:00+08:00")
        let result = try await Q8Engine.shared.extract(frame: frame, clock: t, group: false)
        XCTAssertEqual(result.drafts.map(\.title), ["送去作品登记表"])
        XCTAssertEqual(result.drafts.first?.dueTimeMinutes, 840)
        XCTAssertEqual(result.drafts.first?.modelVersion, Q8Weights.version)
    }
}

final class ModelDeliveryTests: XCTestCase {
    @MainActor
    func testProductionIdentityAndNotices() throws {
        let app = Bundle.main
        XCTAssertEqual(app.bundleIdentifier, "com.hygge.BubbleTodo")
        XCTAssertEqual(app.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String, "泡泡待办")
        XCTAssertEqual(Q8Delivery.identifier, "com.hygge.BubbleTodo.weights.v1")
        for name in ["llama-LICENSE", "MiniCPM-LICENSE"] {
            let url = try XCTUnwrap(app.url(forResource: name, withExtension: nil))
            XCTAssertFalse(try Data(contentsOf: url).isEmpty)
        }
    }

    func testAppOnlyContainsTheRuntime() throws {
        let bundle = Bundle.main
        XCTAssertTrue((bundle.urls(forResourcesWithExtension: "gguf", subdirectory: nil) ?? []).isEmpty)
        XCTAssertThrowsError(try Q8Weights.locate(in: bundle.resourceURL))
        XCTAssertEqual(Q8Package.initial.total, 1_809_488_960)
        XCTAssertEqual(Q8Store.size(Q8Package.initial.total), "1.81 GB")
    }

    func testStoragePreflight() throws {
        XCTAssertThrowsError(try Q8Store.checkSpace(1_800_000_000, available: 1_900_000_000))
        try Q8Store.checkSpace(1_800_000_000, available: 2_100_000_000)
    }

    func testFileIntegrityIncludesDigestAndLength() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let expected = Q8Asset(name: "test", bytes: 3, sha256: "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        XCTAssertThrowsError(try expected.verify(file))
        try Data("abc".utf8).write(to: file)
        try expected.verify(file)
        try Data("abd".utf8).write(to: file)
        XCTAssertThrowsError(try expected.verify(file))
        try Data("ab".utf8).write(to: file)
        XCTAssertThrowsError(try expected.verify(file))
    }

    func testOnlyHTTPSOrDebugLoopback() throws {
        _ = try Q8Source.validate("https://example.test/models/")
        XCTAssertThrowsError(try Q8Source.validate("http://example.test/models/"))
        XCTAssertThrowsError(try Q8Source.validate("file:///tmp/"))
        XCTAssertThrowsError(try Q8Source.validate("https://user:password@example.test/"))
        XCTAssertThrowsError(try Q8Source.validate("https://example.test/?key=example"))
        #if DEBUG && targetEnvironment(simulator)
        _ = try Q8Source.validate("http://127.0.0.1:18743/")
        #else
        XCTAssertThrowsError(try Q8Source.validate("http://127.0.0.1:18743/"))
        #endif
    }

    func testFirstInstallAndFallbackUseSameFilesAndDifferentOrigins() throws {
        XCTAssertEqual(Q8Source.defaultURL, Q8Source.modelScope.absoluteString)
        let slot = Q8Slot(id: UUID(), package: .initial)
        var plan = Q8Store.Plan(slot: slot, source: Q8Source.modelScope, wifiOnly: true, paused: false)
        let primary = plan.transferKey(0)
        for f in slot.package.files {
            XCTAssertEqual(plan.requestURL(f).host, "modelscope.cn")
            XCTAssertEqual(plan.requestURL(f).lastPathComponent, f.name)
        }
        plan.switchedToHF = true
        XCTAssertNotEqual(primary, plan.transferKey(0))
        XCTAssertNotEqual(plan.transferKey(1), plan.transferKey(0))
        for f in slot.package.files {
            XCTAssertEqual(plan.requestURL(f).host, "huggingface.co")
            XCTAssertEqual(plan.requestURL(f).lastPathComponent, f.name)
        }
        XCTAssertEqual(plan.slot.id, slot.id)
    }

    func testFallbackPersistsAndLegacyPlansDefaultToPrimary() throws {
        let slot = Q8Slot(id: UUID(), package: .initial)
        var plan = Q8Store.Plan(slot: slot, source: Q8Source.modelScope, wifiOnly: true, paused: true)
        let old = try JSONEncoder().encode(plan)
        XCTAssertFalse(String(decoding: old, as: UTF8.self).contains("switchedToHF"))
        XCTAssertFalse(try JSONDecoder().decode(Q8Store.Plan.self, from: old).onBackup)
        plan.switchedToHF = true
        let saved = try JSONDecoder().decode(Q8Store.Plan.self, from: JSONEncoder().encode(plan))
        XCTAssertEqual(saved.downloadBase, Q8Source.huggingFace)
        XCTAssertTrue(saved.wifiOnly && saved.paused)
        let independent = Q8Store.Plan(slot:slot, source: try Q8Source.validate("https://example.org/private/"),
                                       wifiOnly:true, paused:false, switchedToHF:true)
        XCTAssertFalse(independent.onBackup)
        XCTAssertEqual(independent.downloadBase, independent.source)
    }

    func testOnlyPermittedCDNRedirects() throws {
        let ms = Q8Source.modelScope, hf = Q8Source.huggingFace
        let custom = try Q8Source.validate("https://cdn.example.test/")
        func accepts(_ origin: URL, _ destination: String) -> Bool {
            Q8Source.accepts(URL(string: destination)!, base: origin, requested: origin.appendingPathComponent("model.gguf"))
        }
        XCTAssertTrue(accepts(ms,"https://cdn-lfs-cn-1.modelscope.cn/data?temporary=1"))
        XCTAssertTrue(accepts(hf,"https://us.aws.cdn.hf.co/xet"))
        XCTAssertTrue(accepts(hf,"https://cas-bridge.xethub.hf.co/asset"))
        XCTAssertFalse(accepts(ms,"https://modelscope.cn.example.com/path"))
        XCTAssertFalse(accepts(ms,"https://untrustedmodelscope.cn/path"))
        XCTAssertFalse(accepts(ms,"https://user:pass@cdn.modelscope.cn/data"))
        XCTAssertFalse(accepts(ms,"https://cdn.modelscope.cn:8888/data"))
        XCTAssertFalse(accepts(hf,"http://us.aws.cdn.hf.co/data"))
        XCTAssertFalse(accepts(hf,"https://cdn-lfs-cn-1.modelscope.cn/data"))
        XCTAssertFalse(accepts(custom,"https://cdn.example.test/different"))
        XCTAssertTrue(accepts(custom,"https://cdn.example.test/model.gguf"))
    }

    func testOnlyTransferFailuresTriggerAutomaticSwitch() {
        for e in [URLError(.timedOut), URLError(.badServerResponse), URLError(.networkConnectionLost)] {
            XCTAssertTrue(Q8Source.canSwitch(after: e))
        }
        for e in [DeliveryError.server(503),.server(404),.corrupt,.address] {
            XCTAssertTrue(Q8Source.canSwitch(after: e))
        }
        for e in [URLError(.cancelled),URLError(.cannotWriteToFile),URLError(.dataNotAllowed)] {
            XCTAssertFalse(Q8Source.canSwitch(after: e))
        }
        for e in [DeliveryError.space(1000),.unsupported,.metadata,.missingKey] {
            XCTAssertFalse(Q8Source.canSwitch(after: e))
        }
    }

    func testSignedUpdateAndWrongKey() throws {
        let key = Curve25519.Signing.PrivateKey()
        let package = Q8Package(revision: 2, files: Q8Package.initial.files)
        let bytes = try JSONEncoder().encode(package)
        let signature = try key.signature(for: bytes)
        let index = try JSONEncoder().encode(["payload": bytes, "signature": signature])
        let decoded = try Q8Package.update(index, publicKey: key.publicKey.rawRepresentation)
        XCTAssertEqual(package, decoded)
        XCTAssertThrowsError(try Q8Package.update(index, publicKey: Curve25519.Signing.PrivateKey().publicKey.rawRepresentation))
        let swapped = try JSONEncoder().encode(Q8Package.initial)
        let invalid = try JSONEncoder().encode(["payload": swapped, "signature": signature])
        XCTAssertThrowsError(try Q8Package.update(invalid, publicKey: key.publicKey.rawRepresentation))
        let wrong = Q8Package(revision: 2, files: Array(package.files.reversed()))
        XCTAssertFalse(wrong.validLayout)
    }
}
