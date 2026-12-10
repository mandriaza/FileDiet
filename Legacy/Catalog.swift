import Foundation

/// Quão seguro é apagar o conteúdo de um item.
enum Safety: Int, Sendable, Comparable {
    case safe, careful, keep

    static func < (a: Safety, b: Safety) -> Bool { a.rawValue < b.rawValue }

    var label: String {
        switch self {
        case .safe: "Seguro"
        case .careful: "Cuidado"
        case .keep: "Não mexer"
        }
    }
}

/// Um grupo de pastas que costuma entrar em "Dados do Sistema".
struct Target: Sendable, Identifiable {
    let id: String
    let name: String
    let detail: String
    let safety: Safety
    let paths: [String]
    /// Subpastas que já aparecem em outro item e não devem ser contadas duas vezes.
    var excluding: [String] = []
    /// Mostrar as maiores subpastas (útil em pastas que juntam muitos apps).
    var breakdown = false
}

enum Catalog {
    static let home = FileManager.default.homeDirectoryForCurrentUser.path

    static func h(_ p: String) -> String { home + "/" + p }

    /// Pasta temporária do usuário em /private/var/folders (contém C, T e 0).
    static var userTemp: String {
        (NSTemporaryDirectory() as NSString).deletingLastPathComponent
    }

    static var all: [Target] {
        [
            Target(id: "caches", name: "Caches de apps", detail: "Os apps recriam o que precisarem.",
                   safety: .safe, paths: [h("Library/Caches")], breakdown: true),
            Target(id: "logs", name: "Logs do usuário", detail: "Registros de apps; podem ser apagados.",
                   safety: .safe, paths: [h("Library/Logs")]),
            Target(id: "syslogs", name: "Logs e diagnósticos do sistema",
                   detail: "Apagar exige senha de administrador.",
                   safety: .safe, paths: ["/private/var/log", "/Library/Logs"]),
            Target(id: "syscaches", name: "Caches do sistema", detail: "Apagar exige senha de administrador.",
                   safety: .safe, paths: ["/Library/Caches"]),
            Target(id: "devcaches", name: "Caches de desenvolvimento",
                   detail: "npm, Cargo, Gradle, Maven e ~/.cache; baixados de novo quando necessário.",
                   safety: .safe,
                   paths: [h(".npm"), h(".cargo/registry"), h(".gradle/caches"), h(".m2/repository"), h(".cache")],
                   breakdown: true),
            Target(id: "derived", name: "Xcode: DerivedData", detail: "Compilações intermediárias; o Xcode refaz.",
                   safety: .safe, paths: [h("Library/Developer/Xcode/DerivedData")]),
            Target(id: "devicesupport", name: "Xcode: suporte a aparelhos",
                   detail: "Baixado de novo ao conectar o aparelho.",
                   safety: .safe, paths: [h("Library/Developer/Xcode/iOS DeviceSupport"),
                                          h("Library/Developer/Xcode/watchOS DeviceSupport")]),
            Target(id: "updates", name: "Atualizações baixadas", detail: "Instaladores de atualização já baixados.",
                   safety: .safe, paths: ["/Library/Updates"]),
            Target(id: "temp", name: "Temporários do usuário",
                   detail: "O macOS limpa sozinho ao reiniciar; apagar com apps abertos pode dar erro.",
                   safety: .careful, paths: [userTemp], breakdown: true),
            Target(id: "simulators", name: "Simuladores do Xcode", detail: "Apague pelo Xcode ou com xcrun simctl.",
                   safety: .careful, paths: [h("Library/Developer/CoreSimulator")], breakdown: true),
            Target(id: "archives", name: "Xcode: Archives", detail: "Versões já geradas dos seus apps.",
                   safety: .careful, paths: [h("Library/Developer/Xcode/Archives")]),
            Target(id: "iosbackup", name: "Backups de iPhone e iPad",
                   detail: "Confira se há cópia no iCloud antes de apagar.",
                   safety: .careful, paths: [h("Library/Application Support/MobileSync/Backup")], breakdown: true),
            Target(id: "appsupport", name: "Dados de apps (Application Support)",
                   detail: "Configurações e dados dos apps; limpe pelo próprio app.",
                   safety: .keep, paths: [h("Library/Application Support")],
                   excluding: [h("Library/Application Support/MobileSync")], breakdown: true),
            Target(id: "containers", name: "Containers de apps",
                   detail: "Dados de apps da App Store, Docker etc.; limpe pelo próprio app.",
                   safety: .keep, paths: [h("Library/Containers"), h("Library/Group Containers")],
                   breakdown: true),
            Target(id: "swap", name: "Memória virtual (swap)", detail: "Gerida pelo macOS; diminui ao reiniciar.",
                   safety: .keep, paths: ["/private/var/vm"]),
        ]
    }
}
