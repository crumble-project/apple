import apfelkern
import Foundation

extension AppModel: BotListHost {}

extension AppModel {
  // MARK: Workspace panels

  func openPanel(_ panel: Route) {
    route = panel
    memoryDraft = nil
    automationBoard.closeUnchangedDraft()
    skillDraft = nil
    switch panel {
    case .memory:
      break
    case .skills:
      reloadSkills()
    case .automations:
      loadAutomationsPanel()
    case .activity:
      loadActivityFeed()
      if let client { changeBoard.refresh(client: client) }
    case .avatars:
      break
    case .agent:
      break
    }
  }

  private func loadActivityFeed() {
    if let client { activityBoard.refresh(client: client) }
  }

  /// Both lists follow the page's filter; the Changes pill shows the board that tracks reverts.
  func showActivity(kind: ActivityKind?, botID: String?) {
    guard let client else { return }
    activityBoard.show(kind: kind, botID: botID, client: client)
    changeBoard.show(botID: botID, client: client)
  }

  func loadMoreActivity() {
    guard let client else { return }
    activityBoard.loadMore(client: client)
  }

  func saveAvatar() { avatarBoard.save(to: self) }

  func revertChange(_ change: LearnedChange) {
    guard let client else { return }
    changeBoard.revert(change, client: client) { [weak self] in
      self?.loadActivityFeed()
      self?.reloadSkills()
    }
  }

  func loadMoreChanges() {
    guard let client else { return }
    changeBoard.loadMore(client: client)
  }

  /// Rejects restored actions from versions that exposed a memory library.
  func openMemoryForm(_ id: String, agentID: String? = nil) {
    errorText = "This action is no longer supported by the server."
  }

  func saveMemory() {
    errorText = "This action is no longer supported by the server."
  }

  private func memories(for agentID: String?) -> [Memory] {
    if let agentID { return agentMemories[agentID] ?? [] }
    return sharedMemories
  }

  private func setMemories(_ items: [Memory], for agentID: String?) {
    if let agentID {
      agentMemories[agentID] = items
    } else {
      sharedMemories = items
    }
  }

  func deleteMemory(_ id: String, agentID: String? = nil) {
    let old = memories(for: agentID).first { $0.id == id }
    let oldIndex = memories(for: agentID).firstIndex { $0.id == id }
    optimisticMutation(
      key: "memory:\(id)",
      update: { [self] in
        if let agentID {
          agentMemories[agentID]?.removeAll { $0.id == id }
        } else {
          sharedMemories.removeAll { $0.id == id }
        }
      },
      rollback: { [self] in
        guard let old else { return }
        var items = memories(for: agentID)
        items.insert(old, at: min(oldIndex ?? items.count, items.count))
        setMemories(items, for: agentID)
      },
      work: { client in
        try await client.deleteMemory(agentID, memoryID: id)
        return nil
      })
  }

  /// Automations for the details panel beside a bot's chat.
  func loadAgentDetails(_ agentID: String) {
    if let client {
      automationBoard.refresh(client: client)
      connectedServices.eventSources.refresh(client: client)
    }
  }
}
