import Foundation
import Synchronization
import Testing
@testable import apfelkern

@Test func botChatEventsRequestLiveReplyText() async throws {
  let received = Mutex<[String]>([])
  try await withClient(handler: { request in
    #expect(request.url?.path == "/prefix/v1/agents/bot/events")
    let query = URLComponents(url: try #require(request.url), resolvingAgainstBaseURL: false)?.queryItems
    #expect(query?.contains(URLQueryItem(name: "partial", value: "true")) == true)
    let snapshot = #"{"agentId":"bot","conversationId":"chat","conversation":{"id":"chat","agentId":"bot","#
      + #""title":"","createdAt":"now","updatedAt":"now"},"messages":[],"hasMore":false,"oldestEntryId":null,"#
      + #""partial":"Writing a reply","status":"running","working":"writing","updatedAt":1,"error":null}"#
    return StubResponse(contentType: "text/event-stream", body: Data("event: snapshot\ndata: \(snapshot)\n\n".utf8))
  }, test: { client in
    do {
      try await client.chatEvents("bot") { payload in received.withLock { $0.append(payload) } }
    } catch is SSEClosedError {
      let payload = try #require(received.withLock { $0.first })
      let snapshot = try JSONDecoder().decode(ChatSnapshot.self, from: Data(payload.utf8))
      #expect(snapshot.partial == "Writing a reply")
      #expect(snapshot.isRunning)
    }
  })
}
