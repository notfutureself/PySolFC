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

/// PySolFC and the people named in the repository's AUTHORS.md, as written there.
private enum OriginalProject {
    static let pySolFCRepository = URL(string: "https://github.com/shlomif/PySolFC")!
    static let homepage = URL(string: "https://pysolfc.sourceforge.io/")!

    static let authorsAsWritten = """
    Main Authors

    Markus Franz Xaver Johannes Oberhumer (https://www.oberhumer.com/) — Author of PySol
    T. Kirk — Author of Ultrasol
    Skomoroh (https://sourceforge.net/u/skomoroh/profile/) — Author of PySolFC
    Brian Lenihan (https://sourceforge.net/u/brianl/profile/) — macOS package maintainer
    Shlomi Fish (https://www.shlomifish.org/) — Continued PySolFC maintenance, port to Python 3, test suite. He places all his changes under the Expat license.
    lufebe16 (https://github.com/lufebe16) — Added the Kivy toolkit and all the Android app related code and build procedures.
    Roderik Ploszek (https://github.com/Programator2) — Fixes and enhancements
    Joe R. (https://github.com/joeraz) — Many new games and continued PySolFC maintenance and development.

    Games contributors

    Mark Andrews
    Galen Brooks <galen@nine.com>
    Andrew Csillag <drew@thecsillags.com>
    Michael Foord
    Matthew Hohlfeld <hohlfeld@cs.ucsd.edu>
    Nicola Larosa
    John Stoneham <obijohn99@aol.com>
    David Svoboda <svoboda@users.sourceforge.net>

    Enhancements

    ghostofiht (https://github.com/ghostofiht) — Contributed a new logo design.
    Trueno font (https://fontlibrary.org/en/font/trueno) under the OFL (https://en.wikipedia.org/wiki/SIL_Open_Font_License) by Julieta Ulanovsky (http://www.zkysky.com.ar/) — used in the logo.
    Material Design Icons (https://pictogrammers.com/library/mdi/) under the Apache 2.0 license (https://www.apache.org/licenses/LICENSE-2.0) — used for many icons throughout the app.

    Translations

    PySolFC on Weblate (https://hosted.weblate.org/projects/pysolfc/)
    Holger Schäkel <Holger@Schaekel-row.de> (de)
    Jerzy Trzeciak <artusek@wp.pl> (pl)
    """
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
                    Text(model.text("about.original.heading"))
                        .font(.headline)
                        .foregroundStyle(Color(nsColor: .labelColor))
                    Text(model.text("about.original.intro"))
                        .font(.body)
                        .foregroundStyle(Color(nsColor: .labelColor))
                        .fixedSize(horizontal: false, vertical: true)
                    Link("https://github.com/shlomif/PySolFC", destination: OriginalProject.pySolFCRepository)
                        .font(.caption)
                    Link("https://pysolfc.sourceforge.io/", destination: OriginalProject.homepage)
                        .font(.caption)
                    Text(OriginalProject.authorsAsWritten)
                        .font(.caption)
                        .foregroundStyle(Color(nsColor: .labelColor))
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                    Text(model.text("about.cards"))
                        .font(.body)
                        .foregroundStyle(Color(nsColor: .labelColor))
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                    Text(model.text("about.sounds"))
                        .font(.body)
                        .foregroundStyle(Color(nsColor: .labelColor))
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                    Text(model.text("about.ai"))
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
