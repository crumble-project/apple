extension APIClient {
  public func botSkills(agentID: String) async throws -> [BotSkill] {
    try await invoke {
      try await $0.listAgentSkills(.init(path: .init(id: agentID))).ok.body.json
        .map { BotSkill(wire: $0, agentID: agentID) }
    }
  }

  public func createBotSkill(agentID: String, name: String, instructions: String) async throws -> BotSkill {
    throw LibraryOperationUnavailable()
  }

  public func updateBotSkill(agentID: String, skillID: String, name: String, instructions: String)
    async throws -> BotSkill {
    throw LibraryOperationUnavailable()
  }

  public func setBotSkillPinned(agentID: String, skillID: String, pinned: Bool) async throws -> BotSkill {
    try await invoke {
      BotSkill(wire: try requestModel(required(try await $0.updateAgentSkill(.init(
        path: .init(id: agentID, skillId: skillID), body: .json(.init(pinned: pinned)))).ok.body.json))
        as Components.Schemas.SkillPackage, agentID: agentID)
    }
  }

  public func deleteBotSkill(agentID: String, skillID: String) async throws {
    try await invoke {
      _ = try await $0.deleteAgentSkill(.init(path: .init(id: agentID, skillId: skillID))).noContent
    }
  }
}
