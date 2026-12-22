import AppKit
import PySolEngine

/// The menus AppKit and SwiftUI add themselves (File, Edit, View, Window, Help, and the
/// standard items inside the app menu) follow the language the bundle launched in, not the
/// in-app language picker. The bundle launches in English, so in Portuguese those items stayed
/// English while the app's own items were Portuguese, and the other way round after a switch.
///
/// A live switch cannot reload the bundle's localization, so after launch, after every language
/// change, and just before a menu opens, the standard items are retitled with the system's own
/// translations, read from AppKit's and SwiftUI's pt-BR tables on this Mac. Only titles that
/// match a known standard item, in either language, are touched; the app's own items are left
/// alone. The Apple menu belongs to the system and is not touched.
@MainActor
enum SystemMenuLanguage {
    /// English title, Portuguese title.
    static let pairs: [(en: String, pt: String)] = [
        ("File", "Arquivo"), ("Edit", "Editar"), ("View", "Visualizar"), ("Window", "Janela"),
        ("Help", "Ajuda"), ("Format", "Formatar"), ("Font", "Fonte"),
        ("Services", "Serviços"), ("Services Settings…", "Ajustes dos Serviços…"),
        ("Hide Others", "Ocultar Outros"), ("Show All", "Mostrar Tudo"),
        ("Quit and Keep Windows", "Encerrar e Manter as Janelas"),
        ("Quit and Close All Windows", "Encerrar e Fechar Todas as Janelas"),
        ("Close", "Fechar"), ("Close All", "Fechar Todas"),
        ("Cut", "Cortar"), ("Copy", "Copiar"), ("Paste", "Colar"),
        ("Paste and Match Style", "Colar com o Mesmo Estilo"), ("Delete", "Apagar"),
        ("Select All", "Selecionar Tudo"), ("Undo", "Desfazer"), ("Redo", "Refazer"),
        ("AutoFill", "Preenchimento Automático"), ("Contact…", "Contato…"),
        ("Passwords…", "Senhas…"), ("Credit Card…", "Cartão de Crédito…"),
        ("Start Dictation", "Iniciar Ditado"), ("Start Dictation…", "Iniciar Ditado…"),
        ("Stop Dictation", "Parar Ditado"),
        ("Emoji & Symbols", "Emoji e Símbolos"),
        ("Enter Full Screen", "Entrar em Tela Cheia"), ("Exit Full Screen", "Sair da Tela Cheia"),
        ("Toggle Sidebar", "Alternar Barra Lateral"), ("Show Toolbar", "Mostrar Barra de Ferramentas"), ("Hide Toolbar", "Ocultar Barra de Ferramentas"),
        ("Customize Toolbar…", "Personalizar Barra de Ferramentas…"),
        ("Show Tab Bar", "Mostrar Barra de Abas"), ("Hide Tab Bar", "Ocultar Barra de Abas"),
        ("Show All Tabs", "Mostrar Todas as Abas"),
        ("Minimize", "Minimizar"), ("Minimize All", "Minimizar Todas"),
        ("Zoom", "Zoom"), ("Zoom All", "Zoom em Todas"), ("Fill", "Preencher"),
        ("Center", "Centralizar"), ("Move & Resize", "Mover e Redimensionar"),
        ("Full Screen Tile", "Mosaico em Tela Cheia"),
        ("Bring All to Front", "Trazer Todas para a Frente"),
        ("Arrange in Front", "Organizar em Primeiro Plano"),
        ("Remove Window from Set", "Remover Janela do Grupo"),
        ("Halves", "Metades"), ("Left", "Esquerda"), ("Right", "Direita"),
        ("Top", "Superior"), ("Bottom", "Inferior"), ("Quarters", "Quartos"),
        ("Top Left", "Superior Esquerda"), ("Top Right", "Superior Direita"),
        ("Bottom Left", "Inferior Esquerda"), ("Bottom Right", "Inferior Direita"),
        ("Arrange", "Organizar"), ("Fill & Arrange", "Preencher e Organizar"),
        ("Left & Right", "Esquerda e Direita"), ("Left & Quarters", "Esquerda e Quartos"),
        ("Right & Left", "Direita e Esquerda"), ("Right & Quarters", "Direita e Quartos"),
        ("Top & Bottom", "Superior e Inferior"), ("Top & Quarters", "Superior e Quartos"),
        ("Bottom & Top", "Inferior e Superior"), ("Bottom & Quarters", "Inferior e Quartos"),
        ("Return to Previous Size", "Retornar ao Tamanho Anterior"),
        ("Left of Screen", "Esquerda da Tela"), ("Right of Screen", "Direita da Tela"),
        ("Tile Window to Left of Screen", "Posicionar Janela à Esquerda da Tela"),
        ("Tile Window to Right of Screen", "Posicionar Janela à Direita da Tela"),
        ("Show Previous Tab", "Mostrar Aba Anterior"), ("Show Next Tab", "Mostrar Aba Seguinte"),
        ("Move Tab to New Window", "Mover Aba para Nova Janela"),
        ("Merge All Windows", "Combinar Todas as Janelas"),
        ("Find", "Buscar"), ("Find…", "Buscar…"), ("Find and Replace…", "Buscar e Substituir…"),
        ("Find Next", "Buscar Seguinte"), ("Find Previous", "Buscar Anterior"),
        ("Use Selection for Find", "Usar Seleção para Buscar"), ("Jump to Selection", "Ir para Seleção"),
        ("Spelling and Grammar", "Ortografia e Gramática"),
        ("Show Spelling and Grammar", "Mostrar Ortografia e Gramática"),
        ("Hide Spelling and Grammar", "Ocultar Ortografia e Gramática"),
        ("Check Document Now", "Verificar o Documento Agora"),
        ("Check Spelling While Typing", "Verificar Ortografia Durante Digitação"),
        ("Check Grammar With Spelling", "Verificar Gramática com Ortografia"),
        ("Correct Spelling Automatically", "Corrigir Ortografia Automaticamente"),
        ("Substitutions", "Substituições"), ("Show Substitutions", "Mostrar Substituições"),
        ("Hide Substitutions", "Ocultar Substituições"),
        ("Smart Copy/Paste", "Copiar/Colar Inteligente"), ("Smart Quotes", "Aspas Inteligentes"),
        ("Smart Dashes", "Hifens Inteligentes"), ("Smart Links", "Links Inteligentes"),
        ("Data Detectors", "Detectores de Dados"), ("Text Replacement", "Substituição de Texto"),
        ("Transformations", "Maiúsculas/Minúsculas"), ("Make Upper Case", "Tudo em Maiúsculas"),
        ("Make Lower Case", "Tudo em Minúsculas"), ("Capitalize", "Letras Iniciais em Maiúsculas"),
        ("Speech", "Fala"), ("Start Speaking", "Começar a Falar"), ("Stop Speaking", "Parar de Falar"),
        ("Writing Tools", "Ferramentas de Escrita"), ("Show Writing Tools", "Mostrar Ferramentas de Escrita"),
        ("Share", "Compartilhar"),
    ]

    /// Titles that carry the app name: prefix and suffix around it, in each language.
    static let named: [(enPrefix: String, enSuffix: String, ptPrefix: String, ptSuffix: String)] = [
        ("Hide ", "", "Ocultar ", ""),
        ("Quit ", "", "Encerrar ", ""),
        ("About ", "", "Sobre o App ", ""),
        ("", " Help", "Ajuda do ", ""),
    ]

    private static let toPortuguese: [String: String] = {
        var map: [String: String] = [:]
        for pair in pairs { map[pair.en] = pair.pt; map[pair.pt] = pair.pt }
        return map
    }()

    private static let toEnglish: [String: String] = {
        var map: [String: String] = [:]
        for pair in pairs { map[pair.en] = pair.en; map[pair.pt] = pair.en }
        return map
    }()

    /// The standard title translated, or nil when the title is not a known standard item.
    static func translated(_ title: String, to language: CatalogLanguage, appNames: [String]) -> String? {
        let table = language == .ptBR ? toPortuguese : toEnglish
        if let hit = table[title] { return hit == title ? nil : hit }
        for form in named {
            for name in appNames where !name.isEmpty {
                let en = form.enPrefix + name + form.enSuffix
                let pt = form.ptPrefix + name + form.ptSuffix
                guard title == en || title == pt else { continue }
                let target = language == .ptBR ? pt : en
                return target == title ? nil : target
            }
        }
        return nil
    }

    static func appNames() -> [String] {
        var names: [String] = []
        for key in ["CFBundleDisplayName", "CFBundleName"] {
            if let name = Bundle.main.object(forInfoDictionaryKey: key) as? String { names.append(name) }
        }
        names.append(ProcessInfo.processInfo.processName)
        return names
    }

    /// The Apple menu, if it is in the main menu (its submenu title is "Apple").
    static func appleOf(_ main: NSMenu) -> NSMenu? {
        guard let first = main.items.first, first.submenu?.title == "Apple" else { return nil }
        return first.submenu
    }

    static func apply(language: CatalogLanguage) {
        guard let main = NSApp.mainMenu else { return }
        let names = appNames()
        // Item 0 is the Apple menu, drawn by the system in the system language.
        // On this macOS the Apple menu is not part of NSApp.mainMenu, so item 0 is the app menu.
        for item in main.items where item.submenu !== appleOf(main) {
            retitle(item, language: language, appNames: names)
            // The menu bar shows the submenu's title, not the item's title.
            if let submenu = item.submenu, let next = translated(submenu.title, to: language, appNames: names) {
                submenu.title = next
            }
            if let submenu = item.submenu {
                for child in submenu.items { walk(child, language: language, appNames: names) }
            }
        }
    }

    private static func walk(_ item: NSMenuItem, language: CatalogLanguage, appNames: [String]) {
        retitle(item, language: language, appNames: appNames)
        guard let submenu = item.submenu else { return }
        // The Services submenu lists services installed on the Mac, named by their own apps.
        if submenu === NSApp.servicesMenu {
            for child in submenu.items where child.title == "Services Settings…" || child.title == "Ajustes dos Serviços…" {
                retitle(child, language: language, appNames: appNames)
            }
            return
        }
        for child in submenu.items { walk(child, language: language, appNames: appNames) }
    }

    private static func retitle(_ item: NSMenuItem, language: CatalogLanguage, appNames: [String]) {
        guard !item.isSeparatorItem else { return }
        if let next = translated(item.title, to: language, appNames: appNames) {
            item.title = next
        }
    }

    private static var observers: [NSObjectProtocol] = []
    private static var languageProvider: (() -> CatalogLanguage)?

    /// Retitles now and again whenever the menu bar or a menu is about to be shown, because
    /// AppKit and SwiftUI rebuild standard items (Full Screen, tiling) in the launch language.
    static func start(language: @escaping () -> CatalogLanguage) {
        languageProvider = language
        guard observers.isEmpty else {
            refresh()
            return
        }
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { refresh() }
        })
        observers.append(center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { refresh() }
        })
        observers.append(center.addObserver(forName: NSWindow.didEnterFullScreenNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { refresh() }
        })
        observers.append(center.addObserver(forName: NSWindow.didExitFullScreenNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { refresh() }
        })
        refresh()
        // SwiftUI finishes building the menu bar shortly after launch.
        for delay in [0.2, 1.0, 3.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { refresh() }
        }
    }

    static func refresh() {
        guard let languageProvider else { return }
        let language = languageProvider()
        apply(language: language)
    }

    /// After the in-app language changes, SwiftUI updates its commands on the next turns.
    static func languageDidChange() {
        refresh()
        for delay in [0.05, 0.3, 1.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { refresh() }
        }
    }
}
