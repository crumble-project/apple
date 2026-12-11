import Foundation
import Testing
@testable import apfelkern

private let currentBotRequest = #"""
{"id":"r1","agentId":"a1","reason":"Research","status":"pending",
 "createdAgentId":null,"requestedAt":"2026-11-05T10:00:00Z","decidedAt":null,
 "proposal":{"name":"Scout","description":"Researcher","instructions":"Be brief",
 "memory":"Remember the owner's research preferences","provider":"soma","model":"default",
 "tools":[],"mcpServers":[],"delegates":[]}}
"""#

@Test func editingACurrentBotRequestPreservesItsProposedMemory() async throws {
  try await withClient(handler: { _ in
    StubResponse(body: Data("[\(currentBotRequest)]".utf8))
  }, test: { client in
    let request = try #require(try await client.botRequests("a1").first)
    var edited = request.proposal
    edited.name = "Research Scout"
    let proposal = try request.proposal(editedTo: edited)
    #expect(proposal["name"] == .string("Research Scout"))
    #expect(proposal["memory"] == .string("Remember the owner's research preferences"))
  })
}

@Test func approvingAnEditedBotRequestSendsItsProposedMemory() async throws {
  let agent = try JSONDecoder().decode(JSONValue.self, from: currentAgentResponse())
  try await withClient(handler: { request in
    #expect(request.httpMethod == "POST")
    #expect(request.url?.path == "/prefix/v1/agents/a1/bot-requests/r1/approve")
    let body = try requestJSON(request)
    #expect(body["proposal"]?["memory"] == .string("Remember the owner's research preferences"))
    #expect(body["proposal"]?["enabled"] == nil)
    #expect(body["proposal"]?["skills"] == nil)
    #expect(body["proposal"]?["sharedMemory"] == nil)
    return StubResponse(body: Data("{\"request\":\(currentBotRequest),\"agent\":\(agent.prettyPrinted)}".utf8))
  }, test: { client in
    let document = try JSONDecoder().decode(JSONValue.self, from: Data(currentBotRequest.utf8))
    let request = try BotRequest(document: document)
    let result = try await client.approveBotRequest(
      "a1", id: "r1", proposal: request.proposal(editedTo: request.proposal))
    #expect(result.agent.id == "bot")
    #expect(try result.request.proposal(editedTo: result.request.proposal)["memory"]
      == .string("Remember the owner's research preferences"))
  })
}

@Test func aCurrentBotRequestToolResultPreservesItsProposedMemory() throws {
  let details = try JSONDecoder().decode(JSONValue.self, from: Data(currentBotRequest.utf8))
  let message = Message(id: "m1", role: "toolResult", toolName: BotRequest.toolName, toolDetails: details)
  let request = try #require(BotRequest(message: message))
  #expect(try request.proposal(editedTo: request.proposal)["memory"]
    == .string("Remember the owner's research preferences"))
}
