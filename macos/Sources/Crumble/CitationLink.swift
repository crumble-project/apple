import apfelkern
import SwiftUI

/// A page the reply cited, opened in the browser.
struct CitationLink: View {
    let citation: Citation

    var body: some View {
        if let url = URL(string: citation.href) {
            Link(destination: url) {
                Label(citation.title.nilIfEmpty ?? citation.site, systemImage: "link")
                    .font(.callout)
                    .lineLimit(1)
            }
            .help(citation.href)
        }
    }
}
