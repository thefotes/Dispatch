@testable import DispatchApp
import DispatchCreatorMicro
import XCTest

private actor FakeInputMonitoringRequester: InputMonitoringPermissionRequesting {
    private(set) var checkResult: InputMonitoringPermission
    var requestResult: InputMonitoringPermission
    private(set) var checkCount = 0
    private(set) var requestCount = 0

    init(checkResult: InputMonitoringPermission, requestResult: InputMonitoringPermission) {
        self.checkResult = checkResult
        self.requestResult = requestResult
    }

    func grantInSystemSettings() {
        checkResult = .granted
    }

    func check() async -> InputMonitoringPermission {
        checkCount += 1
        return checkResult
    }

    func request() async -> InputMonitoringPermission {
        requestCount += 1
        return requestResult
    }
}

@MainActor
final class InputMonitoringPermissionTests: XCTestCase {
    func testRequestPromptsOnlyWhenDenied() async {
        let requester = FakeInputMonitoringRequester(checkResult: .denied, requestResult: .granted)
        var opened: [URL] = []
        let model = AppModel(inputMonitoringRequester: requester, openURL: { opened.append($0) })

        await model.requestInputMonitoringPermission()

        XCTAssertEqual(model.inputMonitoringPermission, .granted)
        XCTAssertEqual(opened, [], "A granted request needs no settings")
        let counts = await (requester.checkCount, requester.requestCount)
        XCTAssertEqual(counts.0, 1)
        XCTAssertEqual(counts.1, 1)
    }

    /// A request the app has never made shows the system prompt, so the
    /// settings must not open on top of it.
    func testFirstRequestLeavesThePromptToMacOS() async {
        let requester = FakeInputMonitoringRequester(checkResult: .undetermined, requestResult: .denied)
        var opened: [URL] = []
        let model = AppModel(inputMonitoringRequester: requester, openURL: { opened.append($0) })

        await model.requestInputMonitoringPermission()

        XCTAssertEqual(model.inputMonitoringPermission, .denied)
        XCTAssertEqual(opened, [])
        let requestCount = await requester.requestCount
        XCTAssertEqual(requestCount, 1)
    }

    func testRequestSkipsPromptWhenAlreadyGranted() async {
        let requester = FakeInputMonitoringRequester(checkResult: .granted, requestResult: .granted)
        let model = AppModel(inputMonitoringRequester: requester)

        await model.requestInputMonitoringPermission()

        XCTAssertEqual(model.inputMonitoringPermission, .granted)
        let counts = await (requester.checkCount, requester.requestCount)
        XCTAssertEqual(counts.0, 1)
        XCTAssertEqual(counts.1, 0)
    }

    func testDeniedRequestKeepsPermissionDeniedAndOpensSettings() async {
        let requester = FakeInputMonitoringRequester(checkResult: .denied, requestResult: .denied)
        var opened: [URL] = []
        let model = AppModel(inputMonitoringRequester: requester, openURL: { opened.append($0) })

        await model.requestInputMonitoringPermission()

        XCTAssertEqual(model.inputMonitoringPermission, .denied)
        XCTAssertEqual(opened.map(\.absoluteString), [
            "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent"
        ])
        let counts = await (requester.checkCount, requester.requestCount)
        XCTAssertEqual(counts.0, 1)
        XCTAssertEqual(counts.1, 1)
    }

    func testRefreshPicksUpGrantMadeOutsideTheApp() async {
        let requester = FakeInputMonitoringRequester(checkResult: .denied, requestResult: .denied)
        let model = AppModel(inputMonitoringRequester: requester)
        await model.refreshInputMonitoringPermission()
        XCTAssertEqual(model.inputMonitoringPermission, .denied)

        await requester.grantInSystemSettings()
        await model.refreshInputMonitoringPermission()

        XCTAssertEqual(model.inputMonitoringPermission, .granted)
        let requestCount = await requester.requestCount
        XCTAssertEqual(requestCount, 0)
    }
}
