import Foundation
import Synchronization
import Testing
@testable import apfelkern

@Test func generatedSuccessUsesInjectedSessionAndAuthentication() async throws {
  try await withClient(handler: { request in
    #expect(request.httpMethod == "GET")
    #expect(request.url?.path == "/prefix/v1/capabilities")
    #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-token")
    #expect(request.timeoutInterval == 20)
    return StubResponse(body: Data(#"{"coding":true,"desktop":false,"jobKinds":["coding"],"future":1}"#.utf8))
  }) { client in
    let capabilities = try await client.capabilities()
    #expect(capabilities.coding)
  }
}

@Test func generatedAuthenticationFailurePreservesAPIError() async throws {
  try await withClient(token: "", handler: { request in
    #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
    return StubResponse(status: 401, contentType: "text/plain", body: Data(" Unauthorized \n".utf8))
  }) { client in
    do {
      _ = try await client.agents()
      Issue.record("Expected authentication failure")
    } catch let error as APIError {
      #expect(error.statusCode == 401)
      #expect(error.method == "GET")
      #expect(error.path == "/v1/agents")
      #expect(error.body == "Unauthorized")
    }
  }
}

@Test func generatedAPIErrorsKeepBoundedBodiesAndStatus() async throws {
  try await withClient(handler: { _ in
    StubResponse(status: 503, contentType: "text/html", body: Data(repeating: 65, count: 20_000))
  }) { client in
    do {
      _ = try await client.capabilities()
      Issue.record("Expected API error")
    } catch let error as APIError {
      #expect(error.statusCode == 503)
      #expect(error.body.utf8.count == 8 << 10)
    }
  }
}

@Test func generatedAttachmentOperationEscapesPathAndReturnsBytes() async throws {
  let bytes = Data([0, 255, 13, 10, 128])
  try await withClient(handler: { request in
    #expect(request.url?.absoluteString.hasSuffix("/v1/agents/bot/attachments/entry%2Fwith%20space/2") == true)
    return StubResponse(contentType: "image/png", body: bytes)
  }) { client in
    let attachment = try await client.attachment("bot", entryID: "entry/with space", index: 2)
    #expect(attachment == bytes)
  }
}

@Test func generatedMessagesCarryFileIDsWithAttachmentTimeout() async throws {
  let requests = Mutex(0)
  let execution = #"""
    {"id":"run","agentId":"bot","conversationId":"chat","scheduleId":null,"submissionId":null,
     "requestId":"request","prompt":"hello","status":"pending","error":null,"createdAt":"now","updatedAt":"now"}
    """#
  try await withClient(handler: { request in
    requests.withLock { $0 += 1 }
    #expect(request.timeoutInterval == 120)
    #expect(request.httpMethod == "POST")
    #expect(request.url?.path == "/prefix/v1/agents/bot/messages")
    let body = try requestJSON(request)
    #expect(body["timezone"] == .string("Europe/Berlin"))
    #expect(body["replyTo"] == nil)
    #expect(body["attachments"] == nil)
    #expect(body["files"] == .array([.string("f1"), .string("f2")]))
    return StubResponse(status: 202, body: Data(execution.utf8))
  }) { client in
    try await client.sendChatMessage("bot", content: "hello", requestID: "request", replyTo: "",
      files: ["f1", "f2"], timezone: "Europe/Berlin")
  }
  #expect(requests.withLock { $0 } == 1)
}

private let uploadedFile = #"""
  {"file":{"id":"0b7c6a9e-7d3f-4c55-9d1a-1f1e5b2f3a40","name":"Trip plan ü.png","mimeType":"image/png",
   "size":5,"createdAt":"now"},"existed":false}
  """#

@Test func uploadsSendRawBytesWithTheFileNameAndType() async throws {
  let bytes = Data([0, 255, 13, 10, 128])
  let file = PendingAttachment(name: "Trip plan ü+&.png", mimeType: "image/png", data: bytes)
  let paths = Mutex<[String]>([])
  try await withClient(handler: { request in
    paths.withLock { $0.append(request.url?.path ?? "") }
    #expect(request.httpMethod == "POST")
    #expect(request.timeoutInterval == 120)
    #expect(request.value(forHTTPHeaderField: "Content-Type") == "image/png")
    #expect(request.value(forHTTPHeaderField: "X-File-Name") == "Trip%20plan%20%C3%BC%2B%26.png")
    #expect(requestBody(request) == bytes)
    return StubResponse(status: 201, body: Data(uploadedFile.utf8))
  }) { client in
    let botFile = try await client.uploadFile("bot", file)
    #expect(botFile == "0b7c6a9e-7d3f-4c55-9d1a-1f1e5b2f3a40")
  }
  #expect(paths.withLock { $0 } == ["/prefix/v1/agents/bot/files"])
}

@Test func filesDownloadByID() async throws {
  let bytes = Data([137, 80, 78, 71])
  let paths = Mutex<[String]>([])
  try await withClient(handler: { request in
    paths.withLock { $0.append(request.url?.path ?? "") }
    #expect(request.httpMethod == "GET")
    return StubResponse(contentType: "application/octet-stream", body: bytes)
  }) { client in
    let botFile = try await client.file("bot", fileID: "f1")
    #expect(botFile == bytes)
  }
  #expect(paths.withLock { $0 } == ["/prefix/v1/agents/bot/files/f1"])
}

@Test func nullableGeneratedResourceFailsWithoutFabricatingAnAgent() async throws {
  try await withClient(handler: { _ in StubResponse(body: Data("null".utf8)) }) { client in
    await #expect(throws: DecodingError.self) { try await client.updateAgent("bot", patch: [:]) }
  }
}

@Test func automationEditsAreRejectedRatherThanSilentlyDroppingFields() async throws {
  try await withClient(handler: { _ in
    Issue.record("Unsupported edits must not reach the server")
    return StubResponse(status: 500, body: Data())
  }) { client in
    await #expect(throws: UnsupportedOperation.self) {
      try await client.updateSchedule("task", patch: ["cron": .null])
    }
  }
}

@Test func generatedScheduleRunRetainsExecutionNavigationAndDetails() async throws {
  let response = #"""
    {"admitted":true,"result":{"id":"run","agentId":"bot","conversationId":"chat","status":"pending",
     "prompt":"hello","error":null,"createdAt":"2026-07-01","updatedAt":"2026-07-02"}}
    """#
  try await withClient(handler: { _ in StubResponse(status: 202, body: Data(response.utf8)) }) { client in
    let execution = try await client.runSchedule("task")
    #expect(execution.id == "run")
    #expect(execution.agentId == "bot")
    #expect(execution.conversationId == "chat")
    #expect(execution.status == "pending")
    #expect(execution.prompt == "hello")
    #expect(execution.error == nil)
    #expect(execution.createdAt == "2026-07-01")
    #expect(execution.updatedAt == "2026-07-02")
  }
}

@Test(arguments: [
  #"{"admitted":false,"result":{"id":"rejected","status":"pending"}}"#,
  #"{"admitted":true}"#,
  #"{"admitted":true,"result":{"status":"pending"}}"#
]) func generatedScheduleRunRejectsUnadmittedOrMissingResult(_ response: String) async throws {
  try await withClient(handler: { _ in StubResponse(status: 202, body: Data(response.utf8)) }) { client in
    await #expect(throws: DecodingError.self) { try await client.runSchedule("task") }
  }
}

@Test func generatedSSESkipsUnknownFramesAndHeartbeats() async throws {
  let preview = #"{"type":"chat-preview","agentId":"bot","agentName":"Bot","lastMessage":"hello"}"#
  let stream = "event: heartbeat\r\ndata: {}\r\n\r\nevent: future\ndata: invalid\n\nevent: activity\rdata: " + preview + "\r\r"
  let received = Mutex<[String]>([])
  try await withClient(handler: { request in
    #expect(request.timeoutInterval == serverSentEventsIdleTimeout)
    return StubResponse(contentType: "text/event-stream", body: Data(stream.utf8))
  }) { client in
    do {
      try await client.activityEvents { payload in received.withLock { $0.append(payload) } }
    } catch is SSEClosedError {
      #expect(received.withLock { $0 } == [preview])
    }
  }
}

@Test func generatedOperationCancelsTheInjectedSessionTask() async throws {
  let (requests, continuation) = AsyncStream<Void>.makeStream()
  try await withClient(handler: { _ in
    continuation.yield(())
    return StubResponse(body: Data(), hold: true)
  }) { client in
    let task = Task { try await client.capabilities() }
    var iterator = requests.makeAsyncIterator()
    _ = await iterator.next()
    task.cancel()
    await #expect(throws: CancellationError.self) { try await task.value }
  }
  continuation.finish()
}

@Test func generatedActivityFacadeRejectsSparseReplies() throws {
  let sparse = #"{"type":"reply","agentId":"bot","agentName":"Bot"}"#
  #expect(throws: (any Error).self) {
    try JSONDecoder().decode(ActivityEvent.self, from: Data(sparse.utf8))
  }
  let preview = #"{"type":"chat-preview","agentId":"bot","agentName":"Bot","lastMessage":"hello","future":true}"#
  let event = try JSONDecoder().decode(ActivityEvent.self, from: Data(preview.utf8))
  #expect(event.lastMessage == "hello")
  #expect(try JSONDecoder().decode(ActivityEvent.self, from: JSONEncoder().encode(event)) == event)
}

@Test func activityStreamDeliversPinsSeparately() throws {
  let lines = ["event: pins", #"data: {"pinnedConversations":["agent:g"]}"#]
  var parser = SSEParser(accepting: ["activity", "pins"])
  for line in lines { #expect(try parser.feedEvent(line) == nil) }
  let event = try #require(try parser.feedEvent(""))
  #expect(event.event == "pins")
  #expect(event.payload == #"{"pinnedConversations":["agent:g"]}"#)
  var activityOnly = SSEParser(accepting: ["activity"])
  for line in lines { _ = try activityOnly.feedEvent(line) }
  #expect(try activityOnly.feedEvent("") == nil)
}

@Test func theActivityStreamHandsPinsToTheirOwnCallback() async throws {
  let stream = "event: pins\ndata: {\"pinnedConversations\":[\"agent:a\"]}\n\n"
  let pins = Mutex<[[String]]>([])
  let activity = Mutex(0)
  try await withClient(handler: { _ in
    StubResponse(contentType: "text/event-stream", body: Data(stream.utf8))
  }) { client in
    do {
      try await client.activityEvents(
        onEvent: { _ in activity.withLock { $0 += 1 } },
        onPins: { keys in pins.withLock { $0.append(keys) } })
    } catch is SSEClosedError {}
  }
  #expect(pins.withLock { $0 } == [["agent:a"]])
  #expect(activity.withLock { $0 } == 0)
}

@Test func savedMemoryDraftsPreserveTheirSource() throws {
  let memories = #"""
    [{"id":"a","agentId":"ada","content":"older","source":null,"createdAt":"now","updatedAt":"now"},
     {"id":"b","agentId":"ada","content":"Leaves Friday","createdAt":"now","updatedAt":"now",
      "source":{"kind":"task","scheduleId":"trip","name":"Trip"}}]
    """#
  let result = try JSONDecoder().decode([Memory].self, from: Data(memories.utf8))
  #expect(result.map(\.source) == [nil, MemorySource(kind: "task", name: "Trip", scheduleId: "trip")])
}
