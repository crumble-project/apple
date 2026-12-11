import apfelkern
import Foundation
import Testing

@testable import Crumble

extension APIClientTests {
    @MainActor @Test func retiredMemoryOverviewShowsAnErrorWithoutSelectingABot() async throws {
        let client = StubProtocol.client { request in
            if request.url?.path == "/v1/agents" {
                return (200, agentFixture(#"[{"id":"a1","name":"Atlas"}]"#))
            }
            Issue.record("Retired memory routes must not reach the server")
            return (404, "")
        }
        let model = AppModel(client: client)
        model.openPanel(.memory)
        for _ in 0..<100 where model.loading { try await Task.sleep(for: .milliseconds(10)) }
        #expect(!model.loading)
        #expect(model.workspaceRoute == .memory)
        #expect(model.route == nil)
        #expect(model.selectedAgentID.isEmpty)
        #expect(model.sharedMemories.isEmpty)
        #expect(model.agentMemories.isEmpty)
        #expect(model.errorText.contains("no longer supported"))
    }

    @MainActor @Test func retiredMemoryEditRestoresTheEntryOwnerAndDraft() async throws {
        let model = AppModel(client: StubProtocol.client { _ in
            Issue.record("Retired memory writes must not reach the server")
            return (200, "{}")
        })
        model.workspaceRoute = .memory
        model.agentMemories = ["a2": [Memory(id: "m2", content: "Only Beacon")]]
        model.openMemoryForm("m2", agentID: "a2")
        model.memoryDraft?.content = "Updated"
        model.saveMemory()
        for _ in 0..<100 where model.loading { try await Task.sleep(for: .milliseconds(10)) }
        #expect(!model.loading)
        #expect(model.agentMemories["a2"]?.map(\.content) == ["Only Beacon"])
        #expect(model.memoryDraft?.content == "Updated")
        #expect(model.memoryDraft?.agentID == "a2")
        #expect(model.selectedAgentID.isEmpty)
        #expect(model.errorText.contains("no longer supported"))
    }

    @MainActor @Test func savingTheEditorLeavesSkillsAndAssignmentsAlone() async throws {
        let client = StubProtocol.client { _ in (200, agentFixture(#"{"id":"a1"}"#)) }
        let model = AppModel(client: client)
        model.agents = [Agent(id: "a1", name: "Atlas", model: "example")]
        var draft = AgentDraft(agent: model.agents[0])
        draft.skills = [Skill(name: "Stale", instructions: "From when the editor opened")]
        draft.sharedSkills = ["stale"]
        model.agentDraft = draft
        model.agents[0].sharedSkills = ["newer"]
        model.saveAgentEditor()
        #expect(model.agents[0].sharedSkills == ["newer"])
        while model.loading { try await Task.sleep(for: .milliseconds(10)) }
        let patch = try #require(StubProtocol.requests.first { $0.httpMethod == "PATCH" })
        let body = try JSONDecoder().decode(JSONValue.self, from: #require(patch.httpBody))
        #expect(body["skills"] == nil && body["sharedSkills"] == nil)
    }

    @MainActor @Test func retiredBotSkillCreationRestoresDraftInTheEditor() async throws {
        let model = AppModel(client: StubProtocol.client { request in
            if request.httpMethod != "GET" { Issue.record("Retired skill writes must not reach the server") }
            return (200, "[]")
        })
        model.agents = [Agent(id: "a1", name: "Atlas")]
        model.agentDraft = AgentDraft(agent: model.agents[0])
        model.openPersonalSkillForm(agentID: "a1")
        model.skillDraft?.name = "Updated"
        model.skillDraft?.instructions = "Updated instructions"
        model.saveSkill()
        #expect(model.skillDraft == nil)
        #expect(model.botSkillBoard.skills(agentID: "a1").map(\.name) == ["Updated"])
        while !model.botSkillBoard.pending.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        #expect(model.botSkillBoard.skills(agentID: "a1").isEmpty)
        #expect(model.skillDraft?.name == "Updated")
        #expect(model.errorText.contains("no longer supported"))
        model.botSkillBoard.reset()
    }

    @MainActor @Test func retiredSharedSkillAssignmentPreservesNewerAgentFields() async throws {
        let model = AppModel(client: StubProtocol.client { _ in
            Issue.record("Retired assignments must not reach the server")
            return (200, "[]")
        })
        model.agents = [Agent(id: "a1", name: "Atlas", sharedSkills: [])]
        model.setSharedSkill("s1", for: "a1", enabled: true)
        model.agents[0].name = "Atlas renamed while saving"
        while model.loading { try await Task.sleep(for: .milliseconds(10)) }
        #expect(model.agents[0].name == "Atlas renamed while saving")
        #expect(model.agents[0].sharedSkills == [])
        #expect(model.errorText.contains("no longer supported"))
    }

    @MainActor @Test func retiredSharedSkillDeleteRestoresTheBotsThatUsedIt() async throws {
        let model = AppModel(client: StubProtocol.client { request in
            guard request.httpMethod == "GET" else {
                Issue.record("Retired skill deletes must not reach the server")
                return (200, "{}")
            }
            return (200, #"[{"id":"s1","name":"Lint","instructions":"Check","source":"shared","#
                + #""createdAt":"2026-11-05T10:00:00Z","updatedAt":"2026-11-05T10:00:00Z"}]"#)
        })
        model.sharedSkills = [SharedSkill(id: "s1", name: "Lint", instructions: "Check")]
        model.agents = [Agent(id: "a1", name: "Atlas", sharedSkills: ["s1"])]
        model.deleteSharedSkill("s1")
        #expect(model.sharedSkills.isEmpty)
        #expect(model.agents[0].sharedSkills == [])
        while !model.sharedSkillBoard.pending.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
        #expect(model.sharedSkills.map(\.id) == ["s1"])
        #expect(model.agents[0].sharedSkills == ["s1"])
        #expect(model.sharedSkillBoard.error?.contains("no longer supported") == true)
        model.sharedSkillBoard.reset()
    }

    @MainActor @Test func retiredSharedSkillCreationRestoresItsDraftWithoutAssigningBots() async throws {
        let model = AppModel(client: StubProtocol.client { request in
            if request.httpMethod != "GET" { Issue.record("Retired skill writes must not reach the server") }
            return (200, "[]")
        })
        model.workspaceRoute = .skills
        model.agents = [Agent(id: "a1", name: "Atlas", sharedSkills: [])]
        model.openSkillForm("")
        model.skillDraft?.name = "Lint"
        model.skillDraft?.instructions = "Check"
        model.skillDraft?.usedBy = ["a1"]
        model.saveSkill()
        #expect(model.skillDraft == nil)
        while !model.sharedSkillBoard.pending.isEmpty || model.loading {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(model.agents[0].sharedSkills == [])
        #expect(model.sharedSkills.isEmpty)
        #expect(model.skillDraft?.name == "Lint")
        #expect(model.skillDraft?.usedBy == ["a1"])
        #expect(model.errorText.contains("no longer supported"))
        model.sharedSkillBoard.reset()
    }
}
