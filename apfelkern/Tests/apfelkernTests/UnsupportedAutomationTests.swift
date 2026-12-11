import Foundation
import Testing
@testable import apfelkern

@Test func removedAutomationOperationsFailWithoutSendingRequests() async throws {
  try await withClient(handler: { _ in
    Issue.record("Removed automation operations must not reach the server")
    return StubResponse(status: 500, body: Data())
  }) { client in
    await #expect(throws: UnsupportedOperation.self) { try await client.createSchedule([:]) }
    await #expect(throws: UnsupportedOperation.self) {
      try await client.updateSchedule("s1", patch: ["enabled": .bool(false), "name": .string("Changed")])
    }
    await #expect(throws: UnsupportedOperation.self) {
      try await client.previewAutomation(.init(cron: "0 9 * * *", timezone: "UTC"))
    }
  }
}
