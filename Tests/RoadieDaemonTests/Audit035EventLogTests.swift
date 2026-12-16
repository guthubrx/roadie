import Foundation
import Testing
import RoadieCore
import RoadieDaemon

struct Audit035EventLogTests {
    @Test func privateTitlesAndSafeExportAcrossRotation() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("events")
        let log = EventLog(path: file.path, asyncBatching: false)
        try """
        {"type":"application.launched","timestamp":"2026-01-01T00:00:00Z","details":{"title":"privé","path":"local"}}

        """.write(to: file, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)
        try log.protectExistingFiles()
        let export = try #require(log.redactedTail(limit: 1).first)
        #expect(export.contains("application.launched"))
        #expect(!export.contains("privé") && !export.contains("local"))
        log.rotateIfNeeded(maxBytes: 1)
        log.append(RoadieEvent(type: "window.focus", details: ["title": "privé", "windowTitle": "privé",
            "titles": "privé", "title_regex": "privé", "message": "privé"]))
        log.append(RoadieEventEnvelope(id: "test", type: "rule.matched", cause: .rule,
            payload: ["title": .string("privé"), "items": .array([.object(["window_title": .string("privé"), "message": .string("privé")])])]))
        log.append(RoadieEvent(type: "zone.go", details: ["message": "zone: privé", "changed": "true"]))
        let lines = log.tail(limit: 3)
        #expect(lines.count == 3)
        #expect(!lines.joined().contains("privé"))
        #expect(lines.last?.contains("changed") == true)
        for path in [file.path, file.path + ".1"] {
            let permissions = try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? NSNumber
            #expect(permissions?.intValue == 0o600)
        }
    }

    @Test func unsafeLogDoesNotPreventProtectionOfBackups() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let manager = FileManager.default
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: directory) }
        let file = directory.appendingPathComponent("events")
        let backup = directory.appendingPathComponent("events.1")
        let other = directory.appendingPathComponent("other")
        for entry in [backup, other] {
            try "original".write(to: entry, atomically: true, encoding: .utf8)
            try manager.setAttributes([.posixPermissions: 0o644], ofItemAtPath: entry.path)
        }
        try manager.createSymbolicLink(at: file, withDestinationURL: other)
        let log = EventLog(path: file.path, asyncBatching: false)
        #expect(throws: (any Error).self) { try log.protectExistingFiles() }
        log.append(RoadieEvent(type: "zone.go", details: ["message": "privé"]))
        #expect(try String(contentsOf: other, encoding: .utf8) == "original")
        #expect(try manager.attributesOfItem(atPath: other.path)[.posixPermissions] as? Int == 0o644)
        #expect(try manager.attributesOfItem(atPath: backup.path)[.posixPermissions] as? Int == 0o600)
    }

    @Test
    func tailPreservesLongLinesAndTrailingNewlineVariants() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let lines = [String(repeating: "é", count: 90_000), "second", "third"]
        for suffix in ["", "\n"] {
            try (lines.joined(separator: "\n") + suffix).write(to: url, atomically: true, encoding: .utf8)
            let log = EventLog(path: url.path)
            #expect(log.tail(limit: 2) == Array(lines.suffix(2)))
            #expect(log.tail(limit: 10) == lines)
        }
    }

    @Test
    func measureLargeTail() throws {
        guard ProcessInfo.processInfo.environment["ROADIE_AUDIT_BENCHMARK"] == "1" else { return }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        for bytes in [2_621_440, 10_485_760] {
            let line = String(repeating: "a", count: 127) + "\n"
            try String(repeating: line, count: bytes / 128).write(to: url, atomically: true, encoding: .utf8)
            let log = EventLog(path: url.path)
            _ = log.tail(limit: Int.max)
            var measurements: [Double] = []
            for _ in 0..<3 {
                let start = ContinuousClock.now
                #expect(log.tail(limit: Int.max).count == bytes / 128)
                let elapsed = start.duration(to: .now).components
                measurements.append(Double(elapsed.seconds) * 1000 + Double(elapsed.attoseconds) / 1e15)
            }
            print("AUDIT035_TAIL bytes=\(bytes) milliseconds=\(measurements)")
        }
    }
}
