import Foundation
import Testing
@testable import apfelkern

@Test func historicalCallRequestsRemainReadableWithoutGeneratedRequestTypes() throws {
  let details: JSONValue = .object([
    "id": .string("r1"), "agentId": .string("a1"), "number": .string("+4930123456"),
    "callee": .string("Dr. Weber"), "goal": .string("Book a visit"), "opening": .string("Hello"),
    "status": .string("ended"), "outcome": .string("busy"), "requestedAt": .string("2026-11-05")
  ])
  let message = Message(id: "m1", role: "toolResult", toolName: CallRequest.toolName, toolDetails: details)
  let request = try #require(CallRequest(message: message))
  #expect(request.id == "r1")
  #expect(request.callee == "Dr. Weber")
  #expect(request.status == .ended)
  #expect(request.outcome == .busy)
}

@Test func removedCallOperationsFailWithoutSendingRequests() async throws {
  try await withClient(handler: { _ in
    Issue.record("Removed call operations must not reach the server")
    return StubResponse(status: 500, body: Data())
  }) { client in
    await #expect(throws: UnsupportedOperation.self) { try await client.callRequests("a1") }
    await #expect(throws: UnsupportedOperation.self) { try await client.approveCallRequest("a1", id: "r1") }
    await #expect(throws: UnsupportedOperation.self) { try await client.declineCallRequest("a1", id: "r1") }
    await #expect(throws: UnsupportedOperation.self) { try await client.callRequestTranscript("a1", id: "r1") }
  }
}

@MainActor @Test func historicalCallRequestsNeverStartPolling() throws {
  let board = CallRequestBoard()
  board.select("a1")
  #expect(!board.needsPolling)
}
