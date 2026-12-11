import Foundation
import Synchronization
import Testing
@testable import apfelkern

private let made = "2026-11-05T10:00:00Z"

private func ok(_ body: String, status: Int = 200, delay: TimeInterval = 0) -> StubResponse {
  StubResponse(status: status, body: Data(body.utf8), delay: delay)
}

@MainActor
private func wait(_ done: () -> Bool) async throws {
  for _ in 0..<400 where !done() { try await Task.sleep(for: .milliseconds(5)) }
  #expect(done())
}

@MainActor @Test func retiredSharedSkillEditsRestoreTheOriginalRecord() async throws {
  try await withClient(handler: { request in
    // The board may reread its catalog after rollback, but must never send an edit.
    #expect(request.httpMethod == "GET")
    #expect(request.url?.path == "/prefix/v1/skills")
    return ok(#"{"error":"Catalog unavailable"}"#, status: 503)
  }, test: { client in
    let board = SharedSkillBoard()
    let original = SharedSkill(id: "s1", name: "Lint", instructions: "Check", description: "Keep me")
    board.skills = [original]
    var failure: String?
    board.save(skillID: "s1", name: "New", instructions: "Newer", client: client,
      onSaved: { _ in Issue.record("A retired action must not succeed") }, onFailure: { failure = $0 })
    #expect(board.skill("s1")?.name == "New")
    try await wait { board.pending.isEmpty }
    #expect(failure?.contains("no longer supported") == true)
    #expect(board.skills == [original])
    board.reset()
  })
}

@Test func bulkDeleteKeepsUnsupportedSharedSkillsSelected() async throws {
  try await withClient(handler: { request in
    #expect(request.url?.path == "/prefix/v1/agents/a1/skills/s2")
    return StubResponse(status: 204, body: Data())
  }, test: { client in
    let result = await runBulkSkillAction(.delete, picked: [
      SelectableSkill(id: "s1", name: "One"),
      SelectableSkill(id: "s2", name: "Two", agentID: "a1", ownerName: "Atlas")
    ], bots: [], client: client)
    #expect(result.failed == ["s1"])
    #expect(result.messages.map(\.text) == [
      "1 of 2 skills processed; 1 failed and remain selected.",
      "Failed One (Shared): This action is no longer supported by the server."
    ])
  })
}

@MainActor @Test func aSelectionKnowsWhenAGroupIsPartlyPicked() {
  let board = SkillBulkBoard()
  board.change(["a"], isOn: true)
  #expect(board.state(of: ["a", "b"]) == .some)
  board.change(["a", "b"], isOn: true)
  #expect(board.state(of: ["a", "b"]) == .all)
  board.change(["a", "b"], isOn: false)
  #expect(board.state(of: ["a", "b"]) == .none)
}

@MainActor @Test func theCatalogFiltersBySearchAndOwner() async throws {
  try await withClient(handler: { _ in
    let bot = #"{"id":"b1","name":"Triage","instructions":"Sort","createdAt":"\#(made)","updatedAt":"\#(made)","#
      + #""agentId":"a1","description":"","documents":[],"createdBy":"owner","sourceExecutionId":null,"#
      + #""useCount":0,"lastUsedAt":null,"state":"active","pinned":false}"#
    return ok("[\(bot)]")
  }, test: { client in
    let botSkills = BotSkillBoard()
    botSkills.refresh(agentID: "a1", client: client)
    try await wait { botSkills.isLoaded(agentID: "a1") }
    let agents = [Agent(id: "a1", name: "Atlas"), Agent(id: "a2", name: "Juniper")]
    let skills = [
      SharedSkill(id: "s1", name: "Lint", instructions: "Check", source: "shared"),
      SharedSkill(id: "d1", name: "Tasks", instructions: "Do", source: "bundled"),
      SharedSkill(id: "pending-skill-1", name: "New", instructions: "x", source: "shared")
    ]
    @MainActor func catalog(_ scope: SkillScope, _ search: String = "", hidden: Set<String> = []) -> SkillCatalog {
      SkillCatalog(skills: skills, agents: agents, botSkills: botSkills, hidden: hidden, scope: scope, search: search)
    }
    #expect(catalog(.all).visibleIDs == ["s1", "b1"])
    #expect(catalog(.all, " SORT ").visibleIDs == ["b1"])
    #expect(catalog(.shared).visibleIDs == ["s1"])
    #expect(catalog(.bot("a1")).visibleIDs == ["b1"])
    #expect(catalog(.defaults).visibleIDs.isEmpty)
    #expect(catalog(.all, hidden: ["s1"]).visibleIDs == ["b1"])
    #expect(catalog(.bot("a2")).visibleOwners.map(\.id) == ["a2"])
    #expect(catalog(.shared).visibleOwners.isEmpty)
    #expect(catalog(.shared, "check").visibleDefaults.isEmpty)
    #expect(catalog(.all).options.map(\.title) == [
      "All", "Shared (2)", "Atlas (1)", "Juniper", "Default (1)"
    ])
    #expect(catalog(.all).picked(["s1"]).map(\.label) == ["Lint (Shared)"])
  })
}

@Test func theAssignmentChangesTakeBotsToTheSelection() {
  let agents = [Agent(id: "a1", name: "A", sharedSkills: ["s"]), Agent(id: "a2", name: "B"),
                Agent(id: "a3", name: "C", sharedSkills: ["s"])]
  #expect(agents.using(skill: "s") == ["a1", "a3"])
  let changes = agents.assignmentChanges(skill: "s", selected: ["a2", "a3"])
  #expect(changes.map(\.agentID) == ["a1", "a2"])
  #expect(changes.map(\.enabled) == [false, true])
}

@Test func limitsCountAsTheServerCountsAndNeverSplitACharacter() {
  #expect(SkillLimits.name(String(repeating: "a", count: 101)).count == 100)
  #expect(SkillLimits.name(String(repeating: "a", count: 99) + "😀").utf16.count == 99)
  #expect(SkillLimits.instructions("short") == "short")
  #expect(SkillLimits.copyName(String(repeating: "a", count: 100)).count == 100)
}

@Test func aDiffKeepsItsLinesInOrder() {
  let lines = skillDiff(before: ["a", "b", "c", "d"], after: ["a", "x", "c", "y", "d"])
  #expect(lines.map { $0.kind.rawValue + $0.text } == [" a", "-b", "+x", " c", "+y", " d"])
  #expect(skillDiff(before: [], after: ["a"]).map(\.kind) == [.added])
  #expect(skippedSkillFilesNote([]) == nil)
  #expect(skippedSkillFilesNote(["a"]) == "Skips a")
}
