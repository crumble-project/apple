import apfelkern
import Foundation

extension AppModel {
  private static let summaryHistory = 30

  var conversations: [Agent] {
    orderedConversations(agents) { conversationSummaries[.agent($0.id)]?.date }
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
