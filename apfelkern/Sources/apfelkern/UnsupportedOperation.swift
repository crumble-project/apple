import Foundation

/// An operation absent from the pinned server contract. No request is sent.
public struct UnsupportedOperation: LocalizedError, Sendable {
  public let operation: String

  public init(_ operation: String) { self.operation = operation }

  public var errorDescription: String? {
    "\(operation) is not supported by this server version."
  }
}
