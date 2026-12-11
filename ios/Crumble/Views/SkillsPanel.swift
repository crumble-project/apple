import apfelkern
import SwiftUI

struct SkillsPanel: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    @Bindable var board = model.sharedSkillBoard
    let catalog = model.skillCatalog
    Form {
      Section {
        if let error = board.readError {
          Text(error).foregroundStyle(.red).textSelection(.enabled)
          Button("Retry") { model.reloadSkills() }
        }
        Picker("Whose skills", selection: $board.scope) {
          ForEach(catalog.options) { Text($0.title).tag($0.scope) }
        }
      }
      if catalog.showsShared {
        Section("Shared") {
          ForEach(catalog.visibleShared) { ReadOnlySkillRow(skill: $0) }
          if catalog.visibleShared.isEmpty { Text("No shared skills.").foregroundStyle(.secondary) }
        }
      }
      ForEach(catalog.visibleOwners) { owner in
        BotSkillsSection(
          title: owner.agent.name, agentID: owner.id, agentName: owner.agent.name, catalog: catalog)
      }
      if catalog.showsDefaults {
        Section("Default") {
          ForEach(catalog.visibleDefaults) { ReadOnlySkillRow(skill: $0) }
        }
      }
    }
    .formStyle(.grouped)
    .searchable(text: $board.search, prompt: "Search skills")
  }
}

private struct ReadOnlySkillRow: View {
  let skill: SharedSkill

  var body: some View {
    DisclosureGroup {
      Text(skill.instructions.isEmpty ? "No instructions." : skill.instructions)
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
    } label: {
      VStack(alignment: .leading, spacing: 2) {
        Text(skill.name).fontWeight(.semibold)
        Text(skill.summary).font(.caption).foregroundStyle(.secondary).lineLimit(1)
      }
    }
  }
}

struct SkillBadge: View {
  let text: String
  let prominent: Bool

  var body: some View {
    Text(text)
      .font(.caption2.weight(.medium))
      .foregroundStyle(prominent ? Color.accentColor : .secondary)
      .padding(.horizontal, 6)
      .padding(.vertical, 1)
      .overlay(Capsule().strokeBorder(.quaternary))
  }
}
