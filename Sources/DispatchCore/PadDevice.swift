/// The single runtime-facing substitution boundary for a physical control surface.
/// Device implementations translate their wire protocols before yielding events.
public protocol PadDevice: Sendable {
    /// Returns a new, independent subscription to the pad's events. Callers
    /// subscribe once per connection. Ending a subscription, including by
    /// cancelling the task that iterates it, must not affect later ones.
    /// Never hand every caller one stored `AsyncStream`: see `EventBroadcast`.
    func events() -> AsyncStream<DispatchEvent>

    func connect() async throws
    func disconnect() async
    /// Performs a side-effect-free round trip to verify that the device is
    /// responsive, and returns what the device reported about itself.
    func checkHealth() async throws -> PadStatus
    func apply(_ presentation: PadPresentation) async throws
}

/// What a pad reports about itself when its health is checked. Every field
/// is optional, because a device may not report it or may report a value
/// that cannot be read.
public struct PadStatus: Equatable, Sendable {
    /// The battery's charge as a percentage, 0 through 100.
    public let batteryPercentage: Int?
    public let isCharging: Bool?

    public init(batteryPercentage: Int? = nil, isCharging: Bool? = nil) {
        self.batteryPercentage = batteryPercentage.map { min(max($0, 0), 100) }
        self.isCharging = isCharging
    }

    public static let unknown = PadStatus()
}
