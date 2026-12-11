import Foundation
import Testing
@testable import apfelkern

// Shape returned by bot/apps/server/src/contract/api-responses.ts: agentResponse.
// Retired enabled/skills/sharedSkills/sharedMemory fields are deliberately absent.
func currentAgentResponse(lastMessage: String? = nil) throws -> Data {
  var response: [String: JSONValue] = [
    "id": .string("bot"), "name": .string("Ada"),
    "description": .string("Research"), "instructions": .string("Be precise"),
    "avatar": try JSONValue(encoding: BotAvatarDefinition.default(for: "bot")),
    "profileRevision": .string(String(repeating: "a", count: 64)),
    "memory": .string(""), "provider": .string("soma"), "model": .string("default"),
    "tools": .array([]), "mcpServers": .array([]), "delegates": .array([]),
    "createdAt": .string("2026-07-01"), "updatedAt": .string("2026-07-02"),
    "status": .string("idle")
  ]
  if let lastMessage { response["lastMessage"] = .string(lastMessage) }
  return try JSONEncoder().encode(response)
}

@Test func agentListDecodesCurrentServerProfilesAndPreviews() async throws {
  let response = try currentAgentResponse(lastMessage: "Ready")
  try await withClient(handler: { request in
    #expect(request.url?.path == "/prefix/v1/agents")
    return StubResponse(body: Data("[".utf8) + response + Data("]".utf8))
  }) { client in
    let agents = try await client.agents()
    let agent = try #require(agents.first)
    #expect(agent.name == "Ada")
    #expect(agent.provider == "soma")
    #expect(agent.lastMessage == "Ready")
    #expect(agent.enabled)
    #expect(agent.avatar == .default(for: "bot"))
  }
}

@Test func agentCreationDecodesCurrentServerProfile() async throws {
  let response = try currentAgentResponse()
  try await withClient(handler: { request in
    #expect(request.httpMethod == "POST")
    #expect(request.url?.path == "/prefix/v1/agents")
    let body = try requestJSON(request)
    #expect(body["name"] == .string("Ada"))
    #expect(body["enabled"] == nil)
    #expect(body["skills"] == nil)
    #expect(body["sharedMemory"] == nil)
    return StubResponse(status: 201, body: response)
  }) { client in
    let agent = try await client.createAgent(Agent(name: "Ada"))
    #expect(agent.id == "bot")
  }
}

@Test func agentPatchDecodesCurrentServerProfileAndPreservesNullOverrides() async throws {
  let response = try currentAgentResponse()
  try await withClient(handler: { request in
    #expect(request.httpMethod == "PATCH")
    #expect(request.url?.absoluteString.hasSuffix("/v1/agents/bot%2Fwith%20space") == true)
    let body = try requestJSON(request)
    #expect(body["desktopModel"] == .null)
    #expect(body["webSearchProvider"] == .null)
    return StubResponse(body: response)
  }) { client in
    let agent = try await client.updateAgent("bot/with space", patch: ["desktopModel": .null, "webSearchProvider": .null])
    #expect(agent.name == "Ada")
    #expect(agent.desktopModel == nil)
  }
}

@Test func agentDuplicationDecodesCurrentServerProfile() async throws {
  let response = try currentAgentResponse()
  try await withClient(handler: { request in
    #expect(request.httpMethod == "POST")
    #expect(request.url?.path == "/prefix/v1/agents/bot/duplicate")
    return StubResponse(status: 201, body: response)
  }) { client in
    let agent = try await client.duplicateAgent("bot")
    #expect(agent.name == "Ada")
  }
}
@Test func avatarPatchSendsTheChosenDefinition() async throws {
  let avatar = BotAvatarDefinition.default(for: "bot")
  let response = try currentAgentResponse()
  try await withClient(handler: { request in
    #expect(request.httpMethod == "PATCH")
    let body = try requestJSON(request)
    #expect(body["avatar"] == (try JSONValue(encoding: avatar)))
    #expect(body["name"] == nil)
    return StubResponse(body: response)
  }) { client in
    let saved = try await client.updateAgent("bot", patch: ["avatar": try JSONValue(encoding: avatar)])
    #expect(saved.avatar == avatar)
  }
}
