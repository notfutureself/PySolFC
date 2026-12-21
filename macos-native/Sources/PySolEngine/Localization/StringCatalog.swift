import Foundation

struct LocalizedLine: Sendable {
    var key: String
    var en: String
    var ptBR: String
}

/// Every interface string, in English and Brazilian Portuguese.
enum InterfaceCopy {
    static let lines: [LocalizedLine] = [
        LocalizedLine(key: "app.title", en: "PySol", ptBR: "PySol"),
        LocalizedLine(key: "browser.allGames", en: "All games", ptBR: "Todos os jogos"),
        LocalizedLine(key: "browser.favorites", en: "Favorites", ptBR: "Favoritos"),
        LocalizedLine(key: "browser.noFavorites", en: "No favorites", ptBR: "Nenhum favorito"),
        LocalizedLine(key: "browser.noFavoritesDetail", en: "Star a game to keep it here.", ptBR: "Marque um jogo com estrela para guardá-lo aqui."),
        LocalizedLine(key: "browser.noMatches", en: "No matches", ptBR: "Nenhum resultado"),
        LocalizedLine(key: "browser.noMatchesDetail", en: "Try another name.", ptBR: "Tente outro nome."),
        LocalizedLine(key: "browser.search", en: "Search games", ptBR: "Buscar jogos"),
        LocalizedLine(key: "favorite.add", en: "Add favorite", ptBR: "Adicionar favorito"),
        LocalizedLine(key: "favorite.remove", en: "Remove favorite", ptBR: "Remover favorito"),
        LocalizedLine(key: "menu.play", en: "Play", ptBR: "Jogar"),
        LocalizedLine(key: "menu.rules", en: "Rules", ptBR: "Regras"),
        LocalizedLine(key: "menu.addFavorite", en: "Add Favorite", ptBR: "Adicionar favorito"),
        LocalizedLine(key: "menu.removeFavorite", en: "Remove Favorite", ptBR: "Remover favorito"),
        LocalizedLine(key: "menu.game", en: "Game", ptBR: "Jogo"),
        LocalizedLine(key: "menu.dealFromStock", en: "Deal from Stock", ptBR: "Comprar do monte"),
        LocalizedLine(key: "menu.find", en: "Find Game", ptBR: "Buscar jogo"),
        LocalizedLine(key: "menu.dealNumber", en: "Deal Number", ptBR: "Número da distribuição"),
        LocalizedLine(key: "sidebar.games", en: "Games", ptBR: "Jogos"),
        LocalizedLine(key: "sidebar.current", en: "Current Game", ptBR: "Jogo atual"),
        LocalizedLine(key: "sidebar.settings", en: "Settings", ptBR: "Ajustes"),
        LocalizedLine(key: "solver.actions", en: "Actions", ptBR: "Ações"),
        LocalizedLine(key: "solver.section", en: "Solver", ptBR: "Solucionador"),
        LocalizedLine(key: "solver.thisDeal", en: "This deal", ptBR: "Esta distribuição"),
        LocalizedLine(key: "sidebar.dealGroup", en: "Deal", ptBR: "Distribuição"),
        LocalizedLine(key: "sidebar.playGroup", en: "Play", ptBR: "Jogo"),
        LocalizedLine(key: "sidebar.infoGroup", en: "Game info", ptBR: "Informações"),
        LocalizedLine(key: "settings.appearance", en: "Appearance", ptBR: "Aparência"),
        LocalizedLine(key: "settings.play", en: "Play", ptBR: "Jogo"),
        LocalizedLine(key: "solver.warning", en: "This can take a while, and it may be slow.", ptBR: "Isso pode demorar e ser lento."),
        LocalizedLine(key: "solver.caveat", en: "Winnable means someone who can see every card, including face-down cards, can win.", ptBR: "Dá para ganhar quando alguém que vê todas as cartas, inclusive as viradas, consegue vencer."),
        LocalizedLine(key: "solver.check", en: "Check this deal", ptBR: "Verificar esta distribuição"),
        LocalizedLine(key: "solver.cancel", en: "Cancel", ptBR: "Cancelar"),
        LocalizedLine(key: "solver.running", en: "Searching… %d positions", ptBR: "Buscando… %d posições"),
        LocalizedLine(key: "solver.winnable", en: "Winnable", ptBR: "Dá para ganhar"),
        LocalizedLine(key: "solver.unwinnable", en: "No solution from here", ptBR: "Não há solução a partir daqui"),
        LocalizedLine(key: "solver.undetermined", en: "Could not determine", ptBR: "Não consegui determinar"),
        LocalizedLine(key: "solver.automatic", en: "Automatic", ptBR: "Automático"),
        LocalizedLine(key: "solver.automaticHelp", en: "Check in the background while you play", ptBR: "Verificar em segundo plano enquanto você joga"),
        LocalizedLine(key: "solver.asHint", en: "Use the solver as hint", ptBR: "Usar o solucionador como dica"),
        LocalizedLine(key: "solver.asHintHelp", en: "The hint you click follows the solution found for this position", ptBR: "A dica que você pede segue a solução encontrada para esta posição"),
        LocalizedLine(key: "solver.unavailable", en: "Automatic solver mode is not available for this game. You can still check by hand.", ptBR: "O modo automático do solucionador não está disponível para este jogo. A verificação manual continua disponível."),
        LocalizedLine(key: "solvable.newDeal", en: "New Solvable Deal", ptBR: "Nova distribuição solucionável"),
        LocalizedLine(key: "solvable.started", en: "This deal started solvable.", ptBR: "Esta distribuição começou solucionável."),
        LocalizedLine(key: "solvable.search", en: "Find solvable deals", ptBR: "Buscar distribuições solucionáveis"),
        LocalizedLine(key: "solvable.minutes", en: "Minutes", ptBR: "Minutos"),
        LocalizedLine(key: "solvable.start", en: "Start search", ptBR: "Começar busca"),
        LocalizedLine(key: "solvable.stop", en: "Stop search", ptBR: "Parar busca"),
        LocalizedLine(key: "solvable.searching", en: "Searching deal %1$d… %2$d known", ptBR: "Buscando a distribuição %1$d… %2$d conhecidas"),
        LocalizedLine(key: "solvable.stopped", en: "Search stopped. %d known solvable deals.", ptBR: "Busca parada. %d distribuições solucionáveis conhecidas."),
        LocalizedLine(key: "solvable.local", en: "Finds stay on this Mac. Nothing is uploaded.", ptBR: "O que for encontrado fica neste Mac. Nada é enviado."),
        LocalizedLine(key: "solvable.count", en: "%d known solvable deals", ptBR: "%d distribuições solucionáveis conhecidas"),
        LocalizedLine(key: "solver.interrupt.title", en: "Cancel the solver?", ptBR: "Cancelar o solucionador?"),
        LocalizedLine(key: "solver.interrupt.message", en: "The solver is still running. Continuing will cancel it.", ptBR: "O solucionador ainda está em execução. Continuar vai cancelá-lo."),
        LocalizedLine(key: "solver.interrupt.confirm", en: "Continue", ptBR: "Continuar"),
        LocalizedLine(key: "solver.interrupt.cancel", en: "Go back", ptBR: "Voltar"),
        LocalizedLine(key: "menu.stopSolver", en: "Stop Solver", ptBR: "Parar solucionador"),
        LocalizedLine(key: "about.menu", en: "About PySol", ptBR: "Sobre o PySol"),
        LocalizedLine(key: "about.original.heading", en: "Original project", ptBR: "Projeto original"),
        LocalizedLine(key: "about.original.intro", en: "This app is a native port of PySolFC.", ptBR: "Este aplicativo é uma versão nativa do PySolFC."),
        LocalizedLine(key: "about.credits", en: "Solver credits", ptBR: "Créditos do solucionador"),
        LocalizedLine(key: "about.gpl", en: "PySolFC is free software under the GNU General Public License, version 3.", ptBR: "PySolFC é software livre sob a Licença Pública Geral GNU, versão 3."),
        LocalizedLine(key: "about.note", en: "The solver in this app was written from scratch. The work below suggested a search over positions, a table of positions already seen, and a limit on how long to search. No code was copied from those programs.", ptBR: "O solucionador deste aplicativo foi escrito do zero. Os trabalhos abaixo sugeriram uma busca pelas posições, uma tabela das posições já vistas e um limite de tempo. Nenhum código foi copiado desses programas."),
        LocalizedLine(key: "about.jair", en: "Charles Blake and Ian P. Gent, “The Winnability of Klondike Solitaire and Many Other Patience Games”, JAIR vol. 85 (2026), the Solvitaire solver.", ptBR: "Charles Blake e Ian P. Gent, “The Winnability of Klondike Solitaire and Many Other Patience Games”, JAIR vol. 85 (2026), o solucionador Solvitaire."),
        LocalizedLine(key: "about.dealbreaker", en: "Dealbreaker, a solver that describes each game as data, with Yukon and Russian presets.", ptBR: "Dealbreaker, um solucionador em que cada jogo é descrito como dados, com predefinições de Yukon e Russian."),
        LocalizedLine(key: "about.fcsolve", en: "Shlomi Fish, Freecell Solver (fc-solve) and Black Hole Solver.", ptBR: "Shlomi Fish, Freecell Solver (fc-solve) e Black Hole Solver."),
        LocalizedLine(key: "about.woods", en: "Don Woods’ FreeCell solvers.", ptBR: "Os solucionadores de FreeCell de Don Woods."),
        LocalizedLine(key: "about.complexity", en: "Luc Longpré and Pierre McKenzie, “The complexity of Solitaire”, Theoretical Computer Science (2009).", ptBR: "Luc Longpré e Pierre McKenzie, “The complexity of Solitaire”, Theoretical Computer Science (2009)."),
        LocalizedLine(key: "about.cards", en: "Classic vector playing card artwork by Byron Knoll (https://code.google.com/p/vector-playing-cards/), released into the Public Domain (CC0).", ptBR: "Classic vector playing card artwork by Byron Knoll (https://code.google.com/p/vector-playing-cards/), released into the Public Domain (CC0)."),
        LocalizedLine(key: "about.sounds", en: "The Casino card-sound set uses Kenney's Casino Audio pack (https://kenney.nl/assets/casino-audio), released into the Public Domain (CC0). The Classic set uses the original PySolFC samples. Win, lose, and warning clips stay on the original samples.", ptBR: "O conjunto Cassino usa o pacote Casino Audio de Kenney (https://kenney.nl/assets/casino-audio), em domínio público (CC0). O conjunto Clássico usa as amostras originais do PySolFC. Os sons de vitória, derrota e aviso continuam sendo as amostras originais."),
        LocalizedLine(key: "about.ai", en: "This native port was written with the help of Gael, in Grok Bot, coordinating the Grok CLI (Grok Build) coding agent, using the model grok-4.7. A person reviewed the work before each change was published. The code can still contain mistakes.", ptBR: "This native port was written with the help of Gael, in Grok Bot, coordinating the Grok CLI (Grok Build) coding agent, using the model grok-4.7. A person reviewed the work before each change was published. The code can still contain mistakes."),
        LocalizedLine(key: "sidebar.show", en: "Show Sidebar", ptBR: "Mostrar barra lateral"),
        LocalizedLine(key: "sidebar.hide", en: "Hide Sidebar", ptBR: "Ocultar barra lateral"),
        LocalizedLine(key: "rules.sameDeal", en: "A deal number always deals the same cards in this app.", ptBR: "Um número de distribuição sempre reparte as mesmas cartas neste aplicativo."),
        LocalizedLine(key: "stats.title", en: "Statistics", ptBR: "Estatísticas"),
        LocalizedLine(key: "stats.game", en: "Game", ptBR: "Jogo"),
        LocalizedLine(key: "stats.played", en: "Played", ptBR: "Jogadas"),
        LocalizedLine(key: "stats.won", en: "Won", ptBR: "Vitórias"),
        LocalizedLine(key: "stats.winRate", en: "Win rate", ptBR: "Aproveitamento"),
        LocalizedLine(key: "stats.bestTime", en: "Best time", ptBR: "Melhor tempo"),
        LocalizedLine(key: "stats.fewestMoves", en: "Fewest moves", ptBR: "Menos jogadas"),
        LocalizedLine(key: "stats.streak", en: "Streak", ptBR: "Sequência"),
        LocalizedLine(key: "stats.bestStreak", en: "Best streak", ptBR: "Melhor sequência"),
        LocalizedLine(key: "stats.done", en: "Done", ptBR: "OK"),
        LocalizedLine(key: "toolbar.surprise", en: "Surprise Me", ptBR: "Jogo Aleatório"),
        LocalizedLine(key: "toolbar.surpriseHelp", en: "Play a random game", ptBR: "Jogar um jogo aleatório"),
        LocalizedLine(key: "toolbar.back", en: "Back", ptBR: "Voltar"),
        LocalizedLine(key: "toolbar.backHelp", en: "Back to %@", ptBR: "Voltar para %@"),
        LocalizedLine(key: "toolbar.newDeal", en: "New Deal", ptBR: "Nova distribuição"),
        LocalizedLine(key: "toolbar.restartDeal", en: "Restart Deal", ptBR: "Recomeçar distribuição"),
        LocalizedLine(key: "toolbar.deal", en: "Deal", ptBR: "Distribuição"),
        LocalizedLine(key: "deal.previous", en: "Previous deal", ptBR: "Distribuição anterior"),
        LocalizedLine(key: "deal.next", en: "Next deal", ptBR: "Próxima distribuição"),
        LocalizedLine(key: "toolbar.move.one", en: "%d move", ptBR: "%d jogada"),
        LocalizedLine(key: "toolbar.move.many", en: "%d moves", ptBR: "%d jogadas"),
        LocalizedLine(key: "toolbar.pass", en: "Pass %d", ptBR: "Passagem %d"),
        LocalizedLine(key: "toolbar.score", en: "Score %d", ptBR: "Pontos %d"),
        LocalizedLine(key: "toolbar.undo", en: "Undo", ptBR: "Desfazer"),
        LocalizedLine(key: "toolbar.redo", en: "Redo", ptBR: "Refazer"),
        LocalizedLine(key: "toolbar.hint", en: "Hint", ptBR: "Dica"),
        LocalizedLine(key: "toolbar.autoComplete", en: "Auto-Complete", ptBR: "Conclusão automática"),
        LocalizedLine(key: "toolbar.rules", en: "Rules", ptBR: "Regras"),
        LocalizedLine(key: "toolbar.statistics", en: "Statistics", ptBR: "Estatísticas"),
        LocalizedLine(key: "toolbar.felt", en: "Felt", ptBR: "Feltro"),
        LocalizedLine(key: "toolbar.tableColor", en: "Table color", ptBR: "Cor da mesa"),
        LocalizedLine(key: "felt.classicGreen", en: "Classic Green", ptBR: "Verde clássico"),
        LocalizedLine(key: "felt.royalBlue", en: "Royal Blue", ptBR: "Azul real"),
        LocalizedLine(key: "felt.burgundy", en: "Burgundy", ptBR: "Bordô"),
        LocalizedLine(key: "felt.slate", en: "Slate", ptBR: "Ardósia"),
        LocalizedLine(key: "toolbar.cardset", en: "Cardset", ptBR: "Baralho"),
        LocalizedLine(key: "toolbar.table", en: "Table", ptBR: "Mesa"),
        LocalizedLine(key: "toolbar.sound", en: "Sound", ptBR: "Som"),
        LocalizedLine(key: "settings.builtinCards", en: "Built-in Cards", ptBR: "Cartas internas"),
        LocalizedLine(key: "settings.classicCards", en: "Classic", ptBR: "Clássico"),
        LocalizedLine(key: "settings.feltThemes", en: "Felt colors", ptBR: "Cores de feltro"),
        LocalizedLine(key: "settings.tiles", en: "Table tiles", ptBR: "Ladrilhos da mesa"),
        LocalizedLine(key: "settings.soundOn", en: "Sound on", ptBR: "Som ligado"),
        LocalizedLine(key: "settings.soundOff", en: "Sound off", ptBR: "Som desligado"),
        LocalizedLine(key: "settings.soundSet", en: "Card sounds", ptBR: "Sons das cartas"),
        LocalizedLine(key: "settings.soundSetHelp", en: "Classic plays the original card samples. Casino plays the Kenney clips.", ptBR: "Clássico toca as amostras originais das cartas. Cassino toca os clipes de Kenney."),
        LocalizedLine(key: "settings.soundClassic", en: "Classic", ptBR: "Clássico"),
        LocalizedLine(key: "settings.soundCasino", en: "Casino", ptBR: "Cassino"),
        LocalizedLine(key: "settings.automaticHints", en: "Automatic hints", ptBR: "Dicas automáticas"),
        LocalizedLine(key: "settings.automaticHintsOn", en: "Automatic hints on", ptBR: "Dicas automáticas ligadas"),
        LocalizedLine(key: "settings.automaticHintsOff", en: "Automatic hints off", ptBR: "Dicas automáticas desligadas"),
        LocalizedLine(key: "settings.automaticHintsHelp", en: "Outline a legal place while a card is selected", ptBR: "Marcar um destino válido enquanto uma carta está selecionada"),
        LocalizedLine(key: "settings.motion", en: "Card motion", ptBR: "Movimento das cartas"),
        LocalizedLine(key: "settings.motionHelp", en: "How a card covers the one under it", ptBR: "Como uma carta cobre a que está embaixo"),
        LocalizedLine(key: "settings.motionFade", en: "Fade", ptBR: "Esmaecer"),
        LocalizedLine(key: "settings.motionOverlap", en: "Dry overlap", ptBR: "Sobreposição seca"),
        LocalizedLine(key: "menu.showGame", en: "Show Game", ptBR: "Mostrar o jogo"),
        LocalizedLine(key: "win.title", en: "Won", ptBR: "Vitória"),
        LocalizedLine(key: "win.detail", en: "%1$@ · %2$@", ptBR: "%1$@ · %2$@"),
        LocalizedLine(key: "status.noMoves", en: "No moves.", ptBR: "Não há jogadas."),
        LocalizedLine(key: "status.nothingToFinish", en: "Nothing to finish automatically.", ptBR: "Nada para concluir automaticamente."),
        LocalizedLine(key: "status.dealFromStock", en: "Deal from the stock.", ptBR: "Compre do monte."),
        LocalizedLine(key: "card.faceDown", en: "Face-down card", ptBR: "Carta virada"),
        LocalizedLine(key: "card.name", en: "%1$@ of %2$@", ptBR: "%1$@ de %2$@"),
        LocalizedLine(key: "language.menu", en: "Language", ptBR: "Idioma"),
        LocalizedLine(key: "language.system", en: "System Default", ptBR: "Padrão do sistema"),
        LocalizedLine(key: "language.english", en: "English", ptBR: "Inglês"),
        LocalizedLine(key: "language.portuguese", en: "Português do Brasil", ptBR: "Português do Brasil"),
        LocalizedLine(key: "hint.dealStock", en: "Deal from the stock", ptBR: "Comprar do monte"),
        LocalizedLine(key: "hint.turnWaste", en: "Turn the waste", ptBR: "Virar o descarte"),
        LocalizedLine(key: "hint.dealCard", en: "Deal a card", ptBR: "Comprar uma carta"),
        LocalizedLine(key: "hint.dealRow", en: "Deal a row", ptBR: "Distribuir uma fileira"),
        LocalizedLine(key: "hint.moveOnto", en: "Move %1$@ onto %2$@", ptBR: "Mover %1$@ sobre %2$@"),
        LocalizedLine(key: "hint.moveTo", en: "Move %1$@ to %2$@", ptBR: "Mover %1$@ para %2$@"),
        LocalizedLine(key: "hint.moveCountOnto", en: "Move %1$d cards onto %2$@", ptBR: "Mover %1$d cartas sobre %2$@"),
        LocalizedLine(key: "hint.moveCountTo", en: "Move %1$d cards to %2$@", ptBR: "Mover %1$d cartas para %2$@"),
        LocalizedLine(key: "hint.playOnto", en: "Play %1$@ onto %2$@", ptBR: "Jogar %1$@ sobre %2$@"),
        LocalizedLine(key: "hint.discard", en: "Discard %1$@", ptBR: "Descartar %1$@"),
        LocalizedLine(key: "hint.removeKing", en: "Remove the King of %1$@", ptBR: "Remover o Rei de %1$@"),
        LocalizedLine(key: "hint.pair", en: "Pair %1$@ with %2$@", ptBR: "Formar par de %1$@ com %2$@"),
        LocalizedLine(key: "pile.stock", en: "Stock", ptBR: "Monte"),
        LocalizedLine(key: "pile.waste", en: "Waste", ptBR: "Descarte"),
        LocalizedLine(key: "pile.discard", en: "Discard", ptBR: "Descarte"),
        LocalizedLine(key: "pile.reserve", en: "Reserve", ptBR: "Reserva"),
        LocalizedLine(key: "pile.row", en: "Row", ptBR: "Fileira"),
        LocalizedLine(key: "pile.column", en: "Column %d", ptBR: "Coluna %d"),
        LocalizedLine(key: "pile.freeCell", en: "Free Cell %d", ptBR: "Célula livre %d"),
        LocalizedLine(key: "pile.foundation", en: "Foundation %d", ptBR: "Fundação %d"),
        LocalizedLine(key: "pile.foundationSuit", en: "Foundation %1$@", ptBR: "Fundação de %1$@"),
        LocalizedLine(key: "pile.pyramid", en: "Pyramid %d", ptBR: "Pirâmide %d"),
        LocalizedLine(key: "pile.peak", en: "Peak %d", ptBR: "Pico %d"),
        LocalizedLine(key: "suit.clubs", en: "Clubs", ptBR: "Paus"),
        LocalizedLine(key: "suit.diamonds", en: "Diamonds", ptBR: "Ouros"),
        LocalizedLine(key: "suit.hearts", en: "Hearts", ptBR: "Copas"),
        LocalizedLine(key: "suit.spades", en: "Spades", ptBR: "Espadas"),
        LocalizedLine(key: "rank.ace", en: "Ace", ptBR: "Ás"),
        LocalizedLine(key: "rank.jack", en: "Jack", ptBR: "Valete"),
        LocalizedLine(key: "rank.queen", en: "Queen", ptBR: "Dama"),
        LocalizedLine(key: "rank.king", en: "King", ptBR: "Rei")
    ]
}

public enum StringCatalog {
    private static let english = assemble(.en)
    private static let portuguese = assemble(.ptBR)

    public static func text(_ key: String, _ language: CatalogLanguage) -> String {
        let table = language == .ptBR ? portuguese : english
        if let value = table[key], !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return value
        }
        if let value = english[key], !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return value
        }
        return key
    }

    public static func format(_ key: String, _ language: CatalogLanguage, _ arguments: CVarArg...) -> String {
        let template = text(key, language)
        return String(format: template, locale: language.locale, arguments: arguments)
    }

    public static func table(_ language: CatalogLanguage) -> [String: String] {
        language == .ptBR ? portuguese : english
    }

    public static func categoryKey(for englishCategory: String) -> String {
        switch englishCategory {
        case "Klondike type": "category.klondike"
        case "FreeCell type": "category.freecell"
        case "Spider type": "category.spider"
        case "Yukon type": "category.yukon"
        case "Baker's Dozen type": "category.bakersDozen"
        case "Fan type": "category.fan"
        case "Beleaguered Castle type": "category.beleagueredCastle"
        case "Raglan type": "category.raglan"
        case "Forty Thieves type": "category.fortyThieves"
        case "Canfield type": "category.canfield"
        case "Pairing type": "category.pairing"
        case "Golf type": "category.golf"
        case "Aces Up type": "category.acesUp"
        case "Accordion type": "category.accordion"
        case "Gypsy type": "category.gypsy"
        case "Calculation type": "category.calculation"
        case "Numerica type": "category.numerica"
        case "Montana type": "category.montana"
        case "Terrace type": "category.terrace"
        case "Clock type": "category.clock"
        case "Sultan type": "category.sultan"
        case "Osmosis type": "category.osmosis"
        case "Carpet type": "category.carpet"
        default: "category.unknown.\(englishCategory)"
        }
    }

    public static func languageTitle(_ language: AppLanguage, displayedIn ui: CatalogLanguage) -> String {
        switch language {
        case .system: text("language.system", ui)
        case .en: text("language.english", ui)
        case .ptBR: text("language.portuguese", ui)
        }
    }

    private static func assemble(_ language: CatalogLanguage) -> [String: String] {
        var map: [String: String] = [:]
        for line in InterfaceCopy.lines {
            map[line.key] = language == .en ? line.en : line.ptBR
        }
        for meta in GameCatalog.allMetadata {
            let nameKey = "game.\(meta.id).name"
            let rulesKey = "game.\(meta.id).rules"
            let category = categoryKey(for: meta.category)
            if language == .en {
                map[nameKey] = meta.name
                map[rulesKey] = meta.rulesSummary
                map[category] = meta.category
            } else {
                map[nameKey] = GameTranslations.games[meta.id]?.name ?? ""
                map[rulesKey] = GameTranslations.games[meta.id]?.rules ?? ""
                map[category] = GameTranslations.categories[meta.category] ?? ""
            }
        }
        for difficulty in Difficulty.allCases {
            if language == .en {
                map[difficulty.localizationKey] = difficulty.label
            } else {
                map[difficulty.localizationKey] = GameTranslations.difficulties[difficulty] ?? ""
            }
        }
        return map
    }
}

extension Suit {
    public func localizedName(_ language: CatalogLanguage) -> String {
        switch self {
        case .clubs: StringCatalog.text("suit.clubs", language)
        case .diamonds: StringCatalog.text("suit.diamonds", language)
        case .hearts: StringCatalog.text("suit.hearts", language)
        case .spades: StringCatalog.text("suit.spades", language)
        }
    }
}

extension Rank {
    public func localizedName(_ language: CatalogLanguage) -> String {
        switch self {
        case .ace: StringCatalog.text("rank.ace", language)
        case .jack: StringCatalog.text("rank.jack", language)
        case .queen: StringCatalog.text("rank.queen", language)
        case .king: StringCatalog.text("rank.king", language)
        default: symbol
        }
    }
}

extension Card {
    public func named(_ language: CatalogLanguage) -> String {
        StringCatalog.format("card.name", language, rank.localizedName(language), suit.localizedName(language))
    }
}

public enum PileTitle {
    public static func localized(_ label: String, language: CatalogLanguage) -> String {
        switch label {
        case "Stock": return StringCatalog.text("pile.stock", language)
        case "Waste": return StringCatalog.text("pile.waste", language)
        case "Discard": return StringCatalog.text("pile.discard", language)
        case "Reserve": return StringCatalog.text("pile.reserve", language)
        case "Row": return StringCatalog.text("pile.row", language)
        default: break
        }
        if let number = integer(after: "Column ", in: label) {
            return StringCatalog.format("pile.column", language, number)
        }
        if let number = integer(after: "Free Cell ", in: label) {
            return StringCatalog.format("pile.freeCell", language, number)
        }
        if let number = integer(after: "Pyramid ", in: label) {
            return StringCatalog.format("pile.pyramid", language, number)
        }
        if let number = integer(after: "Peak ", in: label) {
            return StringCatalog.format("pile.peak", language, number)
        }
        if label.hasPrefix("Foundation ") {
            let rest = String(label.dropFirst("Foundation ".count))
            if let suit = Suit.allCases.first(where: { $0.name == rest }) {
                return StringCatalog.format("pile.foundationSuit", language, suit.localizedName(language))
            }
            if let number = Int(rest) {
                return StringCatalog.format("pile.foundation", language, number)
            }
        }
        return label
    }

    private static func integer(after prefix: String, in label: String) -> Int? {
        guard label.hasPrefix(prefix) else { return nil }
        return Int(label.dropFirst(prefix.count))
    }
}
