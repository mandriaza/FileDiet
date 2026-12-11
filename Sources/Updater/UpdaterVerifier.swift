import CryptoKit
import Foundation
import Security

// Download do pacote e todas as verificações feitas antes de instalar.

enum UpdaterDownloader {
    /// Tamanho máximo aceito para o pacote do app.
    static let maxZipBytes: Int64 = 300 * 1024 * 1024

    private static func request(_ url: URL) throws -> URLRequest {
        guard url.absoluteString.hasPrefix(UpdaterChecker.downloadPrefix) else {
            throw UpdaterError.message("Endereço de download inesperado: \(url.absoluteString)")
        }
        var req = URLRequest(url: url)
        req.setValue(UpdaterChecker.userAgent, forHTTPHeaderField: "User-Agent")
        return req
    }

    /// Baixa um arquivo pequeno de texto (o .sha256).
    static func fetchText(_ url: URL) async throws -> String {
        let (data, resp) = try await UpdaterChecker.session.data(for: request(url))
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else {
            throw UpdaterError.message("Não foi possível baixar o arquivo de verificação (SHA-256).")
        }
        guard data.count <= 4096 else { throw UpdaterError.message("O arquivo de verificação (SHA-256) é inválido.") }
        return String(decoding: data, as: UTF8.self)
    }

    /// Baixa `url` para `dest`, informando o progresso (0…1), e devolve o SHA-256 (hex) do que foi gravado.
    static func download(_ url: URL, to dest: URL, expectedSize: Int,
                         progress: @escaping @Sendable (Double) -> Void) async throws -> String {
        let (bytes, resp) = try await UpdaterChecker.session.bytes(for: request(url))
        guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else {
            throw UpdaterError.message("O download falhou (código \((resp as? HTTPURLResponse)?.statusCode ?? 0)).")
        }
        let total = http.expectedContentLength > 0 ? http.expectedContentLength : Int64(expectedSize)
        guard total <= maxZipBytes else { throw UpdaterError.message("O pacote da atualização é grande demais.") }

        guard FileManager.default.createFile(atPath: dest.path, contents: nil) else {
            throw UpdaterError.message("Não foi possível gravar o download em \(dest.path).")
        }
        let handle = try FileHandle(forWritingTo: dest)
        defer { try? handle.close() }

        var hasher = SHA256()
        var buffer: [UInt8] = []
        let chunk = 256 * 1024
        buffer.reserveCapacity(chunk)
        var written: Int64 = 0
        var lastReported = -1.0

        func flush() throws {
            guard !buffer.isEmpty else { return }
            let data = Data(buffer)
            hasher.update(data: data)
            try handle.write(contentsOf: data)
            written += Int64(buffer.count)
            buffer.removeAll(keepingCapacity: true)
            if written > maxZipBytes { throw UpdaterError.message("O pacote da atualização é grande demais.") }
            if total > 0 {
                let p = min(1, Double(written) / Double(total))
                if p - lastReported >= 0.01 { lastReported = p; progress(p) }
            }
        }

        for try await b in bytes {
            buffer.append(b)
            if buffer.count >= chunk {
                try Task.checkCancellation()
                try flush()
            }
        }
        try flush()
        progress(1)
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

enum UpdaterVerifier {
    static let bundleID = "br.local.filediet"
    static let appName = "FileDiet.app"

    /// Lê o conteúdo de um .sha256: 64 caracteres hexadecimais, opcionalmente seguidos do nome do arquivo.
    static func parseChecksum(_ text: String) -> String? {
        guard let first = text.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\n" || $0 == "\r" }).first
        else { return nil }
        let hex = first.lowercased()
        guard hex.count == 64, hex.allSatisfy({ $0.isHexDigit && $0.isASCII }) else { return nil }
        return hex
    }

    /// Pasta temporária própria (só do usuário) para um processo de atualização.
    static func makeWorkDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("FileDiet-Updater-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        return dir
    }

    // MARK: Requisito designado (identidade da assinatura)

    private static func requirementString(of code: SecStaticCode) throws -> String {
        var req: SecRequirement?
        var status = SecCodeCopyDesignatedRequirement(code, SecCSFlags(), &req)
        guard status == errSecSuccess, let req else {
            throw UpdaterError.message("Não foi possível ler a assinatura (erro \(status)).")
        }
        var text: CFString?
        status = SecRequirementCopyString(req, SecCSFlags(), &text)
        guard status == errSecSuccess, let text else {
            throw UpdaterError.message("Não foi possível ler a assinatura (erro \(status)).")
        }
        return text as String
    }

    /// Requisito designado de um app no disco.
    static func designatedRequirement(ofAppAt path: String) throws -> String {
        var code: SecStaticCode?
        let status = SecStaticCodeCreateWithPath(URL(fileURLWithPath: path) as CFURL, SecCSFlags(), &code)
        guard status == errSecSuccess, let code else {
            throw UpdaterError.message("O app em \(path) não tem assinatura válida (erro \(status)).")
        }
        return try requirementString(of: code)
    }

    /// Requisito designado do app em execução.
    static func runningRequirement() throws -> String {
        var me: SecCode?
        var status = SecCodeCopySelf(SecCSFlags(), &me)
        var staticCode: SecStaticCode?
        if status == errSecSuccess, let me { status = SecCodeCopyStaticCode(me, SecCSFlags(), &staticCode) }
        guard status == errSecSuccess, let staticCode else {
            throw UpdaterError.message("Não foi possível ler a assinatura do FileDiet em execução (erro \(status)).")
        }
        return try requirementString(of: staticCode)
    }

    /// Cópias assinadas sem certificado (ad-hoc) têm como requisito o hash do próprio código, que muda a
    /// cada compilação: nelas não há identidade para comparar, só se confere a integridade do pacote.
    static func isAdHoc(_ requirement: String) -> Bool {
        requirement.hasPrefix("cdhash") && !requirement.contains("certificate")
    }

    // MARK: Pacote

    /// App extraído e conferido: caminho e versão exatamente como está no Info.plist.
    struct Verified: Sendable {
        let path: String
        let shortVersion: String
        /// Requisito que o instalador confere na cópia nova e na instalada.
        let requirement: String
    }

    /// Extrai o .zip em `workDir/extraido` e confere tudo. Devolve o FileDiet.app verificado.
    /// Bloqueia: chame fora da main actor.
    static func extractAndVerify(zip: URL, workDir: URL, version: UpdaterVersion, requirement: String) throws -> Verified {
        let fm = FileManager.default
        let out = workDir.appendingPathComponent("extraido", isDirectory: true)
        if fm.fileExists(atPath: out.path) {
            throw UpdaterError.message("A pasta temporária já existia; tente de novo.")
        }
        try fm.createDirectory(at: out, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])

        let unzip = UpdaterShell.run("/usr/bin/ditto", ["-x", "-k", zip.path, out.path])
        guard unzip.status == 0 else {
            throw UpdaterError.message("Não foi possível extrair o pacote: \(unzip.output)")
        }

        // Exatamente um item: FileDiet.app, uma pasta de verdade (não um link).
        let items = try fm.contentsOfDirectory(atPath: out.path)
        guard items == [appName] else {
            throw UpdaterError.message("O pacote deveria conter só \(appName), mas contém: "
                + (items.isEmpty ? "nada" : items.sorted().joined(separator: ", ")) + ".")
        }
        let app = out.appendingPathComponent(appName).path
        let type = try fm.attributesOfItem(atPath: app)[.type] as? FileAttributeType
        guard type == .typeDirectory else { throw UpdaterError.message("\(appName) no pacote não é uma pasta de app.") }

        // Assinatura íntegra.
        let check = UpdaterShell.run("/usr/bin/codesign", ["--verify", "--deep", "--strict", app])
        guard check.status == 0 else {
            throw UpdaterError.message("A assinatura da versão nova é inválida: \(check.output)")
        }

        // Identificador e versão.
        let plistURL = URL(fileURLWithPath: app).appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: plistURL),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { throw UpdaterError.message("Não foi possível ler o Info.plist da versão nova.") }
        guard info["CFBundleIdentifier"] as? String == bundleID else {
            throw UpdaterError.message("A versão nova tem outro identificador (\(info["CFBundleIdentifier"] ?? "nenhum")).")
        }
        let shippedText = info["CFBundleShortVersionString"] as? String
        guard let shippedText, let shipped = UpdaterVersion(shippedText), shipped == version else {
            throw UpdaterError.message("O pacote traz a versão \(info["CFBundleShortVersionString"] ?? "?"), "
                + "mas a anunciada é \(version).")
        }

        let newReq = try designatedRequirement(ofAppAt: app)
        if isAdHoc(requirement) {
            // Cópia ad-hoc: sem certificado para comparar. Vale a integridade (codesign), o identificador,
            // a versão e o SHA-256 já conferidos; o instalador confere a cópia nova pelo próprio hash.
            UpdaterLog.write("cópia ad-hoc: identidade do certificado não comparada")
            return Verified(path: app, shortVersion: shippedText, requirement: newReq)
        }

        // Mesma identidade de assinatura do app em execução.
        guard newReq == requirement else {
            UpdaterLog.write("requisito diferente: esperado [\(requirement)], recebido [\(newReq)]")
            throw UpdaterError.message("A versão nova não foi assinada com o mesmo certificado do FileDiet "
                + "instalado. Por segurança, ela não será instalada.")
        }
        // Confirma também pela própria API: a versão nova satisfaz o requisito do app atual.
        var code: SecStaticCode?
        var req: SecRequirement?
        guard SecStaticCodeCreateWithPath(URL(fileURLWithPath: app) as CFURL, SecCSFlags(), &code) == errSecSuccess,
              SecRequirementCreateWithString(requirement as CFString, SecCSFlags(), &req) == errSecSuccess,
              let code, let req
        else { throw UpdaterError.message("Não foi possível conferir a assinatura da versão nova.") }
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSStrictValidate | kSecCSCheckNestedCode)
        let status = SecStaticCodeCheckValidity(code, flags, req)
        guard status == errSecSuccess else {
            throw UpdaterError.message("A versão nova não passou na verificação de assinatura (erro \(status)).")
        }
        return Verified(path: app, shortVersion: shippedText, requirement: requirement)
    }
}

/// Roda um programa e espera terminar. Bloqueia: chame fora da main actor.
enum UpdaterShell {
    static func run(_ tool: String, _ args: [String]) -> (status: Int32, output: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        do { try p.run() } catch { return (-1, error.localizedDescription) }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
    }
}
