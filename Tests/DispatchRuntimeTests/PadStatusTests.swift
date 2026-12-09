import DispatchCore
import DispatchRuntime
import DispatchTestSupport
import XCTest

final class PadStatusTests: XCTestCase {
    func testHeartbeatPublishesWhatThePadReports() async throws {
        let pad = FakePadDevice()
        pad.setStatus(PadStatus(batteryPercentage: 15, isCharging: true))
        let runtime = try Self.runtime(pad: pad)
        await runtime.start()
        let connected = await runtime.currentSnapshot()
        XCTAssertNil(connected.padStatus, "Nothing is known before the first health check")

        try await waitUntil {
            await runtime.currentSnapshot().padStatus == PadStatus(batteryPercentage: 15, isCharging: true)
        }

        pad.setStatus(PadStatus(batteryPercentage: 16, isCharging: false))
        try await waitUntil {
            await runtime.currentSnapshot().padStatus == PadStatus(batteryPercentage: 16, isCharging: false)
        }
        let snapshot = await runtime.currentSnapshot()
        XCTAssertEqual(snapshot.phase, .operational)
        await runtime.stop()
    }

    func testStatusIsClearedWhenThePadIsLostAndAfterStop() async throws {
        let pad = FakePadDevice()
        pad.setStatus(PadStatus(batteryPercentage: 80, isCharging: false))
        let runtime = try Self.runtime(pad: pad)
        await runtime.start()
        try await waitUntil { await runtime.currentSnapshot().padStatus != nil }

        pad.setConnectionError(.connectionFailed)
        pad.setHealthCheckError(.healthCheckFailed)
        try await waitUntil { await runtime.currentSnapshot().phase == .degraded }
        let lost = await runtime.currentSnapshot()
        XCTAssertNil(lost.padStatus)

        pad.setHealthCheckError(nil)
        pad.setConnectionError(nil)
        try await waitUntil { await runtime.currentSnapshot().padStatus != nil }

        await runtime.stop()
        let stopped = await runtime.currentSnapshot()
        XCTAssertEqual(stopped.phase, .disabled)
        XCTAssertNil(stopped.padStatus)
    }

    private static func runtime(pad: FakePadDevice) throws -> DispatchRuntime {
        try DispatchRuntime(
            pad: pad,
            registrations: [],
            configurationLoader: StaticConfigurationLoader(DispatchConfiguration(bindings: [])),
            reconnectPolicy: ReconnectPolicy(initialDelay: .milliseconds(10), maximumDelay: .milliseconds(20)),
            heartbeatInterval: .milliseconds(10)
        )
    }

    private func waitUntil(
        timeout: Duration = .seconds(1),
        condition: @escaping @Sendable () async -> Bool
    ) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        while !(await condition()) {
            guard clock.now < deadline else {
                XCTFail("Condition was not met before timeout")
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
    }
}
