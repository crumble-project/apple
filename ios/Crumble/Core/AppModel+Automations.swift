import apfelkern
import Foundation

extension AppModel {
  func loadAutomationsPanel() {
    guard let client else { return }
    automationBoard.refresh(client: client, includingRuns: true)
    connectedServices.eventSources.refresh(client: client)
    loadCapabilities()
  }

  func openNewAutomation() {
    errorText = "Creating automations is not supported by this server version."
  }

  func saveAutomation() {
    guard let client else {
      errorText = "Connect to your server in Settings."
      return
    }
    automationBoard.saveDraft(client: client) { [self] in showNotice("Automation could not be saved") }
  }

  func loadAutomationPreview() async {
    if let client { await automationBoard.loadPreview(client: client) }
  }

  func runAutomation(_ schedule: Schedule) {
    guard let client else { return }
    let routeAtStart = route
    showNotice("Starting automation…")
    automationBoard.run(schedule, client: client) { [self] failure in
      guard failure == nil else {
        showNotice("Automation could not be started")
        return
      }
      showNotice("Automation started")
      if route == routeAtStart, routeAtStart == .automations { selectAgent(schedule.agentId) }
    }
  }

  func setAutomationEnabled(_ schedule: Schedule, _ enabled: Bool) {
    if let client { automationBoard.setEnabled(schedule, enabled, client: client) }
  }
}
