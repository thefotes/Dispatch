import DispatchCore
import DispatchCreatorMicro
import Foundation
import XCTest

final class DriverStatusTests: XCTestCase {
    /// The result a Creator Micro 2 (firmware 0.6.2) returned on USB on
    /// 2026-12-09; see docs/protocol/creator-micro-2.md.
    private static let observedUSBStatus = """
        {"battery":15,"is_charging":true,"layer_index":1,"profile_index":0,"version":"0.6.2"}
        """

    /// The result the same pad returned on USB on 2026-12-10 after updating
    /// to firmware 0.7.0, which added `name`.
    private static let observedFirmware070Status = """
        {"battery":73,"is_charging":true,"layer_index":1,"name":"Creator Micro 2",\
        "profile_index":0,"version":"0.7.0"}
        """

    func testHealthCheckReportsTheBatteryThePadAnswersWith() async throws {
        let transport = StatusAnsweringTransport(result: Self.observedUSBStatus)
        let driver = CreatorMicroDriver(transport: transport, identity: DeviceIdentity(rawValue: "pad"))
        try await driver.connect()

        let status = try await driver.checkHealth()

        XCTAssertEqual(status, PadStatus(batteryPercentage: 15, isCharging: true))
        let methods = await transport.requestedMethods()
        XCTAssertEqual(methods, ["device.status"])
        await driver.disconnect()
    }

    func testHealthCheckReadsTheFirmware070Status() async throws {
        let transport = StatusAnsweringTransport(result: Self.observedFirmware070Status)
        let driver = CreatorMicroDriver(transport: transport, identity: DeviceIdentity(rawValue: "pad"))
        try await driver.connect()

        let status = try await driver.checkHealth()

        XCTAssertEqual(status, PadStatus(batteryPercentage: 73, isCharging: true))
        await driver.disconnect()
    }

    func testStatusWithoutBatteryFieldsIsUnknown() throws {
        let result = try JSONDecoder().decode(JSONValue.self, from: Data(#"{"layer_index":1}"#.utf8))
        XCTAssertEqual(CreatorMicroDriver.padStatus(from: result), .unknown)
        XCTAssertEqual(CreatorMicroDriver.padStatus(from: nil), .unknown)
        XCTAssertEqual(CreatorMicroDriver.padStatus(from: .string("ok")), .unknown)
    }

    func testStatusFieldsOfUnexpectedTypesAreUnknown() throws {
        let result = try JSONDecoder().decode(
            JSONValue.self,
            from: Data(#"{"battery":"15","is_charging":1}"#.utf8)
        )
        XCTAssertEqual(CreatorMicroDriver.padStatus(from: result), .unknown)
    }

    func testBatteryOutsideAPercentageIsClamped() {
        XCTAssertEqual(
            CreatorMicroDriver.padStatus(from: .object(["battery": .integer(140)])).batteryPercentage,
            100
        )
        XCTAssertEqual(
            CreatorMicroDriver.padStatus(from: .object(["battery": .number(-3)])).batteryPercentage,
            0
        )
        XCTAssertEqual(
            CreatorMicroDriver.padStatus(from: .object(["battery": .number(1e20)])).batteryPercentage,
            100
        )
    }
}

/// Answers every request with one fixed result and records the methods asked for.
private actor StatusAnsweringTransport: CreatorMicroReportTransport {
    private let result: String
    private let stream: AsyncStream<[UInt8]>
    private let continuation: AsyncStream<[UInt8]>.Continuation
    private var assembler = JSONMessageAssembler()
    private var methods: [String] = []

    init(result: String) {
        self.result = result
        (stream, continuation) = AsyncStream.makeStream()
    }

    func connect() async throws {}
    func disconnect() async {}
    func incomingReports() async -> AsyncStream<[UInt8]> { stream }

    func send(report: [UInt8]) async throws {
        let payload = try CreatorMicroHIDReport(bytes: report).payload
        for message in try assembler.append(payload) {
            guard case let .object(request) = try JSONDecoder().decode(JSONValue.self, from: message),
                  case let .integer(id)? = request["id"],
                  case let .string(method)? = request["m"] else { continue }
            methods.append(method)
            for report in try CreatorMicroHIDReport.fragment(Data("{\"id\":\(id),\"r\":\(result)}".utf8)) {
                continuation.yield(report.bytes)
            }
        }
    }

    func requestedMethods() -> [String] { methods }
}
