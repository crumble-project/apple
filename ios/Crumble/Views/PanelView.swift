import apfelkern
import SwiftUI

/// The workspace pages: memory, skills, automations, activity, and avatars.
struct PanelView: View {
  @Environment(AppModel.self) private var model
  let panel: Route

  var body: some View {
    content
      .refreshable { model.openPanel(panel) }
      .navigationTitle(panel.title)
  }

  @ViewBuilder private var content: some View {
    switch panel {
    case .memory: MemoryPanel()
    case .skills: SkillsPanel()
    case .automations: AutomationsPanel()
    case .activity: ActivityPanel()
    case .avatars: AvatarsPanel()
    case .agent: EmptyView()
    }
  }
}
