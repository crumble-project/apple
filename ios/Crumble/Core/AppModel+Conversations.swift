import apfelkern
import Foundation

extension AppModel {
  private static let summaryHistory = 30

  /// Every bot chat, the latest first.
  private var allConversations: [Agent] {
    orderedConversations(agents) { conversationSummaries[.agent($0.id)]?.date }
  }

  private var pins: PinnedConversations { pinBoard.pins }

  /// Pinned conversations, in pin order, which sit above the list instead of in it.
  var pinnedConversations: [Agent] { pins.split(allConversations) { .agent($0.id) }.pinned }

  /// The list under the pins, the latest first.
  var conversations: [Agent] { pins.split(allConversations) { .agent($0.id) }.unpinned }

  private var conversationRoutes: Set<Route> {
    Set(agents.map { .agent($0.id) })
  }

  /// Pins change only once the account's pins and bot list are known.
  private var pinsEditable: Bool { pinBoard.isLoaded && botsLoaded }

  func isPinned(_ route: Route) -> Bool { pins.contains(route) }

  func canPin(_ route: Route) -> Bool {
    pinsEditable && conversationRoutes.contains(route)
      && !pendingMutations.contains(pinMutationKey(route))
      && pins.canPin(route, among: conversationRoutes)
  }

  func setPinned(_ route: Route, _ pinned: Bool) {
    let routes = conversationRoutes
    guard routes.contains(route), !pendingMutations.contains(pinMutationKey(route)) else { return }
    changePins(pinned ? pins.pinning(route, among: routes) : pins.unpinning(route, among: routes))
  }

  /// A conversation dragged onto a pin: a pin trades places with it, and an unpinned chat is pinned there.
  func dropOnPin(_ route: Route, target: Route) {
    let routes = conversationRoutes
    guard routes.contains(route), routes.contains(target),
      !pendingMutations.contains(pinMutationKey(route)) else { return }
    var next = pins
    if !next.contains(route) {
      guard canPin(route) else { return }
      next = next.pinning(route, among: routes)
    }
    changePins(next.moving(route, to: target, among: routes))
  }

  private func pinMutationKey(_ route: Route) -> String {
    PinnedConversations.key(route) ?? ""
  }

  private func changePins(_ next: PinnedConversations) {
    guard pinsEditable, let client else { return }
    pinBoard.change(next, client: client) { [weak self] in self?.showNotice($0) }
  }

  /// One short read per chat, because the bot list carries no time.
  func loadConversationSummaries() {
    guard let client else { return }
    let generation = generation
    let bots = agents.map(\.id)
    Task {
      let found = await withTaskGroup(of: (Route, ConversationSummary?).self) { tasks in
        for id in bots {
          tasks.addTask {
            let history = try? await client.chatHistory(id, before: "", limit: Self.summaryHistory)
            return (.agent(id), ConversationSummary(messages: history?.messages ?? []))
          }
        }
        var summaries: [Route: ConversationSummary] = [:]
        for await (route, summary) in tasks { summaries[route] = summary }
        return summaries
      }
      guard self.generation == generation else { return }
      conversationSummaries.merge(found) { current, read in
        (current.date ?? .distantPast) > (read.date ?? .distantPast) ? current : read
      }
    }
  }

  /// Leaving a chat is when the list can move it, with what was just said.
  func noteChatLeft(_ route: Route?) {
    guard let route, route.isChat, let summary = ConversationSummary(messages: messages) else { return }
    conversationSummaries[route] = summary
  }

  func noteConversationMoved(_ route: Route, preview: String?) {
    let current = conversationSummaries[route]
    conversationSummaries[route] = ConversationSummary(
      date: .now, preview: preview ?? current?.preview ?? "")
  }
}
