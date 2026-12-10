import Foundation

// Navegadores conhecidos e os tipos de dado que o módulo Privacidade oferece limpar.
// Senhas, favoritos, extensões e configurações nunca entram aqui.

enum PrivacyEngine: Sendable {
    case chromium, firefox, safari
}

struct PrivacyBrowser: Sendable, Identifiable, Hashable {
    let id: String
    let name: String
    let bundleIDs: [String]
    let engine: PrivacyEngine
    /// Pasta de dados (perfis), relativa à pasta pessoal.
    let dataDir: String
    /// Pasta de cache, relativa à pasta pessoal.
    let cacheDir: String
    /// O perfil principal fica na raiz da pasta de dados (Opera), não em "Default".
    var rootProfile = false

    static let all: [PrivacyBrowser] = [
        PrivacyBrowser(id: "safari", name: "Safari", bundleIDs: ["com.apple.Safari"], engine: .safari,
                       dataDir: "Library/Safari", cacheDir: "Library/Caches/com.apple.Safari"),
        PrivacyBrowser(id: "chrome", name: "Google Chrome", bundleIDs: ["com.google.Chrome"], engine: .chromium,
                       dataDir: "Library/Application Support/Google/Chrome",
                       cacheDir: "Library/Caches/Google/Chrome"),
        PrivacyBrowser(id: "edge", name: "Microsoft Edge", bundleIDs: ["com.microsoft.edgemac"], engine: .chromium,
                       dataDir: "Library/Application Support/Microsoft Edge",
                       cacheDir: "Library/Caches/Microsoft Edge"),
        PrivacyBrowser(id: "brave", name: "Brave", bundleIDs: ["com.brave.Browser"], engine: .chromium,
                       dataDir: "Library/Application Support/BraveSoftware/Brave-Browser",
                       cacheDir: "Library/Caches/BraveSoftware/Brave-Browser"),
        PrivacyBrowser(id: "firefox", name: "Firefox", bundleIDs: ["org.mozilla.firefox"], engine: .firefox,
                       dataDir: "Library/Application Support/Firefox/Profiles",
                       cacheDir: "Library/Caches/Firefox/Profiles"),
        PrivacyBrowser(id: "arc", name: "Arc", bundleIDs: ["company.thebrowser.Browser"], engine: .chromium,
                       dataDir: "Library/Application Support/Arc/User Data",
                       cacheDir: "Library/Caches/Arc/User Data"),
        PrivacyBrowser(id: "opera", name: "Opera", bundleIDs: ["com.operasoftware.Opera"], engine: .chromium,
                       dataDir: "Library/Application Support/com.operasoftware.Opera",
                       cacheDir: "Library/Caches/com.operasoftware.Opera", rootProfile: true),
        PrivacyBrowser(id: "vivaldi", name: "Vivaldi", bundleIDs: ["com.vivaldi.Vivaldi"], engine: .chromium,
                       dataDir: "Library/Application Support/Vivaldi",
                       cacheDir: "Library/Caches/Vivaldi"),
    ]
}

enum PrivacyKind: String, Sendable, CaseIterable {
    case cache, history, cookies, forms, recents, quickLook

    var title: String {
        switch self {
        case .cache: "Cache"
        case .history: "Histórico"
        case .cookies: "Cookies"
        case .forms: "Formulários e autopreenchimento"
        case .recents: "Itens recentes"
        case .quickLook: "Miniaturas da Visualização Rápida"
        }
    }

    var symbol: String {
        switch self {
        case .cache: "internaldrive"
        case .history: "clock.arrow.circlepath"
        case .cookies: "person.crop.circle.badge.xmark"
        case .forms: "character.cursor.ibeam"
        case .recents: "list.bullet.rectangle"
        case .quickLook: "eye"
        }
    }

    var safety: Safety {
        switch self {
        case .cache, .recents, .quickLook: .safe
        case .history, .cookies, .forms: .careful
        }
    }

    /// Marcado por padrão depois do escaneamento.
    var defaultOn: Bool { self == .cache }

    func explanation(for engine: PrivacyEngine?) -> String {
        switch self {
        case .cache:
            return "Cópias temporárias de páginas, imagens e scripts. O navegador recria tudo; "
                + "os sites só abrem um pouco mais devagar na primeira visita."
        case .history:
            if engine == .safari {
                return "Apaga a lista de páginas visitadas e as sugestões baseadas nela. Favoritos e senhas "
                    + "ficam. Se o Safari sincroniza pelo iCloud, o histórico pode voltar de outros aparelhos."
            }
            return "Apaga a lista de páginas visitadas, downloads listados e as sugestões da barra de endereço. "
                + "Favoritos e senhas ficam."
        case .cookies:
            let base = "Desconecta você dos sites (e-mail, redes sociais, bancos): será preciso entrar de novo. "
                + "Preferências guardadas pelos sites também se perdem."
            if engine == .safari {
                return base + " O arquivo de cookies em ~/Library/Cookies também é usado por outros apps do sistema."
            }
            return base
        case .forms:
            if engine == .firefox {
                return "Apaga os textos que o Firefox sugere ao preencher formulários. Senhas ficam."
            }
            return "Apaga as sugestões de preenchimento: textos digitados, endereços e cartões salvos no navegador. "
                + "Mecanismos de busca personalizados podem voltar ao padrão. Senhas ficam."
        case .recents:
            return "Esvazia as listas de documentos, apps e servidores recentes (menu Apple › Itens Recentes e "
                + "menus Abrir Recente). Os arquivos em si não são tocados."
        case .quickLook:
            return "Apaga as miniaturas guardadas pela Visualização Rápida, que podem mostrar arquivos já apagados. "
                + "Roda “qlmanage -r cache”; as miniaturas são refeitas quando necessário."
        }
    }
}

/// Algo que pode ser limpo: um tipo de dado de um perfil de um navegador (ou do sistema).
struct PrivacyItem: Sendable, Identifiable, Hashable {
    let id: String
    /// Id do navegador, ou `PrivacyItem.systemID`.
    let ownerID: String
    let kind: PrivacyKind
    let profile: String
    /// Caminhos que vão para a Lixeira (bancos de dados já com os -journal/-wal/-shm).
    let paths: [String]
    let bytes: Int64
    let partial: Bool

    static let systemID = "system"
}

struct PrivacyBrowserResult: Sendable, Identifiable {
    let browser: PrivacyBrowser
    let appPath: String?
    let items: [PrivacyItem]
    /// Perfis encontrados (nomes para exibir).
    let profiles: [String]
    /// Alguma pasta do navegador existe mas não pôde ser lida (falta Acesso Total ao Disco).
    let needsAccess: Bool

    var id: String { browser.id }
}

struct PrivacySystemResult: Sendable {
    var items: [PrivacyItem] = []
    var needsAccess = false
    /// Redes Wi-Fi conhecidas (só informativo). nil = não foi possível ler.
    var wifiNetworks: [String]?
    var wifiInterface: String?
}

struct PrivacyFailure: Sendable, Identifiable {
    let id = UUID()
    let path: String
    let reason: String
}

struct PrivacyReport: Sendable {
    var freed: Int64 = 0
    var moved = 0
    var failures: [PrivacyFailure] = []
    /// Resultado do reset do cache da Visualização Rápida, se foi pedido.
    var quickLook: (ok: Bool, message: String)?
}

/// O que a limpeza faz de fato. Injetável para testes (que nunca devem usar a Lixeira real).
struct PrivacyActions: Sendable {
    var trash: @Sendable ([String]) -> FileOps.TrashResult
    var resetQuickLook: @Sendable () -> (ok: Bool, message: String)

    static let live = PrivacyActions(
        trash: { FileOps.trash($0) },
        resetQuickLook: {
            guard let out = PrivacyScanner.run("/usr/bin/qlmanage", ["-r", "cache"]) else {
                return (false, "Não foi possível rodar o qlmanage.")
            }
            return out.status == 0
                ? (true, "Cache da Visualização Rápida redefinido.")
                : (false, "O qlmanage terminou com erro \(out.status).")
        })
}
