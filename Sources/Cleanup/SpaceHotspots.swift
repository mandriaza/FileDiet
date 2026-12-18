import Foundation

/// "Onde está o espaço": as pastas que mais ocupam na pasta pessoal. Quando quase tudo de uma pasta está
/// numa só subpasta, desce até ela (Filmes → CapCut → User Data), para apontar o culpado de verdade.
enum SpaceHotspots {
    struct Folder: Sendable, Identifiable, Hashable {
        let path: String
        let bytes: Int64
        var id: String { path }
        /// "Movies › CapCut" (caminho a partir da pasta pessoal).
        var label: String {
            let home = CleanupCatalog.home
            let rel = path.hasPrefix(home + "/") ? String(path.dropFirst(home.count + 1)) : path
            return rel.split(separator: "/").joined(separator: " › ")
        }
    }

    static let count = 5
    /// Desce para a subpasta que tiver pelo menos esta fração da pasta de cima.
    static let dominantShare = 0.6
    static let minBytes: Int64 = 1_000_000_000
    static let maxDepth = 4

    static func find(home: String = CleanupCatalog.home) -> [Folder] {
        let top = children(of: home).filter { !$0.path.hasSuffix("/.Trash") }
        return top.prefix(count).map { descend($0, depth: 0) }
            .filter { $0.bytes >= minBytes }
            .sorted { $0.bytes > $1.bytes }
    }

    /// Subpastas (sem links nem pacotes) com o tamanho de cada uma, da maior para a menor.
    static func children(of dir: String) -> [Folder] {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: dir) else { return [] }
        var out: [Folder] = []
        for name in names {
            if Task.isCancelled { break }
            let full = dir + "/" + name
            guard let v = try? URL(fileURLWithPath: full).resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey,
                                                                                    .isPackageKey]),
                  v.isDirectory == true, v.isSymbolicLink != true else { continue }
            let size = DiskUsage.size(of: full).bytes
            if size > 0 { out.append(Folder(path: full, bytes: size)) }
        }
        return out.sorted { $0.bytes > $1.bytes }
    }

    private static func descend(_ f: Folder, depth: Int) -> Folder {
        guard depth < maxDepth, !Task.isCancelled else { return f }
        let isPackage = (try? URL(fileURLWithPath: f.path).resourceValues(forKeys: [.isPackageKey]))?.isPackage == true
        guard !isPackage, let biggest = children(of: f.path).first,
              Double(biggest.bytes) >= Double(f.bytes) * dominantShare else { return f }
        return descend(biggest, depth: depth + 1)
    }
}
