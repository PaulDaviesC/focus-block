import FocusCore
import XCTest

final class DomainMatchingTests: XCTestCase {
    func testExactHostMatches() {
        XCTAssertTrue(DomainMatching.matches(host: "example.com", rule: "example.com"))
    }

    func testSubdomainMatches() {
        XCTAssertTrue(DomainMatching.matches(host: "m.example.com", rule: "example.com"))
        XCTAssertTrue(DomainMatching.matches(host: "a.b.example.com", rule: "example.com"))
    }

    func testWWWIsStripped() {
        XCTAssertEqual(DomainMatching.normalizeRule("www.example.com"), "example.com")
        XCTAssertTrue(DomainMatching.matches(host: "www.example.com", rule: "example.com"))
        XCTAssertTrue(DomainMatching.matches(host: "example.com", rule: "www.example.com"))
    }

    func testUppercaseAndURLInput() {
        XCTAssertEqual(DomainMatching.normalizeRule("HTTPS://WWW.Example.COM/path?q=1"), "example.com")
        XCTAssertTrue(DomainMatching.matches(urlString: "https://news.example.com/story", rules: ["example.com"]))
    }

    func testLookalikesDoNotMatch() {
        XCTAssertFalse(DomainMatching.matches(host: "notexample.com", rule: "example.com"))
        XCTAssertFalse(DomainMatching.matches(host: "example.com.evil.net", rule: "example.com"))
        XCTAssertFalse(DomainMatching.matches(host: "example.org", rule: "example.com"))
    }

    func testWildcardSyntaxIsAccepted() {
        XCTAssertEqual(DomainMatching.normalizeRule("*.example.com"), "example.com")
        XCTAssertTrue(DomainMatching.matches(host: "m.example.com", rule: "*.example.com"))
    }

    func testInternationalizedDomainUsesPunycode() {
        let normalized = DomainMatching.normalizeRule("münchen.de")
        XCTAssertEqual(normalized, "xn--mnchen-3ya.de")
        XCTAssertTrue(DomainMatching.matches(host: "münchen.de", rule: "xn--mnchen-3ya.de"))
        XCTAssertTrue(DomainMatching.matches(host: "shop.münchen.de", rule: "münchen.de"))
    }

    func testInvalidInputIsRejected() {
        XCTAssertNil(DomainMatching.normalizeRule(""))
        XCTAssertNil(DomainMatching.normalizeRule("   "))
        XCTAssertNil(DomainMatching.normalizeRule("not a domain"))
        XCTAssertNil(DomainMatching.normalizeRule("http://"))
        XCTAssertNil(DomainMatching.normalizeRule("localhost"))
        XCTAssertNil(DomainMatching.normalizeRule("example"))
    }

    func testPortAndPathAreStripped() {
        XCTAssertEqual(DomainMatching.normalizeRule("example.com:443/foo"), "example.com")
        XCTAssertEqual(DomainMatching.normalizeRule("https://example.com:8443/a"), "example.com")
    }

    func testLoopbackIsNeverTreatedAsBlockedSite() {
        XCTAssertFalse(DomainMatching.matches(urlString: "http://127.0.0.1:1234/blocked", rules: ["example.com"]))
        XCTAssertTrue(DomainMatching.isLoopbackHost("127.0.0.1"))
    }

    func testAllowedSiteDoesNotMatch() {
        XCTAssertFalse(DomainMatching.matches(urlString: "https://apple.com", rules: ["example.com"]))
    }
}
