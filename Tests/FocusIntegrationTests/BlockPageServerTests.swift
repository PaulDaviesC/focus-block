import Darwin
import FocusCore
import Network
import XCTest
@testable import FocusBlock

final class BlockPageServerTests: XCTestCase {
    func testServesBlockedPageOnLoopbackAndStops() throws {
        let server = BlockPageServer(html: Data("Blocked during focus".utf8))
        let url = try XCTUnwrap(server.start())
        XCTAssertEqual(url.host, "127.0.0.1")
        XCTAssertEqual(url.path, "/blocked")
        XCTAssertNotNil(url.port)

        let loopback = expectation(description: "loopback request")
        URLSession.shared.dataTask(with: url) { data, response, error in
            XCTAssertNil(error)
            XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
            XCTAssertEqual(String(data: data ?? Data(), encoding: .utf8), "Blocked during focus")
            loopback.fulfill()
        }.resume()
        wait(for: [loopback], timeout: 5)

        if let port = url.port, let lanAddress = Self.nonLoopbackIPv4Address() {
            XCTAssertFalse(
                Self.tcpConnects(host: lanAddress, port: UInt16(port)),
                "Block page server accepted a connection on non-loopback address \(lanAddress)"
            )
        }

        server.stop()
        XCTAssertNil(server.blockPageURL)

        let stopped = expectation(description: "stopped")
        URLSession.shared.dataTask(with: url) { _, response, error in
            XCTAssertTrue(error != nil || (response as? HTTPURLResponse)?.statusCode != 200)
            stopped.fulfill()
        }.resume()
        wait(for: [stopped], timeout: 5)
    }

    func testControllerStopsServerOnPause() {
        let clock = FakeClock()
        let server = BlockPageServer(html: Data("Blocked during focus".utf8))
        let controller = SessionController(
            clock: clock,
            sessionStore: InMemorySessionStore(),
            settingsStore: InMemorySettingsStore(),
            appBlocker: NoOpAppBlocker(),
            websiteBlocker: NoOpWebsiteBlocker(),
            blockPageServer: server
        )
        controller.handle(.start)
        XCTAssertNotNil(server.blockPageURL)
        controller.handle(.pause)
        XCTAssertNil(server.blockPageURL)
        server.stop()
    }

    private static func nonLoopbackIPv4Address() -> String? {
        var address: String?
        var interfaces: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&interfaces) == 0, let first = interfaces else { return nil }
        defer { freeifaddrs(interfaces) }

        var pointer: UnsafeMutablePointer<ifaddrs>? = first
        while let current = pointer {
            let flags = Int32(current.pointee.ifa_flags)
            if let sockaddr = current.pointee.ifa_addr,
               sockaddr.pointee.sa_family == UInt8(AF_INET),
               (flags & IFF_UP) != 0,
               (flags & IFF_LOOPBACK) == 0 {
                var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                let result = getnameinfo(
                    sockaddr,
                    socklen_t(sockaddr.pointee.sa_len),
                    &hostname,
                    socklen_t(hostname.count),
                    nil,
                    0,
                    NI_NUMERICHOST
                )
                if result == 0 {
                    let candidate = String(cString: hostname)
                    if candidate != "127.0.0.1" {
                        address = candidate
                        break
                    }
                }
            }
            pointer = current.pointee.ifa_next
        }
        return address
    }

    private static func tcpConnects(host: String, port: UInt16) -> Bool {
        let connection = NWConnection(
            host: NWEndpoint.Host(host),
            port: NWEndpoint.Port(rawValue: port)!,
            using: .tcp
        )
        let finished = DispatchSemaphore(value: 0)
        let result = ProbeResult()
        connection.stateUpdateHandler = { state in
            switch state {
            case .ready:
                result.connected = true
                finished.signal()
            case .failed, .cancelled:
                finished.signal()
            default:
                break
            }
        }
        connection.start(queue: DispatchQueue(label: "focusblock.lan-probe"))
        _ = finished.wait(timeout: .now() + 1.5)
        connection.cancel()
        return result.connected
    }
}

private final class ProbeResult: @unchecked Sendable {
    var connected = false
}
