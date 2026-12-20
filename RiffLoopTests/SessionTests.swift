import XCTest
@testable import RiffLoop

final class SessionTests: XCTestCase {
    func testHistoryAndTempo() {
        var p = Project(name: "Test")
        var history = SessionHistory()
        history.record(p, continuous: true, now: 1)
        p.speed = 125
        history.record(p, continuous: true, now: 1.1)
        p.speed = 150
        p.semitones = -2
        p.cents = 12
        XCTAssertEqual(p.pitch, -188)
        XCTAssertEqual(p.currentBPM, 180)
        let prior = history.undo(p)
        XCTAssertEqual(prior?.speed, 100)
        XCTAssertEqual(history.redo(prior!), p)
    }

    func testPermissionAndDiskBudget() {
        func budget(_ granted: Bool, _ bytes: Int64) throws -> Int {
            try RecordingPolicy.budget(project: Project(name: "Test"), clips: [:], armed: nil,
                                       cycles: 0, freeBytes: bytes, allowed: granted)
        }
        XCTAssertThrowsError(try budget(false, .max)) { XCTAssertEqual($0 as? RecordingPolicy.Failure, .permission) }
        XCTAssertThrowsError(try budget(true, 200)) { XCTAssertEqual($0 as? RecordingPolicy.Failure, .disk) }
        XCTAssertEqual(try budget(true, 500_000_000), 90 * 48_000)
    }

    func testRendererAndRecovery() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = ProjectStore(root: root)
        let id = UUID()
        var values = [Float](repeating: 0, count: 2 * 257)
        values[0] = 0.4
        let clips = [id: Clip(samples: values)]
        var p = Project(name: "Test", loopFrames: 257)
        p.tracks = [Track(clipID: id, name: "Pulse", color: 0, volume: 1, end: 257)]
        p.master = 1
        p.crossfadeMS = 0
        try store.save(p, clips: clips)
        let restored = try store.load(p.id)
        XCTAssertEqual(restored.0, p)
        let renderer = LoopRenderer(sampleRate: p.sampleRate)
        try renderer.update(restored.0, clips: restored.1)
        renderer.play()
        var left = [Float](repeating: 0, count: 257)
        var right = left
        for _ in 0..<1000 {
            renderer.render(left: &left, right: &right, frames: 257)
            XCTAssertGreaterThan(left[0], 0.1)
            XCTAssertEqual(left[1], 0)
        }
    }
}
