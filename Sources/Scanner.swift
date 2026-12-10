import Foundation

struct Part: Sendable, Identifiable {
    var id: String { path }
    let path: String
    let bytes: Int64
}

/// Resultado da medição de um item do catálogo.
struct Measured: Sendable, Identifiable {
    var id: String { target.id }
    let target: Target
    let bytes: Int64
    let files: Int
    /// Alguma pasta não pôde ser lida (falta de permissão): o tamanho é parcial.
    let partial: Bool
    /// Maiores subpastas, se o item pede detalhamento.
    let parts: [Part]
    /// Pastas que existem no disco.
    let existing: [String]
}

enum Scanner {
    private static let keys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey, .isRegularFileKey]

    private final class Flag: @unchecked Sendable { var value = false }

    /// Espaço realmente ocupado em disco por uma pasta (ou arquivo), e quantos arquivos ela tem.
    static func size(of path: String, excluding: Set<String>) -> (bytes: Int64, files: Int, partial: Bool) {
        let fm = FileManager.default
        let url = URL(fileURLWithPath: path)
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: path, isDirectory: &isDir) else { return (0, 0, false) }
        if !isDir.boolValue {
            let v = try? url.resourceValues(forKeys: keys)
            return (Int64(v?.totalFileAllocatedSize ?? 0), 1, false)
        }
        if !fm.isReadableFile(atPath: path) { return (0, 0, true) }

        let denied = Flag()
        guard let e = fm.enumerator(at: url, includingPropertiesForKeys: Array(keys), options: [],
                                    errorHandler: { _, _ in denied.value = true; return true })
        else { return (0, 0, true) }

        var bytes: Int64 = 0
        var files = 0
        for case let item as URL in e {
            if !excluding.isEmpty, excluding.contains(item.path) {
                e.skipDescendants()
                continue
            }
            guard let v = try? item.resourceValues(forKeys: keys), v.isRegularFile == true else { continue }
            bytes += Int64(v.totalFileAllocatedSize ?? 0)
            files += 1
        }
        return (bytes, files, denied.value)
    }

    static func measure(_ t: Target) -> Measured {
        let fm = FileManager.default
        let excluded = Set(t.excluding)
        let existing = t.paths.filter { fm.fileExists(atPath: $0) }
        var bytes: Int64 = 0, files = 0, partial = false
        var parts: [Part] = []

        for root in existing {
            if t.breakdown, let children = try? fm.contentsOfDirectory(atPath: root) {
                // Mede filho a filho para saber quais subpastas pesam mais.
                if !fm.isReadableFile(atPath: root) { partial = true }
                for name in children {
                    let child = root + "/" + name
                    if excluded.contains(child) { continue }
                    let r = size(of: child, excluding: excluded)
                    bytes += r.bytes; files += r.files; partial = partial || r.partial
                    if r.bytes > 0 { parts.append(Part(path: child, bytes: r.bytes)) }
                }
            } else {
                let r = size(of: root, excluding: excluded)
                bytes += r.bytes; files += r.files; partial = partial || r.partial
                if t.breakdown, !fm.isReadableFile(atPath: root) { partial = true }
                if t.paths.count > 1, r.bytes > 0 { parts.append(Part(path: root, bytes: r.bytes)) }
            }
        }
        parts.sort { $0.bytes > $1.bytes }
        return Measured(target: t, bytes: bytes, files: files, partial: partial,
                        parts: Array(parts.prefix(8)), existing: existing)
    }

    /// Nomes dos snapshots locais do Time Machine no disco do sistema.
    static func localSnapshots() -> [String] {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/tmutil")
        p.arguments = ["listlocalsnapshots", "/"]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = Pipe()
        guard (try? p.run()) != nil else { return [] }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
            .split(separator: "\n")
            .map(String.init)
            .filter { $0.hasPrefix("com.apple.") }
    }

    /// Capacidade e espaço livre do disco de inicialização.
    static func disk() -> (total: Int64, free: Int64)? {
        let url = URL(fileURLWithPath: "/")
        guard let v = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey,
                                                        .volumeAvailableCapacityForImportantUsageKey]),
              let total = v.volumeTotalCapacity, let free = v.volumeAvailableCapacityForImportantUsage
        else { return nil }
        return (Int64(total), free)
    }
}
