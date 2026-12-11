extension APIClient {
  public func sharedSkills() async throws -> [SharedSkill] {
    try await invoke { try await $0.listSkills(.init()).ok.body.json.map(SharedSkill.init(wire:)) }
  }

  public func sharedSkill(_ id: String) async throws -> SkillPackage {
    let skills = try await sharedSkills()
    guard let skill = skills.first(where: { $0.id == id }) else {
      throw APIError(method: "GET", path: "/v1/skills", statusCode: 404, body: "Skill not found")
    }
    return SkillPackage(id: skill.id, name: skill.name, description: skill.description,
      instructions: skill.instructions)
  }

  public func createSharedSkill(
    name: String, description: String = "", instructions: String, documents: [SkillDocument] = []
  ) async throws -> SharedSkill {
    throw LibraryOperationUnavailable()
  }

  public func updateSharedSkill(_ id: String, name: String, instructions: String) async throws -> SharedSkill {
    throw LibraryOperationUnavailable()
  }

  public func deleteSharedSkill(_ id: String) async throws {
    throw LibraryOperationUnavailable()
  }

  @discardableResult
  public func assignSharedSkill(_ skillID: String, agentID: String, assigned: Bool) async throws -> Bool {
    throw LibraryOperationUnavailable()
  }

  public func browseSkillRepository(location: String) async throws -> SkillListing {
    throw LibraryOperationUnavailable()
  }

  public func installSkills(from listing: SkillListing, paths: [String], botIDs: [String]) async throws {
    throw LibraryOperationUnavailable()
  }

  public func checkSkillUpdates() async throws -> [SkillCheckFailure] {
    throw LibraryOperationUnavailable()
  }

  public func pendingSkillUpdate(_ id: String) async throws -> PendingSkillUpdate {
    throw LibraryOperationUnavailable()
  }

  public func applySkillUpdate(_ id: String) async throws -> SkillPackage {
    throw LibraryOperationUnavailable()
  }
}
