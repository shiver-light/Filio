import XCTest
import SwiftData
@testable import FolioCore

@MainActor
final class FolioTests: XCTestCase {
    func testInMemoryContainerInitializesCleanly() throws {
        let container = try FolioModelContainer.makeContainer(inMemory: true)
        let profile = FolioModelContainer.ensureAuthorProfile(in: container.mainContext)
        XCTAssertEqual(profile.preferredLanguage, .system)
        XCTAssertEqual(profile.preferredAppearance, .system)
    }
}
