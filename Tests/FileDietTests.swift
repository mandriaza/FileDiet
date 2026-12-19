import XCTest
@testable import FileDiet

/// Testes dos núcleos sem interface: só leem pastas temporárias criadas aqui; nada é apagado nem movido.
/// Caixa para juntar resultados vindos de closures `@Sendable`.
final class Box<T>: @unchecked Sendable {
    private let lock = NSLock(); private var v: T
    init(_ v: T) { self.v = v }
    func update(_ f: (inout T) -> Void) { lock.lock(); f(&v); lock.unlock() }
    var value: T { lock.lock(); defer { lock.unlock() }; return v }
}

final class FileDietTests: XCTestCase {
    var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("filediet-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    func write(_ name: String, _ bytes: Int, fill: UInt8 = 7) throws {
        let url = dir.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: fill, count: bytes).write(to: url)
    }

    // MARK: Proteção de caminhos (só confere o caminho, não toca em nada)

    func testProtectedPaths() {
        let home = NSHomeDirectory()
        for p in ["/", "/System/Library", "/usr/bin", "/Applications", home, home + "/Documents",
                  home + "/Library/Preferences", home + "/Library/Keychains/login.keychain-db", "relativo", "/tmp/../etc"] {
            XCTAssertTrue(FileOps.isProtected(p), "deveria proteger \(p)")
        }
        XCTAssertFalse(FileOps.isProtected(home + "/Documents/projeto/arquivo.txt"))
        XCTAssertFalse(FileOps.isProtected(home + "/Library/Caches/com.exemplo.app"))
    }

    // MARK: Duplicados

    func testVersionKey() {
        XCTAssertEqual(DuplicatesScanner.versionKey("Video(3).mov"), "video.mov")
        XCTAssertEqual(DuplicatesScanner.versionKey("Video (3).mov"), "video.mov")
        XCTAssertEqual(DuplicatesScanner.versionKey("Video copy.mov"), "video.mov")
        XCTAssertEqual(DuplicatesScanner.versionKey("Video cópia 2.mov"), "video.mov")
        XCTAssertNotEqual(DuplicatesScanner.versionKey("Aula 1.mov"), DuplicatesScanner.versionKey("Aula 2.mov"))
    }

    func testIdenticalFilesAreGrouped() throws {
        try write("a/um.bin", 200_000, fill: 1)
        try write("b/dois.bin", 200_000, fill: 1)   // idêntico ao primeiro
        try write("c/tres.bin", 200_000, fill: 2)   // mesmo tamanho, conteúdo diferente
        try write("d/pequeno.bin", 10, fill: 1)     // abaixo do mínimo
        let groups = Box<[[DupFile]]>([])
        DuplicatesScanner.runFiles(roots: [dir], minSize: 100_000, flag: DupCancelFlag()) { e in
            if case let .group(f) = e { groups.update { $0.append(f) } }
        }
        XCTAssertEqual(groups.value.count, 1)
        XCTAssertEqual(Set(groups.value.first?.map(\.name) ?? []), ["um.bin", "dois.bin"])
    }

    func testCancelledScanReportsCancelled() throws {
        try write("a.bin", 200_000); try write("b.bin", 200_000)
        let flag = DupCancelFlag(); flag.cancel()
        let cancelled = Box(false)
        DuplicatesScanner.runFiles(roots: [dir], minSize: 1000, flag: flag) { e in
            if case let .finished(_, _, _, c, _) = e { cancelled.update { $0 = c } }
        }
        XCTAssertTrue(cancelled.value)
    }

    func testGroupKeepsOldestAndReclaimsRest() {
        func f(_ n: String, _ d: TimeInterval) -> DupFile {
            DupFile(path: "/x/\(n)", name: n, size: 100, allocated: 4096, modified: Date(timeIntervalSince1970: d))
        }
        let g = DupGroup(id: 1, files: [f("novo", 200), f("velho", 100), f("meio", 150)], photos: false)
        XCTAssertEqual(g.keeper.name, "velho")
        XCTAssertEqual(g.reclaimable, 8192)
    }

    // MARK: Grandes e antigos

    func testClassify() {
        XCTAssertEqual(LargeFilesKind.classify(extension: "MOV"), .video)
        XCTAssertEqual(LargeFilesKind.classify(extension: "dmg"), .installer)
        XCTAssertEqual(LargeFilesKind.classify(extension: "zip"), .archive)
        XCTAssertEqual(LargeFilesKind.classify(extension: "mp3"), .audio)
        XCTAssertEqual(LargeFilesKind.classify(extension: "pdf"), .document)
        XCTAssertEqual(LargeFilesKind.classify(extension: "bin"), .other)
        XCTAssertEqual(LargeFilesKind.classify(extension: ""), .other)
    }

    func testLargeFilesFindsOnlyBigOnes() throws {
        try write("grande.mov", 3_000_000)
        try write("pequeno.txt", 100)
        var found: [String] = []
        LargeFilesScanner.run(.init(root: dir, minSize: 1_000_000, includeLibrary: false, includeHiddenAndDev: false)) { e in
            if case let .progress(_, _, items) = e { found.append(contentsOf: items.map(\.name)) }
        }
        XCTAssertEqual(Set(found), ["grande.mov"])
    }

    func testLargeFilesSkipsDevFoldersByDefault() throws {
        try write("node_modules/pesado.bin", 3_000_000)
        var found: [String] = []
        LargeFilesScanner.run(.init(root: dir, minSize: 1_000_000, includeLibrary: false, includeHiddenAndDev: false)) { e in
            if case let .progress(_, _, items) = e { found.append(contentsOf: items.map(\.name)) }
        }
        XCTAssertTrue(found.isEmpty)
    }
}
