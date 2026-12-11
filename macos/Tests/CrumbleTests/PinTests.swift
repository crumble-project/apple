import apfelkern
import Testing

@testable import Crumble

struct PinTests {
    @MainActor @Test func pinsShowLoadedBotsInAccountOrderWithoutRepeatingThemInTheList() {
        let model = AppModel()
        model.agents = [Agent(id: "a", name: "Atlas"), Agent(id: "b", name: "Birch"), Agent(id: "c", name: "Cedar")]
        model.pinBoard.receive(["agent:c", "agent:deleted", "agent:a"])

        #expect(model.pinnedAgents.map(\.id) == ["c", "a"])
        #expect(model.unpinnedAgents.map(\.id) == ["b"])
    }

    @MainActor @Test func pinChangesWaitForBothTheBotListAndAccountPins() {
        let model = AppModel()
        model.agents = [Agent(id: "a", name: "Atlas")]
        #expect(!model.canChangePins)
        model.pinBoard.receive([])
        #expect(!model.canChangePins)
        model.agentsLoaded = true
        #expect(model.canPin(.agent("a")))
        #expect(!model.canPin(.agent("missing")))
        #expect(!model.canPin(.memory))
    }

    @MainActor @Test func aLoadedBotListDoesNotEnablePinsBeforeTheAccountResponds() {
        let model = AppModel()
        model.agentsLoaded = true
        #expect(!model.canChangePins)
        model.pinBoard.receive([])
        #expect(model.canChangePins)
    }

    @MainActor @Test func nineLoadedPinnedBotsDisableAnotherPin() {
        let model = AppModel()
        model.agents = (0..<10).map { Agent(id: String($0), name: "Bot \($0)") }
        model.agentsLoaded = true
        model.pinBoard.receive((0..<9).map { "agent:\($0)" })
        #expect(model.canChangePins)
        #expect(!model.canPin(.agent("9")))
    }
}
