import Foundation
import Testing

@testable import apfelkern

struct ReplyPresentationTests {
    @Test func noticeKindFollowsWhatTheReplyWaitsFor() {
        func kind(_ waitingFor: String?) -> NoticeKind {
            NoticeKind(ActivityEvent(type: "reply", agentId: "a", agentName: "A", waitingFor: waitingFor))
        }
        #expect(kind(nil) == .reply && kind(nil).soundFile == nil)
        #expect(kind("approval").soundFile == "notice-approval.wav")
        #expect(kind("credential").soundFile == "notice-credential.wav")
        #expect(kind("login") == .credential)
    }

    @Test func aReplyEventKeepsWhatItWaitsFor() throws {
        let event = ActivityEvent(
            eventId: "e", serverId: "s", createdAt: "now", type: "reply", agentId: "a", agentName: "A",
            origin: "owner", preview: "Key?", waitingFor: "login")
        let decoded = try JSONDecoder().decode(ActivityEvent.self, from: JSONEncoder().encode(event))
        #expect(decoded.waitingFor == "login")
    }

    @Test func aReplyShowsTheServersPresentationAndKeepsItsRawText() throws {
        let wire = try JSONDecoder().decode(Components.Schemas.TranscriptMessage.self, from: Data(#"""
            {"id":"a:1:0","entryId":"a:1","role":"assistant","content":"Pack light ([source](https://example.com/a)).",
             "replyReferences":[],
             "presentation":{"text":"Pack light.","citations":[
               {"href":"https://example.com/a","title":"Guide","site":"example.com"}]}}
            """#.utf8))
        let message = try Message(wire: wire)
        #expect(message.text == "Pack light ([source](https://example.com/a)).")
        #expect(message.presentedText == "Pack light.")
        #expect(message.citations == [Citation(href: "https://example.com/a", site: "example.com", title: "Guide")])

        let plain = Message(id: "2", role: "assistant", content: .string("See [source](https://example.com/a)."))
        #expect(plain.presentedText == "See [source](https://example.com/a).")
        #expect(plain.citations.isEmpty)
    }

    @Test func aBotReplyIsLabelledWithItsBot() {
        let reply = Message(
            id: "1", role: "assistant", content: .string("Hi"), origin: MessageOrigin(kind: "bot", name: "Ada"))
        #expect(messageLabel(reply) == "Ada")
        #expect(messageLabel(Message(id: "2", role: "assistant", content: .string("Hi"))) == "Agent")
    }
}
