import apfelkern
import SwiftUI

/// Historical held actions have no decision endpoint on the current server.
struct HeldActionCard: View {
  let held: HeldActionEvent
  let title: String

  var body: some View {
    HStack(spacing: 10) {
      Image(systemName: "hand.raised").foregroundStyle(.secondary)
      VStack(alignment: .leading, spacing: 2) {
        Text(title).font(.subheadline.weight(.medium))
        Text("Held actions are unavailable on this server version.")
          .font(.caption).foregroundStyle(.secondary)
      }
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 10)
    .frame(maxWidth: 380, alignment: .leading)
    .background(Color.primary.opacity(0.07), in: .rect(cornerRadius: 14))
    .accessibilityElement(children: .combine)
  }
}
