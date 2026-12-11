import apfelkern
import Foundation

extension AppModel {
    /// Bot chats in pin order, shown above the sidebar's list.
    var pinnedAgents: [Agent] { pinBoard.pins.split(agents) { .agent($0.id) }.pinned }

    var unpinnedAgents: [Agent] { pinBoard.pins.split(agents) { .agent($0.id) }.unpinned }

    /// Whole-list writes wait for both the account's pins and the bot list.
    var canChangePins: Bool { pinBoard.isLoaded && agentsLoaded }

    private var conversationRoutes: Set<Route> {
        Set(agents.map { .agent($0.id) })
    }

    func isPinned(_ route: Route) -> Bool { pinBoard.pins.contains(route) }

    func canPin(_ route: Route) -> Bool {
        canChangePins && conversationRoutes.contains(route) && pinBoard.pins.canPin(route, among: conversationRoutes)
    }

    func setPinned(_ route: Route, _ pinned: Bool) {
        guard conversationRoutes.contains(route) else { return }
        let pins = pinBoard.pins
        changePins(
            pinned ? pins.pinning(route, among: conversationRoutes) : pins.unpinning(route, among: conversationRoutes))
    }

    /// A pin dropped on another takes its place, the way Messages' pins push each other aside.
    func movePin(_ route: Route, to target: Route) {
        guard conversationRoutes.contains(route), conversationRoutes.contains(target) else { return }
        changePins(pinBoard.pins.moving(route, to: target, among: conversationRoutes))
    }

    /// The bot list has loaded, so the account's pins can be read and changed.
    func loadPins(client: APIClient) {
        agentsLoaded = true
        pinBoard.refresh(client: client)
    }

    /// Reads the account's pins as the activity stream connects, since pins events aren't replayed,
    /// and returns the handler for the stream's pins events, which other apps' changes send.
    func followPins(client: APIClient, generation: Int) -> @Sendable ([String]) async -> Void {
        pinBoard.refresh(client: client)
        return { [self] keys in
            await MainActor.run {
                guard self.generation == generation else { return }
                pinBoard.receive(keys)
            }
        }
    }

    private func changePins(_ next: PinnedConversations) {
        guard canChangePins, let client else { return }
        pinBoard.change(next, client: client, onFailure: showNotice)
    }
}
