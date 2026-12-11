import Foundation

extension APIClient {
  public func memories(_ agentID: String?) async throws -> [Memory] {
    throw LibraryOperationUnavailable()
  }

  public func addMemory(_ agentID: String?, content: String) async throws -> Memory {
    throw LibraryOperationUnavailable()
  }

  public func updateMemory(_ agentID: String?, memoryID: String, content: String) async throws -> Memory {
    throw LibraryOperationUnavailable()
  }

  public func deleteMemory(_ agentID: String?, memoryID: String) async throws {
    throw LibraryOperationUnavailable()
  }

  public func schedules() async throws -> [Schedule] {
    try await invoke { try await $0.listSchedules(.init()).ok.body.json.map(Schedule.init(wire:)) }
  }

  public func createSchedule(_ payload: [String: JSONValue]) async throws -> Schedule {
    throw UnsupportedOperation("Creating automations")
  }

  public func updateSchedule(_ id: String, patch: [String: JSONValue]) async throws -> Schedule {
    guard patch.count == 1, case .bool = patch["enabled"] else {
      throw UnsupportedOperation("Editing automations")
    }
    let body: Operations.UpdateSchedule.Input.Body.JsonPayload = try requestModel(patch)
    return try await invoke {
      Schedule(wire: try requestModel(required(try await $0.updateSchedule(
        .init(path: .init(id: id), body: .json(body))).ok.body.json)))
    }
  }

  /// When a draft trigger would next run, or why it can't, in the server's words.
  public func previewAutomation(_ request: AutomationPreviewRequest) async throws -> AutomationPreview {
    throw UnsupportedOperation("Previewing automations")
  }

  public func deleteSchedule(_ id: String) async throws {
    try await invoke { _ = try await $0.deleteSchedule(.init(path: .init(id: id))).noContent }
  }

  public func runSchedule(_ id: String) async throws -> Execution {
    try await invoke {
      let response = try await $0.runSchedule(.init(path: .init(id: id))).accepted.body.json
      guard response.admitted else {
        throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Schedule run was not admitted"))
      }
      let result = try required(response.result)
      return Execution(
        id: try required(result.id), agentId: result.agentId, conversationId: result.conversationId,
        status: result.status, prompt: result.prompt, error: result.error,
        createdAt: result.createdAt, updatedAt: result.updatedAt)
    }
  }

  public func executions() async throws -> [Execution] {
    try await invoke { try await $0.listExecutions(.init()).ok.body.json.map(Execution.init(wire:)) }
  }

  public func scriptRuns(_ scheduleID: String, limit: Int = 20) async throws -> [ScriptRun] {
    try await invoke {
      try await $0.listScriptRuns(.init(path: .init(id: scheduleID), query: .init(limit: limit)))
        .ok.body.json.map(ScriptRun.init(wire:))
    }
  }
}
