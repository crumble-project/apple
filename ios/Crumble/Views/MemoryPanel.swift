import SwiftUI

/// Kept for restored navigation from older app versions.
struct MemoryPanel: View {
  var body: some View {
    ContentUnavailableView(
      "Memory is unavailable", systemImage: "brain",
      description: Text("This server version does not expose a memory library."))
  }
}
