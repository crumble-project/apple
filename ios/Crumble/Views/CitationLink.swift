import apfelkern
import SwiftUI

/// A page the reply cited, opened in the browser.
struct CitationLink: View {
  let citation: Citation

  var body: some View {
    if let url = URL(string: citation.href) {
      Link(destination: url) {
        Label(citation.title.nilIfEmpty ?? citation.site, systemImage: "link")
          .font(.callout).lineLimit(1)
      }
    }
  }
}

/// Emoji a bot reacted with instead of replying, pinned to the corner of the message it answers.
struct ReactionBadge: View {
  let reactions: [String]

  var body: some View {
    Text(reactions.joined(separator: " "))
      .font(.callout)
      .padding(.horizontal, 7)
      .padding(.vertical, 2)
      .glassEffect(.regular, in: .capsule)
      .accessibilityLabel("Reacted \(reactions.joined(separator: " "))")
  }
}
