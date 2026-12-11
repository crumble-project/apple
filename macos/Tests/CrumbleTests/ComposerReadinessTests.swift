import apfelkern
import AppKit
import SwiftUI
import Testing

@testable import Crumble

extension MentionComposerTests {
    @MainActor @Test func returnWaitsForReadinessWithoutBlockingTheDraft() async throws {
        _ = NSApplication.shared
        let (client, controller) = ControlledDeliveryProtocol.client()
        let model = AppModel(client: client)
        model.selectAgent("a1")
        defer { model.cancelStream(preservingWork: false) }
        for _ in 0..<100 where model.snapshot == nil { try await Task.sleep(for: .milliseconds(10)) }
        try #require(model.snapshot != nil)
        model.draft = "Draft"
        let agent = Agent(id: "a1", name: "Atlas")
        let view = NSHostingView(rootView: Composer(agent: agent, ready: false).environment(model))
        let window = NSWindow(
            contentRect: NSRect(x: -10_000, y: -10_000, width: 600, height: 200), styleMask: [.titled],
            backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(300))
        let editor = window.firstResponder as? NSTextView
        try #require(editor != nil)
        try pressReturn(in: window)
        #expect(await controller.observedPostCount() == 0)
        #expect(model.draft == "Draft")
        view.rootView = Composer(agent: agent, ready: true).environment(model)
        try await Task.sleep(for: .milliseconds(100))
        try pressReturn(in: window)
        for _ in 0..<100 {
            if await controller.observedPostCount() == 1 { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(await controller.observedPostCount() == 1)
    }

    @MainActor private func pressReturn(in window: NSWindow) throws {
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            let event = try #require(NSEvent.keyEvent(
                with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, characters: "\r", charactersIgnoringModifiers: "\r",
                isARepeat: false, keyCode: 36))
            window.sendEvent(event)
        }
    }
}
