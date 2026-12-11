import Foundation

extension APIClient {
  /// The bot's requests for new bots, newest first, pending and decided.
  public func botRequests(_ agentID: String) async throws -> [BotRequest] {
    try await invoke {
      try await $0.listBotRequests(.init(path: .init(id: agentID))).ok.body.json.map { try BotRequest(wire: $0) }
    }
  }

  /// Creates the bot from `proposal`, or as the bot proposed it. Fails with a 409 once decided.
  func approveBotRequest(_ agentID: String, id: String, proposal: JSONValue?)
    async throws -> (request: BotRequest, agent: Agent) {
    let body: Operations.ApproveBotRequest.Input.Body? = try proposal.map {
      .json(.init(proposal: try requestModel($0)))
    }
    return try await invoke {
      let approval = try await $0.approveBotRequest(.init(path: .init(id: agentID, requestId: id), body: body))
        .ok.body.json
      return (try BotRequest(wire: approval.request), Agent(wire: approval.agent))
    }
  }

  /// Fails with a 409 once decided.
  public func declineBotRequest(_ agentID: String, id: String) async throws -> BotRequest {
    try await invoke {
      try BotRequest(wire: try await $0.declineBotRequest(.init(path: .init(id: agentID, requestId: id))).ok.body.json)
    }
  }
}
