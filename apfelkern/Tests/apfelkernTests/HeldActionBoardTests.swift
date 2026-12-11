import Foundation
import Testing
@testable import apfelkern

@Test func removedHeldActionOperationsFailWithoutSendingRequests() async throws {
  try await withClient(handler: { _ in
    Issue.record("Removed held-action operations must not reach the server")
    return StubResponse(status: 500, body: Data())
  }) { client in
    await #expect(throws: UnsupportedOperation.self) { try await client.heldActions("a1") }
    await #expect(throws: UnsupportedOperation.self) { try await client.approveHeldAction("a1", id: "h1") }
    await #expect(throws: UnsupportedOperation.self) {
      try await client.declineHeldAction("a1", id: "h1", reason: "No")
    }
  }
}

@MainActor @Test func unavailableHeldActionsDoNotPollOrPretendToBeDecided() async throws {
  try await withClient(handler: { _ in
    Issue.record("Unavailable held actions must not reach the server")
    return StubResponse(status: 500, body: Data())
  }) { client in
    let board = HeldActionBoard()
    board.select("a1")
    let message = Message(id: "m1", role: "event", kind: HeldActionEvent.messageKind,
                          heldAction: HeldActionEvent(id: "h1", job: "checkout"))
    board.refreshIfChanged(messages: [message], client: client)
    for _ in 0..<100 where board.state(of: "h1") != .outcome("Unavailable") {
      try await Task.sleep(for: .milliseconds(5))
    }
    #expect(board.state(of: "h1") == .outcome("Unavailable"))
    #expect(!board.isReady("h1"))
    #expect(!board.needsPolling)
  }
}
