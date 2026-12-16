import Foundation
import Testing
import RoadieCore
@testable import RoadieDaemon

@Suite
struct PerformanceLogServiceTests {
    @Test func measuresWaitingSeparatelyWithoutLeakingArguments() throws {
        let path = tempPath("command-latency")
        defer { try? FileManager.default.removeItem(atPath: path) }
        let log = EventLog(path: path)
        let service = PerformanceLogService(eventLog: log)
        service.recordCommand(["config", "reload", "secret"], waitNs: 123_000, executionNs: 4_567_000)
        let row = try #require(service.summary().rows.first)
        #expect(row.eventType == "command.config_reload")
        #expect(row.maxWaitMs == 0.123)
        #expect(row.maxExecutionMs == 4.567)
        #expect(!log.tail().joined().contains("secret"))
    }

    @Test
    func summarizesInteractionEventsFromEventLogOnly() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("roadie-performance-\(UUID().uuidString).jsonl")
        defer { try? FileManager.default.removeItem(at: url) }
        let log = EventLog(path: url.path)
        log.append(RoadieEvent(type: "stage.changed"))
        log.append(RoadieEvent(type: "stage.changed"))
        log.append(RoadieEvent(type: "config.reloaded"))

        let service = PerformanceLogService(eventLog: log)
        let summary = service.summary(limit: 20)
        let recent = service.recent(limit: 5)

        #expect(summary.sampleCount == 2)
        #expect(summary.rows.first?.eventType == "stage.changed")
        #expect(summary.rows.first?.count == 2)
        #expect(recent.map(\.type) == ["stage.changed", "stage.changed"])
    }
}
