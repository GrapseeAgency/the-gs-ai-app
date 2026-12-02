import XCTest
import SwiftUI
import UIKit
@testable import GSApp

/**
 * The REAL model-response composition rendered on the simulator: the same
 * NexlyAssistantBlocksView, Thinking card, Plan card, glass cards, orb and
 * pearlescent backdrop the chat screen mounts.
 *
 * The reference wire is the exact nine-row plan from
 * docs/reference/nexly/chat-plan-reference.png. The PNG is the evidence; this
 * test merely guarantees something was actually composited.
 */
@MainActor
final class NexlyChatRenderTests: XCTestCase {

    private static let targets: [(width: CGFloat, height: CGFloat, name: String)] = [
        (393, 852, "393x852"),
        (411, 914, "411x914"),
        (360, 780, "360x780"),
    ]

    private static let scale: CGFloat = 3

    /// Real native composition for each supplied reference section. These
    /// captures need review; file existence is not a visual-fidelity verdict.
    func testSixSuppliedResponseSectionReferencesRenderThroughActualChat() async throws {
        let source = try XCTUnwrap(Bundle.main.url(forResource: "response-section-references", withExtension: "json"))
        let contract = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: source)) as? [String: Any])
        let fixtures = try XCTUnwrap(contract["fixtures"] as? [[String: Any]])
        XCTAssertEqual(fixtures.count, 6)
        XCTAssertEqual(Set(fixtures.compactMap { $0["id"] as? String }).count, 6)
        let directory = Self.outputDirectory()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for fixture in fixtures {
            let id = try XCTUnwrap(fixture["id"] as? String)
            let question = try XCTUnwrap(fixture["question"] as? String)
            let wire = try XCTUnwrap(fixture["wire"] as? String)
            let expected = try XCTUnwrap(fixture["widgetKinds"] as? [String])
            let widgets = parseBlocks(wire).compactMap { block -> (String, String)? in
                if case .widget(let kind, let json, _, _) = block { return (kind, json) }
                return nil
            }
            XCTAssertEqual(widgets.map { $0.0 }, expected, id)
            for (kind, json) in widgets { XCTAssertTrue(isValidWidget(kind: kind, json: json), "\(id) cannot silently fall back to raw JSON") }
            let rendered = try await Self.renderFlash(question: question, wire: wire, size: CGSize(width: 393, height: 852), scrollStem: "genui-reference-ios-\(id)-393x852")
            let image = try XCTUnwrap(rendered)
            let data = try XCTUnwrap(image.pngData())
            XCTAssertGreaterThan(data.count, 20_000, id)
            let name = "genui-reference-ios-\(id)-393x852"
            try data.write(to: directory.appendingPathComponent(name + ".png"))
            let capture = XCTAttachment(image: image); capture.name = name; capture.lifetime = .keepAlways; add(capture)
        }
    }

    func testNexlyResponseRendersAtEveryWidth() async throws {
        let dir = Self.outputDirectory()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        for target in Self.targets {
            let size = CGSize(width: target.width, height: target.height)
            guard let image = try await Self.render(size: size) else {
                XCTFail("drawHierarchy reported failure at \(target.name) — nothing was composited")
                continue
            }
            XCTAssertEqual(Int(image.size.width), Int(target.width))
            guard let data = image.pngData() else {
                XCTFail("no PNG data at \(target.name)")
                continue
            }
            XCTAssertGreaterThan(data.count, 20_000,
                                 "\(target.name) is suspiciously small for a full response render")
            let url = dir.appendingPathComponent("nexly-chat-ios-\(target.name).png")
            FileManager.default.createFile(atPath: url.path, contents: data)
            XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        }
    }

    func testFullChatRenders() async throws {
        let dir = Self.outputDirectory()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let targets: [(CGFloat, CGFloat, String)] = [
            (411, 914, "411x914"),
            (393, 852, "393x852"),
            (320, 568, "320x568"),
            (360, 640, "360x640"),
            (375, 667, "375x667"),
            (430, 932, "430x932"),
            (768, 1024, "768x1024"),
            (1024, 768, "1024x768"),
        ]
        for target in targets {
            let size = CGSize(width: target.0, height: target.1)
            guard let image = try await Self.renderFull(size: size) else {
                XCTFail("full chat did not composite at \(target.2)")
                continue
            }
            guard let data = image.pngData() else {
                XCTFail("no PNG data for the full chat at \(target.2)")
                continue
            }
            XCTAssertGreaterThan(data.count, 20_000)
            let url = dir.appendingPathComponent("nexly-chat-ios-full-\(target.2).png")
            FileManager.default.createFile(atPath: url.path, contents: data)
            XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        }
    }

    func testFullProseChatRenders() async throws {
        let dir = Self.outputDirectory()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for target in [(393, 852, "393x852"), (411, 914, "411x914")] {
            let size = CGSize(width: target.0, height: target.1)
            guard let image = try await Self.renderFullProse(size: size) else {
                XCTFail("full prose chat did not composite at \(target.2)")
                continue
            }
            guard let data = image.pngData() else {
                XCTFail("no PNG data for the full prose chat at \(target.2)")
                continue
            }
            XCTAssertGreaterThan(data.count, 20_000)
            let url = dir.appendingPathComponent("nexly-chat-ios-full-prose-\(target.2).png")
            FileManager.default.createFile(atPath: url.path, contents: data)
            XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        }
    }

    func testFlashQuestionsRender() async throws {
        let dir = Self.outputDirectory()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let questions: [(String, String, String)] = [
            ("coding", NEXLY_RANDOM_CODING_USER, NEXLY_RANDOM_CODING_WIRE),
            ("life", NEXLY_RANDOM_LIFE_USER, NEXLY_RANDOM_LIFE_WIRE),
        ]
        for (id, question, wire) in questions {
            let size = CGSize(width: 393, height: 1400)
            guard let image = try await Self.renderFlash(
                question: question, wire: wire, size: size
            ) else {
                XCTFail("flash \(id) did not composite")
                continue
            }
            guard let data = image.pngData() else {
                XCTFail("no PNG data for flash \(id)")
                continue
            }
            XCTAssertGreaterThan(data.count, 20_000)
            let url = dir.appendingPathComponent("nexly-chat-ios-random-\(id)-393x1400.png")
            FileManager.default.createFile(atPath: url.path, contents: data)
            XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        }
    }

    func testAdaptiveThinkingRenders() async throws {
        let dir = Self.outputDirectory()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let size = CGSize(width: 393, height: 852)
        guard let image = try await Self.renderAdaptive(size: size) else {
            return XCTFail("the adaptive-thinking render did not composite")
        }
        guard let data = image.pngData() else {
            return XCTFail("no PNG data for the adaptive-thinking render")
        }
        XCTAssertGreaterThan(data.count, 20_000)
        let url = dir.appendingPathComponent("nexly-chat-ios-thinking-393x852.png")
        FileManager.default.createFile(atPath: url.path, contents: data)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
    }

    /// Capture the production send/voice composer, using the actual SwiftUI
    /// shader in each color scheme. These are reviewable native screenshots,
    /// not proof of tilt response on a physical device.
    func testMetalSendComposerRendersInLightAndDark() async throws {
        let directory = Self.outputDirectory()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let size = CGSize(width: 393, height: 240)
        for dark in [false, true] {
            let view = MetalSendComposerFixture()
                .preferredColorScheme(dark ? .dark : .light)
                .environment(\.colorScheme, dark ? .dark : .light)
                .environment(\.scenePhase, .active)
            let rendered = try await Self.capture(view: view, size: size)
            let image = try XCTUnwrap(rendered)
            let data = try XCTUnwrap(image.pngData())
            XCTAssertGreaterThan(data.count, 4_000)
            let name = "nexly-metal-send-ios-" + (dark ? "dark" : "light")
            try data.write(to: directory.appendingPathComponent(name + ".png"))
            let attachment = XCTAttachment(image: image)
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    func testCompactComposerFitsNarrowWindowWithLargeText() {
        for width in [CGFloat(240), 280, 320, 600] {
            for direction in [LayoutDirection.leftToRight, .rightToLeft] {
                let view = CompactComposerFixture()
                    .environment(\.dynamicTypeSize, .accessibility3)
                    .environment(\.layoutDirection, direction)
                let host = UIHostingController(rootView: view)
                let size = host.sizeThatFits(in: CGSize(width: width, height: 220))
                XCTAssertLessThanOrEqual(size.width, width + 1)
                XCTAssertLessThanOrEqual(size.height, 220)
                XCTAssertGreaterThan(size.height, 44)
            }
        }
    }

    private static func render(size: CGSize) async throws -> UIImage? {
        let view = NexlyChatReferenceView(wire: NEXLY_REFERENCE_WIRE)
            .frame(width: size.width, height: size.height)
            .environment(\.layoutDirection, .leftToRight)
        return try await capture(view: view, size: size)
    }

    private static func renderAdaptive(size: CGSize) async throws -> UIImage? {
        let view = NexlyAdaptiveThinkingView()
            .frame(width: size.width, height: size.height)
            .environment(\.layoutDirection, .leftToRight)
        return try await capture(view: view, size: size)
    }

    private static func renderFull(size: CGSize) async throws -> UIImage? {
        let view = NexlyFullChatView()
            .frame(width: size.width, height: size.height)
            .ignoresSafeArea()
            .environment(\.layoutDirection, .leftToRight)
        return try await capture(view: view, size: size)
    }

    private static func renderFullProse(size: CGSize) async throws -> UIImage? {
        let view = NexlyFullProseView()
            .frame(width: size.width, height: size.height)
            .ignoresSafeArea()
            .environment(\.layoutDirection, .leftToRight)
        return try await capture(view: view, size: size)
    }

    private static func renderFlash(
        question: String, wire: String, size: CGSize, scrollStem: String? = nil
    ) async throws -> UIImage? {
        let view = NexlyFlashQuestionView(question: question, wire: wire)
            .frame(width: size.width, height: size.height)
            .ignoresSafeArea()
            .environment(\.layoutDirection, .leftToRight)
        return try await capture(view: view, size: size, scrollStem: scrollStem)
    }

    private static func capture<V: View>(view: V, size: CGSize, scrollStem: String? = nil) async throws -> UIImage? {
        let host = UIHostingController(rootView: view)
        host.view.frame = CGRect(origin: .zero, size: size)

        let oldKeyWindow = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }.first { $0.isKeyWindow }
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        defer { window.isHidden = true; window.rootViewController = nil; oldKeyWindow?.makeKeyAndVisible() }
        window.rootViewController = host
        window.layoutIfNeeded()
        window.makeKeyAndVisible()

        for _ in 0..<20 {
            try? await Task.sleep(nanoseconds: 16_000_000)
            host.view.layer.layoutIfNeeded()
            host.view.layer.displayIfNeeded()
        }

        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        var drew = false
        let image = renderer.image { _ in
            drew = host.view.drawHierarchy(in: CGRect(origin: .zero, size: size),
                                           afterScreenUpdates: true)
        }
        if let scrollStem {
            func scrollViews(_ view: UIView) -> [UIScrollView] {
                (view as? UIScrollView).map { [$0] } ?? view.subviews.flatMap { scrollViews($0) }
            }
            let scroll = try XCTUnwrap(scrollViews(host.view).filter { $0.bounds.width > size.width * 0.8 }.max { $0.bounds.height < $1.bounds.height }, "Actual chat response scroll view is required")
            // UIKit's real top is negative when safe-area content insets apply.
            // Normalize evidence coordinates to that genuine top; do not ask a
            // short response to reach offset zero when UIKit clamps it to -47.
            let minimum = -scroll.adjustedContentInset.top
            let maximum = max(minimum, scroll.contentSize.height + scroll.adjustedContentInset.bottom - scroll.bounds.height)
            let viewportHeight = max(1, scroll.bounds.height - scroll.adjustedContentInset.top - scroll.adjustedContentInset.bottom)
            let stride = max(1, viewportHeight * 0.75)
            var offset = minimum
            var frames: [[String: Any]] = []
            repeat {
                scroll.setContentOffset(CGPoint(x: 0, y: offset), animated: false)
                try await Task.sleep(nanoseconds: 80_000_000)
                host.view.layoutIfNeeded()
                XCTAssertEqual(scroll.contentOffset.y, offset, accuracy: 1, "The actual native response must scroll to every captured position")
                var composited = false
                let viewport = renderer.image { _ in composited = host.view.drawHierarchy(in: CGRect(origin: .zero, size: size), afterScreenUpdates: true) }
                XCTAssertTrue(composited)
                let name = "\(scrollStem)-scroll-\(frames.count).png"
                try XCTUnwrap(viewport.pngData()).write(to: outputDirectory().appendingPathComponent(name))
                frames.append(["file": name, "offsetY": Double(scroll.contentOffset.y - minimum)])
                if offset >= maximum { break }
                offset = min(maximum, offset + stride)
                XCTAssertLessThan(frames.count, 20, "A capture cap must fail, never silently omit the response tail")
                if frames.count >= 20 { break }
            } while true
            XCTAssertEqual(scroll.contentOffset.y, maximum, accuracy: 1, "Full-scroll evidence must include the actual bottom")
            let manifest: [String: Any] = ["viewportHeight": Double(viewportHeight), "maximumOffsetY": Double(maximum - minimum), "minimumContentOffsetY": Double(minimum), "frames": frames]
            try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys]).write(to: outputDirectory().appendingPathComponent(scrollStem + "-scroll.json"))
        }
        return drew ? image : nil
    }

    private static func outputDirectory() -> URL {
        // The simulator shares the host /tmp; a CI env var never reaches the
        // simulator-launched test host (the Home harness learned this the hard
        // way). Keep the same channel and the same directory prefix.
        if let custom = ProcessInfo.processInfo.environment["GS_NEXLY_RENDER_DIR"], !custom.isEmpty {
            return URL(fileURLWithPath: custom, isDirectory: true)
        }
        return URL(fileURLWithPath: "/tmp/gs-nexly-renders", isDirectory: true)
    }
}

private struct NexlyChatReferenceView: View {
    let wire: String

    var body: some View {
        ZStack {
            NexlyChatBackdrop()
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 10) {
                    NexlyAssistantBlocksView(
                        blocks: parseBlocks(wire),
                        isStreaming: false,
                        showStatus: true,
                        thinkingPhase: .done,
                        thinkingEffort: "high",
                        isPlanTurn: true,
                        planTimestamp: "2026-10-22T21:45:00Z"
                    )
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 24)
            }
        }
    }
}

/// The WHOLE reference screen built from production pieces: the shared brand
/// header, the real MessageBubble user turn, the real assistant block view and
/// the shared composer capsule.
private struct NexlyFullChatView: View {
    @FocusState private var composerFocused: Bool

    var body: some View {
        // The geometry is the real device size. The column is pinned to that
        // exact height (and the host ignores the simulator safe area), so the
        // transcript absorbs the slack and the composer stays on screen.
        GeometryReader { geo in
            let column = min(640, geo.size.width)
            ZStack {
                NexlyChatBackdrop()
                VStack(spacing: 0) {
                    NexlyBrandHeader(
                        sparkleLabel: "New chat",
                        menuGlyph: "dots-vertical",
                        menuLabel: "Open menu",
                        onSparkle: {},
                        onMenu: {},
                        onBack: {},
                        sparkleMenu: { EmptyView() },
                        menuMenu: { EmptyView() }
                    )
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 14) {
                            MessageBubble(
                                message: ChatViewModel.ChatMessage(
                                    role: "user",
                                    content: NEXLY_REFERENCE_USER,
                                    createdAt: "2026-10-22T21:41:00Z"
                                ),
                                editEnabled: false
                            )
                            NexlyAssistantBlocksView(
                                blocks: parseBlocks(NEXLY_REFERENCE_WIRE),
                                isStreaming: false,
                                // Flash: the timetable is the answer.
                                showStatus: false,
                                isPlanTurn: true,
                                planTimestamp: "2026-10-22T21:45:00Z"
                            )
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    }
                    NexlyComposerBar(
                        text: .constant(""),
                        isStreaming: false,
                        canSend: false,
                        focused: $composerFocused,
                        onAttach: {},
                        onVoice: {},
                        onSearch: {},
                        onSend: {},
                        onStop: {},
                        onSubmit: {}
                    )
                    .padding(.horizontal, Aero.Spacing.m)
                    .padding(.top, 3)
                    .padding(.bottom, 10)
                }
                .frame(width: column, height: geo.size.height, alignment: .top)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}

/// A fresh flash question: no reasoning stages, just the real user turn and
/// the real flash answer. The two questions are captured by the one-shot live
/// CI job, not hand-authored.
private struct NexlyFlashQuestionView: View {
    let question: String
    let wire: String
    @FocusState private var composerFocused: Bool

    var body: some View {
        GeometryReader { geo in
            let column = min(640, geo.size.width)
            ZStack {
                NexlyChatBackdrop()
                VStack(spacing: 0) {
                    NexlyBrandHeader(
                        sparkleLabel: "New chat",
                        menuGlyph: "dots-vertical",
                        menuLabel: "Open menu",
                        onSparkle: {},
                        onMenu: {},
                        onBack: {},
                        sparkleMenu: { EmptyView() },
                        menuMenu: { EmptyView() }
                    )
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 14) {
                            MessageBubble(
                                message: ChatViewModel.ChatMessage(
                                    role: "user",
                                    content: question,
                                    createdAt: "2026-10-23T10:30:00Z"
                                ),
                                editEnabled: false
                            )
                            // Render the SAME settled message composition as
                            // ChatDetailView, including its real wrapper/footer.
                            // Mounting only RichBlocks hid double glass/insets
                            // and added an orb absent from production.
                            MessageBubble(
                                message: ChatViewModel.ChatMessage(
                                    role: "assistant",
                                    content: wire,
                                    createdAt: "2026-10-23T10:31:00Z"
                                ),
                                editEnabled: false
                            )
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    }
                    NexlyComposerBar(
                        text: .constant(""),
                        isStreaming: false,
                        canSend: false,
                        focused: $composerFocused,
                        onAttach: {},
                        onVoice: {},
                        onSearch: {},
                        onSend: {},
                        onStop: {},
                        onSubmit: {}
                    )
                    .padding(.horizontal, Aero.Spacing.m)
                    .padding(.top, 3)
                    .padding(.bottom, 10)
                }
                .frame(width: column, height: geo.size.height, alignment: .top)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}

/// The whole screen for the DIFFERENT real-life prose question: a real user
/// turn and the real model answer, no plan card, with the adaptive status card.
private struct NexlyFullProseView: View {
    @FocusState private var composerFocused: Bool

    var body: some View {
        GeometryReader { geo in
            let column = min(640, geo.size.width)
            ZStack {
                NexlyChatBackdrop()
                VStack(spacing: 0) {
                    NexlyBrandHeader(
                        sparkleLabel: "New chat",
                        menuGlyph: "dots-vertical",
                        menuLabel: "Open menu",
                        onSparkle: {},
                        onMenu: {},
                        onBack: {},
                        sparkleMenu: { EmptyView() },
                        menuMenu: { EmptyView() }
                    )
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 14) {
                            MessageBubble(
                                message: ChatViewModel.ChatMessage(
                                    role: "user",
                                    content: NEXLY_PROSE_USER,
                                    createdAt: "2026-10-22T21:41:00Z"
                                ),
                                editEnabled: false
                            )
                            NexlyAssistantBlocksView(
                                blocks: parseBlocks(NEXLY_THINKING_WIRE),
                                isStreaming: false,
                                showStatus: true,
                                thinkingPhase: .reasoning,
                                thinkingEffort: "high",
                                isPlanTurn: false,
                                statusAtEnd: false
                            )
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    }
                    NexlyComposerBar(
                        text: .constant(""),
                        isStreaming: false,
                        canSend: false,
                        focused: $composerFocused,
                        onAttach: {},
                        onVoice: {},
                        onSearch: {},
                        onSend: {},
                        onStop: {},
                        onSubmit: {}
                    )
                    .padding(.horizontal, Aero.Spacing.m)
                    .padding(.top, 3)
                    .padding(.bottom, 10)
                }
                .frame(width: column, height: geo.size.height, alignment: .top)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}

/// A non-plan thinking turn: the card copy and active row must adapt instead
/// of repeating the schedule copy for every question.
private struct NexlyAdaptiveThinkingView: View {
    var body: some View {
        ZStack {
            NexlyChatBackdrop()
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 10) {
                    NexlyAssistantBlocksView(
                        blocks: parseBlocks(NEXLY_THINKING_WIRE),
                        isStreaming: true,
                        showStatus: true,
                        thinkingPhase: .reasoning,
                        thinkingEffort: "high",
                        isPlanTurn: false,
                        statusAtEnd: false
                    )
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 24)
            }
        }
    }
}

/// Captured from a REAL OpenRouter call (scripts/live-nexly-model.ts)
/// using the production SYSTEM_PROMPT + WIDGET_PROMPT and a DIFFERENT
/// real-life question, not the sheet's sample. No hand-authored plan rows.
private let NEXLY_REFERENCE_WIRE = """
Here’s a balanced schedule that fits your 9–5 shift, a gym session, meal prep, and two solid hours of study.

```plan
{"title":"Here's your balanced schedule for tomorrow:","rows":[{"time":"6:30 – 7:00 AM","text":"Wake up + light stretch","icon":"sunrise","tone":"amber"},{"time":"7:00 – 7:30 AM","text":"Breakfast & coffee","icon":"coffee","tone":"amber"},{"time":"7:30 – 8:15 AM","text":"Commute to work","icon":"bus","tone":"blue"},{"time":"8:15 – 9:00 AM","text":"Prep for shift","icon":"briefcase","tone":"blue"},{"time":"9:00 – 5:00 PM","text":"Work shift","icon":"device-laptop","tone":"blue"},{"time":"5:15 – 6:15 PM","text":"Gym session","icon":"activity","tone":"pink"},{"time":"6:30 – 7:15 PM","text":"Meal prep for tomorrow","icon":"tools-kitchen-2","tone":"green"},{"time":"7:30 – 9:30 PM","text":"Exam study (2 hrs)","icon":"book-2","tone":"lavender"},{"time":"9:45 – 10:15 PM","text":"Wind down & sleep prep","icon":"moon","tone":"lilac"}],"closing":"You've got this! :flame:","closingIcon":"flame","timestamp":"10:00 PM","accent":"#66a80f","variant":"tinted","palette":"meadow"}
```
"""

/// A non-plan thinking turn, written in the wire contract.
private let NEXLY_THINKING_WIRE = """
Procrastination on a thesis usually isn't laziness — it's a response to the scale and ambiguity of the work. A thesis is an open-ended, high-stakes project with no daily deadlines, so your brain treats it as a threat and steers you toward tasks that feel finishable (email, formatting, reading one more paper). Perfectionism, fear of evaluation, and the lack of immediate feedback all reinforce the loop.

**One realistic change this week:** pick a *tiny*, time-boxed writing window — 30 minutes, same time each day — and commit to producing *bad* words only. No editing, no research, no formatting. Just move the cursor forward. The goal isn't quality; it's breaking the avoidance signal. After seven sessions you'll have 3.5 hours of raw material and, more importantly, proof that you can show up without the project collapsing.
"""

/// A real-life question, deliberately different from the sheet's sample.
private let NEXLY_REFERENCE_USER =
    "I work a 9–5 shift tomorrow and need to fit in a gym session, meal prep, and two hours of study for an exam. Can you plan my day?"

/// The real-life non-plan question rendered by the prose harness.
private let NEXLY_PROSE_USER =
    "I keep procrastinating on my thesis. Why does that happen and what is one realistic change I can make this week?"

/// Fresh flash questions captured by the one-shot live CI job
/// (`scripts/live-random-questions-v2.ts`, through the live server). They are
/// unrelated to the sheet.
private let NEXLY_RANDOM_CODING_USER =
    "Why does my SQL query return duplicate rows when I join orders with order_items, and what is the cleanest fix?"

private let NEXLY_RANDOM_CODING_WIRE = """
The duplicate rows happen because the join is many‑to‑many: one order can have multiple order items, and the join repeats the order data for each matching item. When you select columns from the **orders** table without aggregating them, each order item creates a separate row, so the same order appears multiple times.

**Cleanest fix**

Wrap the query in a **subquery** (or CTE) that groups the orders first, then join to the items. This collapses the order rows before the many‑to‑many relationship is introduced.

```sql
WITH order_summary AS (
  SELECT
    order_id,
    customer_id,
    order_date,
    total_amount,
    -- any other order columns you need
  FROM orders
  GROUP BY order_id, customer_id, order_date, total_amount
)
SELECT
  os.order_id,
  os.customer_id,
  os.order_date,
  os.total_amount,
  oi.item_id,
  oi.product_name,
  oi.quantity,
  oi.unit_price
FROM order_summary os
JOIN order_items oi
  ON os.order_id = oi.order_id
ORDER BY os.order_date, os.order_id;
```

**Why this works**

1. **`order_summary`** aggregates the orders table, producing one row per `order_id`.  
2. The **join** now pairs each distinct order with its items, so you get one order row per item but no duplicate order rows.  
3. If you need totals per order (e.g., sum of `quantity * unit_price`), add an aggregate in the CTE or a final `GROUP BY` after the join.

**Optional: keep the original order rows as a separate column**

If you still want the original order row repeated for each item (e.g., for reporting), use a **window function** instead of a subquery:

```sql
SELECT
  order_id,
  customer_id,
  order_date,
  total_amount,
  item_id,
  product_name,
  quantity,
  unit_price
FROM orders o
JOIN order_items oi
  ON o.order_id = oi.order_id
ORDER BY order_date, order_id;
```

Here the order columns are taken directly from `orders`, but because the join is many‑to‑many you still see duplicates. To avoid that while preserving the original order rows, you can **`DISTINCT`** on the order columns plus the item columns if you only need unique combinations:

```sql
SELECT DISTINCT
  o.order_id,
  o.customer_id,
  o.order_date,
  o.total_amount,
  oi.item_id,
  oi.product_name,
  oi.quantity,
  oi.unit_price
FROM orders o
JOIN order_items oi
  ON o.order_id = oi.order_id
ORDER BY o.order_date, o.order_id;
```

**Bottom line**

- Use a **CTE/grouped subquery** when you need one order row per item without repeating the order data.  
- Use **`DISTINCT`** only if you truly need unique combinations and don’t need aggregation.  
- Choose the approach that matches whether you need aggregated totals or just de‑duplicated rows.
"""

private let NEXLY_RANDOM_LIFE_USER =
    "The bottom leaves of my monstera are turning yellow. What is most likely wrong and what should I do first?"

private let NEXLY_RANDOM_LIFE_WIRE = """
The most common cause of yellowing lower leaves on a Monstera is **over‑watering or poor drainage**, which leads to root rot and reduced nutrient uptake. The plant’s lower leaves are the first to show stress because they’re farthest from the crown and receive the least light.

**What to do first**

1. **Check the soil moisture** – Stick your finger 2–3 cm into the pot. If it feels soggy or the pot sits in a saucer of water, the roots are likely water‑logged.
2. **Let the soil dry out** – Move the plant to a brighter spot (bright indirect light is ideal) and stop watering until the top 5 cm of soil feels dry to the touch. In most indoor conditions this is every 7–10 days.
3. **Improve drainage** – If the pot lacks drainage holes, repot into a pot with holes and a well‑draining mix (e.g., 1 part perlite or orchid bark to 2 parts potting soil). This prevents water from pooling at the bottom.
4. **Inspect roots** – When you repot, gently tease out the root ball. Healthy roots are firm and white; brown, mushy, or blackened roots indicate rot. Trim away any rotten sections with clean scissors.
5. **Adjust watering routine** – After repotting, water thoroughly to flush excess salts, then let the soil dry out completely before the next watering. Consider using a moisture‑meter or a simple “finger test” to keep watering consistent.

**Why this works**

- Excess water deprives roots of oxygen, causing them to suffocate and decay.
- Root rot reduces the plant’s ability to absorb water and nutrients, so the lower leaves—being the oldest—turn yellow first.
- Fixing drainage and allowing the soil to dry restores healthy root function, and the plant will usually recover new growth within a few weeks.

**Next steps (if needed)**

- If many leaves are yellowing or the plant looks wilted despite drier soil, look for other stressors: low humidity, nutrient deficiencies, or pests. A balanced house‑plant fertilizer (diluted to half strength) can help once the roots are healthy.
- Keep the plant in bright, indirect light, avoid direct sun, and maintain moderate humidity (40‑60 %). These conditions support vigorous growth and prevent further leaf stress.

By addressing watering and drainage first, you give your Monstera the best chance to bounce back and keep producing those iconic split leaves.
"""


private struct MetalSendComposerFixture: View {
    @FocusState private var focused: Bool
    var body: some View {
        ZStack {
            NexlyChatBackdrop()
            VStack(spacing: 16) {
                NexlyComposerBar(
                    text: .constant("Build anything..."),
                    isStreaming: false, canSend: true, focused: $focused,
                    onAttach: {}, onVoice: {}, onSearch: {},
                    onSend: {}, onStop: {}, onSubmit: {}
                )
                NexlyComposerBar(
                    text: .constant(""),
                    isStreaming: false, canSend: false, focused: $focused,
                    onAttach: {}, onVoice: {}, onSearch: {},
                    onSend: {}, onStop: {}, onSubmit: {}
                )
            }
            .padding(16)
        }
    }
}

private struct CompactComposerFixture: View {
    @FocusState private var focused: Bool
    var body: some View {
        NexlyComposerBar(
            text: .constant("A longer draft\nwith another line\nand a third line"),
            isStreaming: true, canSend: true, focused: $focused,
            onAttach: {}, onVoice: {}, onSearch: {}, onSend: {}, onStop: {}, onSubmit: {},
            compactHeight: true
        )
    }
}
