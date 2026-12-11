import Foundation

/// Older clients retain these actions in drafts, but the server no longer offers them.
struct LibraryOperationUnavailable: LocalizedError {
  var errorDescription: String? { "This action is no longer supported by the server." }
}
