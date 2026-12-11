import Foundation

/// A bot's proposal to phone someone other than the owner, waiting for the owner or decided.
public struct CallRequest: Identifiable, Hashable, Sendable {
  public enum Status: String, Codable, Hashable, Sendable {
    case pending
    case declined
    case calling
    case ended
  }

  public enum Outcome: String, Codable, Hashable, Sendable {
    case answered
    case unanswered
    case busy
    case failed
  }

  public static let toolName = "request_call"

  public var id: String
  /// The bot that asked.
  public var agentID: String
  public var number: String
  /// Who the bot calls.
  public var callee: String
  public var goal: String
  /// What the bot says first when the callee answers.
  public var opening: String
  public var status: Status
  public var callID: String?
  /// The conversation holding the call's transcript.
  public var conversationID: String?
  public var outcome: Outcome?
  public var error: String?
  public var requestedAt: String
  public var decidedAt: String?
  public var endedAt: String?

  /// A `request_call` result carries the request as it was saved. Whether it still waits is in the
  /// bot's requests.
  public init?(message: Message) {
    guard message.role == "toolResult", message.toolName == Self.toolName, message.isError != true,
      let details = message.toolDetails,
      let wire: LegacyCallRequest = try? details.decoded()
    else { return nil }
    self.init(wire: wire)
  }
}

/// Historical transcript details only; this is not a supported request resource.
private struct LegacyCallRequest: Decodable {
  var id: String
  var agentId: String
  var number: String
  var callee: String
  var goal: String
  var opening: String
  var status: CallRequest.Status
  var callId: String?
  var conversationId: String?
  var outcome: CallRequest.Outcome?
  var error: String?
  var requestedAt: String
  var decidedAt: String?
  var endedAt: String?
}

extension CallRequest {
  fileprivate init(wire: LegacyCallRequest) {
    id = wire.id
    agentID = wire.agentId
    number = wire.number
    callee = wire.callee
    goal = wire.goal
    opening = wire.opening
    status = wire.status
    callID = wire.callId
    conversationID = wire.conversationId
    outcome = wire.outcome
    error = wire.error?.nilIfEmpty
    requestedAt = wire.requestedAt
    decidedAt = wire.decidedAt
    endedAt = wire.endedAt
  }
}
