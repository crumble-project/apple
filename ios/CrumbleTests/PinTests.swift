import apfelkern
import Foundation
import Testing

@testable import Crumble

extension APIClientTests {
  @MainActor @Test func pinsWaitForBothAccountPinsAndBots() {
    let model = AppModel(client: StubProtocol.client { _ in (204, "") })
    model.pinBoard.receive([])
    #expect(!model.canPin(.agent("a1")))
    model.agents = [Agent(id: "a1", name: "Atlas")]
    #expect(model.canPin(.agent("a1")))
    #expect(!model.canPin(.agent("missing")))
    #expect(!model.canPin(.memory))

    model.applyConnection(StubProtocol.client { _ in (204, "") })
    #expect(!model.canPin(.agent("a1")))
    #expect(model.pinBoard.pins.keys.isEmpty)
    model.agents = [Agent(id: "a1", name: "Atlas")]
    #expect(!model.canPin(.agent("a1")))
  }

  @MainActor @Test func unsupportedRoutesCannotChangeBotPins() {
    let model = AppModel(client: StubProtocol.client { _ in (204, "") })
    model.agents = [Agent(id: "a1", name: "Atlas")]
    let keys = ["agent:a1"]
    model.pinBoard.receive(keys)

    for route: Route in [.memory, .agent("missing")] {
      #expect(!model.canPin(route))
      model.setPinned(route, true)
      model.setPinned(route, false)
      model.dropOnPin(route, target: .agent("a1"))
      model.dropOnPin(.agent("a1"), target: route)
      #expect(model.pinBoard.pins.keys == keys)
    }
  }

  @MainActor @Test func aTenthBotCannotBePinnedByActionOrDrop() {
    let model = AppModel(client: StubProtocol.client { _ in (204, "") })
    model.agents = (1...10).map { Agent(id: "a\($0)", name: "Bot \($0)") }
    let keys = (1...9).map { "agent:a\($0)" }
    model.pinBoard.receive(keys)

    #expect(!model.canPin(.agent("a10")))
    model.setPinned(.agent("a10"), true)
    #expect(model.pinBoard.pins.keys == keys)
    model.dropOnPin(.agent("a10"), target: .agent("a1"))
    #expect(model.pinBoard.pins.keys == keys)
    #expect(model.conversations.map(\.id) == ["a10"])
  }

  @MainActor @Test func pinOrderSplitsBotsWithoutChangingTheOpenDraft() {
    let model = AppModel(client: StubProtocol.client { _ in (204, "") })
    model.agents = [
      Agent(id: "a1", name: "Atlas"), Agent(id: "a2", name: "Beacon"),
      Agent(id: "a3", name: "Cedar")
    ]
    model.route = .memory
    model.draft = "Keep writing"
    model.pinBoard.receive(["agent:a3", "agent:a1"])
    #expect(model.pinnedConversations.map(\.id) == ["a3", "a1"])
    #expect(model.conversations.map(\.id) == ["a2"])
    #expect(model.route == .memory)
    #expect(model.draft == "Keep writing")
  }

  @MainActor @Test func draggingAPinReordersThenDroppingOutsideUnpins() {
    let model = AppModel(client: StubProtocol.client { _ in (204, "") })
    model.agents = [Agent(id: "a1", name: "Atlas"), Agent(id: "a2", name: "Beacon")]
    model.pinBoard.receive(["agent:a1", "agent:a2"])
    let drag = ConversationDrag()
    drag.pinArea = CGRect(x: 0, y: 0, width: 200, height: 100)
    drag.pinFrames[.agent("a2")] = CGRect(x: 100, y: 0, width: 100, height: 100)
    drag.move(.agent("a1"), to: CGPoint(x: 150, y: 50), model: model)
    #expect(model.pinnedConversations.map(\.id) == ["a2", "a1"])
    drag.move(.agent("a1"), to: CGPoint(x: 150, y: 300), model: model)
    drag.end(.agent("a1"), model: model)
    #expect(model.pinnedConversations.map(\.id) == ["a2"])
    #expect(model.conversations.map(\.id) == ["a1"])
    #expect(drag.route == nil)
  }

  @MainActor @Test func draggingABotOntoPinsPinsItImmediately() {
    let model = AppModel(client: StubProtocol.client { _ in (204, "") })
    model.agents = [Agent(id: "a1", name: "Atlas"), Agent(id: "a2", name: "Beacon")]
    model.pinBoard.receive(["agent:a1"])
    let drag = ConversationDrag()
    drag.pinArea = CGRect(x: 0, y: 0, width: 200, height: 100)
    drag.move(.agent("a2"), to: CGPoint(x: 150, y: 50), model: model)
    drag.end(.agent("a2"), model: model)
    #expect(model.pinnedConversations.map(\.id) == ["a1", "a2"])
    #expect(model.conversations.isEmpty)
  }
}
