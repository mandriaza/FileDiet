import XCTest
@testable import FileDiet

/// Atualizador, Limpeza e Mapa de disco. Só leem pastas temporárias criadas aqui; nada é apagado nem movido.
final class MoreTests: XCTestCase {
    var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("filediet-test2-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    func write(_ name: String, _ bytes: Int) throws {
        let url = dir.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 9, count: bytes).write(to: url)
    }

    // MARK: Atualizador

    func testVersionParsingAndOrder() {
        XCTAssertEqual(UpdaterVersion("v0.12.3")?.description, "0.12.3")
        XCTAssertEqual(UpdaterVersion("1.2"), UpdaterVersion("1.2.0"))
        XCTAssertTrue(UpdaterVersion("0.12.10")! > UpdaterVersion("0.12.9")!)
        XCTAssertTrue(UpdaterVersion("1.0.0")! > UpdaterVersion("0.99.99")!)
        XCTAssertNil(UpdaterVersion(""))
        XCTAssertNil(UpdaterVersion("abc"))
        XCTAssertNil(UpdaterVersion("1.2.x"))
        XCTAssertNil(UpdaterVersion("1.2.3.4.5"))
        XCTAssertNil(UpdaterVersion("1..2"))
    }

    func testChecksumParsing() {
        let hex = String(repeating: "ab", count: 32)
        XCTAssertEqual(UpdaterVerifier.parseChecksum(hex), hex)
        XCTAssertEqual(UpdaterVerifier.parseChecksum("\(hex.uppercased())  FileDiet-1.0.0.zip\n"), hex)
        XCTAssertNil(UpdaterVerifier.parseChecksum(String(repeating: "ab", count: 31)))
        XCTAssertNil(UpdaterVerifier.parseChecksum(String(repeating: "zz", count: 32)))
        XCTAssertNil(UpdaterVerifier.parseChecksum(""))
    }

    func testAdHocRequirement() {
        XCTAssertTrue(UpdaterVerifier.isAdHoc("cdhash H\"abc\""))
        XCTAssertFalse(UpdaterVerifier.isAdHoc("identifier \"br.local.filediet\" and certificate leaf = H\"abc\""))
    }

    // MARK: Limpeza

    func testCleanupFilter() {
        let old = Date(timeIntervalSinceNow: -40 * 86400)
        let recent = Date(timeIntervalSinceNow: -2 * 86400)
        let age = CleanupFilter(minAgeDays: 30)
        XCTAssertTrue(age.accepts(name: "a.txt", modified: old))
        XCTAssertFalse(age.accepts(name: "a.txt", modified: recent))
        XCTAssertFalse(age.accepts(name: "a.txt", modified: nil))
        let only = CleanupFilter(onlyExtensions: ["dmg"])
        XCTAssertTrue(only.accepts(name: "x.DMG", modified: recent))
        XCTAssertFalse(only.accepts(name: "x.zip", modified: recent))
        let excl = CleanupFilter(excludeExtensions: ["log"])
        XCTAssertFalse(excl.accepts(name: "x.log", modified: recent))
        XCTAssertTrue(excl.accepts(name: "x.txt", modified: recent))
    }

    func testCleanupMeasureSortsAndExcludes() throws {
        try write("cache/grande.bin", 300_000)
        try write("cache/pequeno.bin", 10_000)
        try write("cache/ignorada/x.bin", 500_000)
        let t = CleanupTarget(id: "teste", name: "Teste", detail: "", symbol: "trash", safety: .safe,
                              paths: [dir.appendingPathComponent("cache").path],
                              excluding: [dir.appendingPathComponent("cache/ignorada").path])
        let c = CleanupScanner.measure(t)
        XCTAssertEqual(c.items.map(\.name), ["grande.bin", "pequeno.bin"])   // do maior para o menor, sem a excluída
        XCTAssertGreaterThanOrEqual(c.bytes, 310_000)
        XCTAssertLessThan(c.bytes, 500_000)
        XCTAssertFalse(c.partial)
    }

    func testCleanupMeasureMissingFolder() {
        let t = CleanupTarget(id: "nada", name: "Nada", detail: "", symbol: "trash", safety: .safe,
                              paths: [dir.appendingPathComponent("nao-existe").path])
        let c = CleanupScanner.measure(t)
        XCTAssertTrue(c.existing.isEmpty)
        XCTAssertTrue(c.items.isEmpty)
    }

    // MARK: Mapa de disco

    func testDiskMapTree() throws {
        try write("a/grande.bin", 3_000_000)
        try write("a/b/media.bin", 1_500_000)
        try write("c/pequeno.txt", 100)
        let root = try XCTUnwrap(DiskMapScanner.scan(rootPath: dir.path, progress: DiskMapScanProgress()))
        XCTAssertEqual(root.fileCount, 3)
        XCTAssertGreaterThanOrEqual(root.size, 4_500_000)
        let sizes = root.children.map(\.size)
        XCTAssertEqual(sizes, sizes.sorted(by: >))                         // filhos do maior para o menor
        XCTAssertEqual(root.children.first?.name, "a")
        let found = try XCTUnwrap(root.find(path: dir.path + "/a/b/media.bin"))
        XCTAssertEqual(found.name, "media.bin")
        XCTAssertTrue(found.isDescendant(of: root))
        XCTAssertEqual(found.path, dir.path + "/a/b/media.bin")
    }

    func testDiskMapGroupsSmallFiles() throws {
        for i in 0..<(DiskMapScanner.smallKeptPerFolder + 10) { try write("muitos/f\(i).txt", 10) }
        let root = try XCTUnwrap(DiskMapScanner.scan(rootPath: dir.path, progress: DiskMapScanProgress()))
        let folder = try XCTUnwrap(root.children.first { $0.name == "muitos" })
        XCTAssertEqual(folder.fileCount, DiskMapScanner.smallKeptPerFolder + 10)
        XCTAssertTrue(folder.children.contains { $0.kind == .group })
        XCTAssertLessThanOrEqual(folder.children.count, DiskMapScanner.smallKeptPerFolder + 1)
    }

    func testDiskMapCancel() throws {
        // O cancelamento é conferido a cada 512 itens: precisa de mais que isso para valer.
        for i in 0..<700 { try write("f\(i).txt", 10) }
        let p = DiskMapScanProgress(); p.cancel()
        XCTAssertNil(DiskMapScanner.scan(rootPath: dir.path, progress: p))
    }
}

final class AlertTests: XCTestCase {
    func testDownloadsAlertFiresOnlyAboveLimitAndRespectsCooldown() {
        let s = AlertSettings(enabled: true, lowSpaceGB: 15, lowSpacePercent: 10, trashGB: 2, downloadsGB: 10)
        let now = Date()
        var i = AlertInputs(free: nil, total: nil, trashBytes: nil, downloadsBytes: 11_000_000_000, pressureHighSince: nil)
        XCTAssertEqual(AlertEvaluator.evaluate(i, settings: s, lastFired: [:], now: now).map(\.kind), [.bigDownloads])
        XCTAssertTrue(AlertEvaluator.evaluate(i, settings: s, lastFired: [.bigDownloads: now.addingTimeInterval(-3600)], now: now).isEmpty)
        i.downloadsBytes = 9_000_000_000
        XCTAssertTrue(AlertEvaluator.evaluate(i, settings: s, lastFired: [:], now: now).isEmpty)
        var off = s; off.enabled = false
        i.downloadsBytes = 50_000_000_000
        XCTAssertTrue(AlertEvaluator.evaluate(i, settings: off, lastFired: [:], now: now).isEmpty)
    }
}
