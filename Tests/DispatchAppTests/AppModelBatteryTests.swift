@testable import DispatchApp
import DispatchCore
import DispatchCreatorMicro
import DispatchProviders
import DispatchRuntime
import DispatchTestSupport
import Foundation
import XCTest

@MainActor
final class AppModelBatteryTests: XCTestCase {
    func testMenuShowsTheChargeThePadReports() async throws {
        let pad = FakePadDevice()
        pad.setStatus(PadStatus(batteryPercentage: 15, isCharging: true))
        let model = try Self.model(pad: pad)
        XCTAssertNil(model.batteryDescription)

        await model.start()
        defer { Task { await model.stop() } }
        try await waitUntil { model.batteryDescription != nil }
        XCTAssertEqual(model.batteryDescription, "Battery 15%, charging")
        XCTAssertEqual(model.batterySymbol, "battery.25percent")

        pad.setStatus(PadStatus(batteryPercentage: 40, isCharging: false))
        try await waitUntil { model.batteryDescription == "Battery 40%" }
        XCTAssertEqual(model.batteryDescription, "Battery 40%")
        XCTAssertEqual(model.batterySymbol, "battery.50percent")
    }

    func testMenuShowsNoBatteryWhenThePadReportsNoCharge() async throws {
        let pad = FakePadDevice()
        pad.setStatus(PadStatus(isCharging: true))
        let model = try Self.model(pad: pad)

        await model.start()
        defer { Task { await model.stop() } }
        try await waitUntil { model.snapshot.padStatus != nil }
        XCTAssertEqual(model.snapshot.padStatus, PadStatus(isCharging: true))
        XCTAssertNil(model.batteryDescription)
        XCTAssertNil(model.batterySymbol)
    }

    private static func model(pad: FakePadDevice) throws -> AppModel {
        let runtime = try DispatchRuntime(
            pad: pad,
            registrations: [],
            configurationLoader: StaticConfigurationLoader(DispatchConfiguration(bindings: [])),
            heartbeatInterval: .milliseconds(10)
        )
        return AppModel(
            inputMonitoringRequester: GrantedMonitoring(),
            herdr: HerdrAdapter(client: UnavailableHerdrClient(), encoder: HerdrProtocol22Codec()),
            runtime: runtime,
            herdrPollInterval: .seconds(10)
        )
    }

    private func waitUntil(_ condition: @escaping () async -> Bool) async throws {
        for _ in 0..<100 where !(await condition()) {
            try await Task.sleep(for: .milliseconds(20))
        }
    }
}

private struct HerdrUnavailable: Error {}

private actor UnavailableHerdrClient: HerdrConnecting {
    func request(_ body: [String: JSONValue]) async throws -> [String: JSONValue] {
        throw HerdrUnavailable()
    }
}

private actor GrantedMonitoring: InputMonitoringPermissionRequesting {
    func check() async -> InputMonitoringPermission { .granted }
    func request() async -> InputMonitoringPermission { .granted }
}
