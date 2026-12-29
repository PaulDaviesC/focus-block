import Darwin
import Foundation

/// Time sources used by the session timer. Tests inject a fake clock.
public protocol Clock: AnyObject, Sendable {
    /// Seconds from `mach_continuous_time`, which keeps counting during sleep.
    var monotonicSeconds: TimeInterval { get }
    var wallNow: Date { get }
    var bootSessionUUID: String { get }
}

public final class SystemClock: Clock, @unchecked Sendable {
    public init() {}

    public var monotonicSeconds: TimeInterval {
        MachContinuousTime.seconds()
    }

    public var wallNow: Date {
        Date()
    }

    public var bootSessionUUID: String {
        BootSession.currentUUID()
    }
}

public enum MachContinuousTime {
    public static func seconds() -> TimeInterval {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        let ticks = mach_continuous_time()
        let nanos = ticks * UInt64(info.numer) / UInt64(info.denom)
        return TimeInterval(nanos) / 1_000_000_000
    }
}

public enum BootSession {
    /// `kern.bootsessionuuid` is a new UUID on every boot.
    public static func currentUUID() -> String {
        var size = 0
        let name = "kern.bootsessionuuid"
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else {
            return "unknown-boot"
        }
        var buffer = [CChar](repeating: 0, count: size)
        let result = buffer.withUnsafeMutableBufferPointer { pointer in
            sysctlbyname(name, pointer.baseAddress, &size, nil, 0)
        }
        guard result == 0 else {
            return "unknown-boot"
        }
        let bytes = buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
        return String(decoding: bytes, as: UTF8.self)
    }
}

/// Controllable clock for unit and integration tests.
public final class FakeClock: Clock, @unchecked Sendable {
    public var monotonicSeconds: TimeInterval
    public var wallNow: Date
    public var bootSessionUUID: String

    public init(
        monotonicSeconds: TimeInterval = 1_000,
        wallNow: Date = Date(timeIntervalSince1970: 1_700_000_000),
        bootSessionUUID: String = "boot-a"
    ) {
        self.monotonicSeconds = monotonicSeconds
        self.wallNow = wallNow
        self.bootSessionUUID = bootSessionUUID
    }

    public func advance(by seconds: TimeInterval) {
        monotonicSeconds += seconds
        wallNow = wallNow.addingTimeInterval(seconds)
    }

    public func advanceMonotonic(by seconds: TimeInterval) {
        monotonicSeconds += seconds
    }

    public func shiftWallClock(by seconds: TimeInterval) {
        wallNow = wallNow.addingTimeInterval(seconds)
    }
}
