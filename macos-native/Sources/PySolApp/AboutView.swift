import SwiftUI
import PySolEngine

/// Sources that suggested the solver. The citations stay with the papers. The note around them is translated.
private struct SolverCredit: Identifiable {
    var id: String
    var urls: [URL]

    static let all: [SolverCredit] = [
        SolverCredit(id: "about.jair", urls: [URL(string: "https://www.jair.org/index.php/jair/article/view/17167")!]),
        SolverCredit(id: "about.dealbreaker", urls: [URL(string: "https://github.com/aceshighlabs/dealbreaker")!]),
        SolverCredit(id: "about.fcsolve", urls: [
            URL(string: "https://fc-solve.shlomifish.org/")!,
            URL(string: "https://www.shlomifish.org/open-source/projects/black-hole-solitaire-solver/")!
        ]),
        SolverCredit(id: "about.woods", urls: [URL(string: "https://fc-solve.shlomifish.org/don_woods.html")!]),
        SolverCredit(id: "about.complexity", urls: [URL(string: "https://dl.acm.org/doi/10.1016/j.tcs.2009.08.027")!])
    ]
}

struct AboutSheet: View {
    @Bindable var model: AppModel

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(model.text("about.gpl"))
                        .font(.body)
                        .foregroundStyle(Color(nsColor: .labelColor))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(model.text("about.credits"))
                        .font(.headline)
                        .foregroundStyle(Color(nsColor: .labelColor))
                    Text(model.text("about.note"))
                        .font(.body)
                        .foregroundStyle(Color(nsColor: .labelColor))
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(SolverCredit.all) { credit in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(model.text(credit.id))
                                .font(.callout)
                                .foregroundStyle(Color(nsColor: .labelColor))
                                .fixedSize(horizontal: false, vertical: true)
                            ForEach(credit.urls, id: \.absoluteString) { url in
                                Link(url.absoluteString, destination: url)
                                    .font(.caption)
                            }
                        }
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(FrameMarker(name: "about.credits"))
            .navigationTitle(model.text("about.menu"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(model.text("stats.done")) { model.showAbout = false }
                        .buttonStyle(ProminentDoneButtonStyle())
                        .keyboardShortcut(.cancelAction)
                        .accessibilityIdentifier("about.done")
                        .background(FrameMarker(name: "about.done"))
                }
            }
        }
        .frame(minWidth: 520, minHeight: 420)
    }
}
