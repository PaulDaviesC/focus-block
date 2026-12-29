import FocusCore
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

        if let port = url.port {
            let lan = expectation(description: "non-loopback")
            lan.isInverted = true
            let lanURL = URL(string: "http://10.112.0.2:\(port)/blocked")!
            let task = URLSession.shared.dataTask(with: lanURL) { _, response, _ in
                if (response as? HTTPURLResponse)?.statusCode == 200 {
                    lan.fulfill()
                }
            }
            task.resume()
            wait(for: [lan], timeout: 1.5)
            task.cancel()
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
}
