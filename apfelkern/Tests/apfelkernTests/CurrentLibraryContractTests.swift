import Foundation
import Testing
@testable import apfelkern

private let currentSkill = #"""
  {"id":"skill-1","agentId":"bot","name":"Planning","description":"Plan carefully",
   "instructions":"Make a plan","documents":[{"path":"references/check.md","content":"Check it"}],
   "createdBy":"bot","sourceExecutionId":null,"useCount":2,"lastUsedAt":null,"pinned":true,
   "createdAt":"2026-07-01","updatedAt":"2026-07-02"}
  """#

@Test func botSkillsDecodePackagesWithoutRemovedLifecycleState() async throws {
  try await withClient(handler: { request in
    #expect(request.url?.path == "/prefix/v1/agents/bot/skills")
    return StubResponse(body: Data("[\(currentSkill)]".utf8))
  }, test: { client in
    let skills = try await client.botSkills(agentID: "bot")
    #expect(skills == [BotSkill(id: "skill-1", agentID: "bot", name: "Planning",
      instructions: "Make a plan", pinned: true)])
  })
}

@Test func pinningSendsOnlyTheSupportedLifecycleField() async throws {
  try await withClient(handler: { request in
    #expect(request.httpMethod == "PATCH")
    #expect(request.url?.path == "/prefix/v1/agents/bot/skills/skill-1")
    #expect((try? requestJSON(request)) == .object(["pinned": .bool(true)]))
    return StubResponse(body: Data(currentSkill.utf8))
  }, test: { client in
    let skill = try await client.setBotSkillPinned(agentID: "bot", skillID: "skill-1", pinned: true)
    #expect(skill.pinned)
    #expect(skill.name == "Planning")
  })
}

@Test func changesDecodeCurrentSkillSnapshotsWithoutLifecycleState() async throws {
  let response = """
    [{"id":"change-1","agentId":"bot","actor":"bot","target":"skill","targetId":"skill-1",
      "action":"create","before":null,"after":\(currentSkill),"source":null,"revertsId":null,
      "createdAt":"2026-07-02"}]
    """
  try await withClient(handler: { request in
    let query = request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?.queryItems
    #expect(query?.contains(URLQueryItem(name: "agentId", value: "bot")) == true)
    #expect(query?.contains(URLQueryItem(name: "before", value: "change-2")) == true)
    #expect(query?.contains(URLQueryItem(name: "limit", value: "20")) == true)
    return StubResponse(body: Data(response.utf8))
  }, test: { client in
    let changes = try await client.changes(agentID: "bot", before: "change-2", limit: 20)
    let change = try #require(changes.first)
    #expect(change.title == "Planning")
    #expect(change.before == nil)
    guard case .skill(let skill) = change.after else { Issue.record("Expected skill snapshot"); return }
    #expect(skill.description == "Plan carefully")
    #expect(skill.documents == [SkillDocument(path: "references/check.md", content: "Check it")])
  })
}
@Test func revertingDecodesTheRecordedSkillChangeWithoutLifecycleState() async throws {
  let response = """
    {"id":"revert-1","agentId":"bot","actor":"owner","target":"skill","targetId":"skill-1",
     "action":"revert","before":\(currentSkill),"after":null,"source":null,"revertsId":"change-1",
     "createdAt":"2026-07-03"}
    """
  try await withClient(handler: { request in
    #expect(request.httpMethod == "POST")
    #expect(request.url?.path == "/prefix/v1/changes/change-1/revert")
    return StubResponse(status: 201, body: Data(response.utf8))
  }, test: { client in
    let change = try await client.revertChange("change-1")
    #expect(change.id == "revert-1")
    #expect(change.action == .revert)
    #expect(change.title == "Planning")
    #expect(change.after == nil)
  })
}

@Test func skillCatalogDecodesOnlyBundledServerFiles() async throws {
  try await withClient(handler: { request in
    #expect(request.url?.path == "/prefix/v1/skills")
    return StubResponse(body: Data(#"""
      [{"id":"common:tasks/SKILL.md","name":"Tasks","description":"Complete tasks",
        "instructions":"Do the work","path":"tasks/SKILL.md","source":"bundled"}]
      """#.utf8))
  }, test: { client in
    let skills = try await client.sharedSkills()
    #expect(skills.count == 1)
    #expect(skills.first?.isDefault == true)
    #expect(skills.first?.path == "tasks/SKILL.md")
    #expect(skills.first?.description == "Complete tasks")
  })
}

@Test func pinningRejectsAMissingServerRecord() async throws {
  try await withClient(handler: { _ in
    StubResponse(body: Data("null".utf8))
  }, test: { client in
    await #expect(throws: (any Error).self) {
      try await client.setBotSkillPinned(agentID: "bot", skillID: "missing", pinned: false)
    }
  })
}

@MainActor @Test func retiredSkillCreationRollsBackTheProvisionalRecord() async throws {
  try await withClient(handler: { request in
    // The rollback refreshes the list. Only the creation request is retired.
    #expect(request.httpMethod == "GET")
    #expect(request.url?.path == "/prefix/v1/agents/bot/skills")
    return StubResponse(body: Data("[]".utf8))
  }, test: { client in
    let board = BotSkillBoard()
    var failure: String?
    board.save(agentID: "bot", name: "Planning", instructions: "Make a plan", client: client) {
      failure = $0
    }
    #expect(board.skills(agentID: "bot").map(\.name) == ["Planning"])
    for _ in 0..<100 where failure == nil { await Task.yield() }
    #expect(failure?.contains("no longer supported") == true)
    #expect(board.skills(agentID: "bot").isEmpty)
    #expect(board.pending.isEmpty)
  })
}

@Test func libraryFileListingUsesTheServerPaginationContract() async throws {
  try await withClient(handler: { request in
    #expect(request.httpMethod == "GET")
    #expect(request.url?.path == "/prefix/v1/agents/bot/files")
    let query = request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?.queryItems
    #expect(query?.contains(URLQueryItem(name: "before", value: "0b7c6a9e-7d3f-4c55-9d1a-1f1e5b2f3a41")) == true)
    #expect(query?.contains(URLQueryItem(name: "limit", value: "20")) == true)
    return StubResponse(body: Data(#"""
      [{"id":"0b7c6a9e-7d3f-4c55-9d1a-1f1e5b2f3a40","name":"Notes.txt",
        "mimeType":"text/plain","size":3,"createdAt":"2026-07-02"}]
      """#.utf8))
  }, test: { client in
    let files = try await client.invoke {
      try await $0.listFiles(.init(path: .init(id: "bot"),
        query: .init(before: "0b7c6a9e-7d3f-4c55-9d1a-1f1e5b2f3a41", limit: 20)))
        .ok.body.json
    }
    #expect(files.map(\.name) == ["Notes.txt"])
    #expect(files.first?.size == 3)
  })
}

@Test func libraryDeletionAcceptsTheServersEmptyResponse() async throws {
  let id = "0b7c6a9e-7d3f-4c55-9d1a-1f1e5b2f3a40"
  try await withClient(handler: { request in
    #expect(request.httpMethod == "DELETE")
    #expect(request.url?.path == "/prefix/v1/agents/bot/files/" + id)
    return StubResponse(status: 204, body: Data())
  }, test: { client in
    try await client.invoke { _ = try await $0.deleteFile(.init(path: .init(id: "bot", fileId: id))).noContent }
  })
}
