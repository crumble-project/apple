import apfelkern
import Foundation
import Testing
@testable import Crumble

extension APIClientTests {
  @MainActor @Test func unsupportedCallTranscriptFailsWithoutServerSuccess() async throws {
    let model = AppModel(client: StubProtocol.client { _ in
      Issue.record("Removed call transcripts must not reach the server")
      return (200, "{}")
    })
    model.selectedAgentID = "a1"
    let details: JSONValue = .object([
      "id": .string("r1"), "agentId": .string("a1"), "number": .string("+4930123456"),
      "callee": .string("Dr. Weber"), "goal": .string("Book a visit"), "opening": .string("Hello"),
      "status": .string("calling"), "requestedAt": .string("2026-11-05")
    ])
    let message = Message(id: "m1", role: "toolResult", toolName: CallRequest.toolName, toolDetails: details)
    model.openCall(try #require(CallRequest(message: message)))
    await model.watchCallTranscript()
    #expect(model.openCall?.failed == true)
    #expect(model.openCall?.loaded == false)
    #expect(model.openCall?.lines.isEmpty == true)
  }
}
