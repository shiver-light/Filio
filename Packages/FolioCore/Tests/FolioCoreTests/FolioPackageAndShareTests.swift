import XCTest
@testable import FolioCore

final class FolioPackageAndShareTests: XCTestCase {

    func testFolioPackageRoundTripPreservesWhitespaceAssetsAndDedication() throws {
        let pngHeader = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x01, 0x02, 0x03, 0x04])
        let insertImg = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46, 0x49, 0x46])

        var coverStyle = CoverStyle.preset(for: .classicCloth)
        coverStyle.imageData = pngHeader

        let poemBody = "  第一行缩进\n\n    第二段双倍缩进\nEnglish line  "
        let poemItem = EditionItemSnapshot(
            orderIndex: 0,
            kind: .poem,
            title: "雪夜",
            textContent: poemBody,
            epigraph: "题记",
            location: "北京"
        )
        let imageItem = EditionItemSnapshot(
            orderIndex: 1,
            kind: .imageInsert,
            title: "插图",
            imageData: insertImg
        )

        let edition = Edition(
            versionNumber: "v1.0",
            collectionTitle: "冬日书简",
            collectionSubtitle: "2026 诗选",
            authorName: "林深",
            summary: "测试诗集",
            coverStyle: coverStyle,
            typesettingStyle: .default,
            snapshotItems: [poemItem, imageItem]
        )

        let gift = GiftEdition(
            giftCode: "FG-2026-0001",
            recipientName: "致远",
            dedicationMessage: "  愿你冬夜安好\n\n常读诗。",
            showGiftCode: true,
            edition: edition
        )

        let encoder = FolioPackageEncoder()
        let archiveData = try encoder.encode(edition: edition, gift: gift)

        let decoder = FolioPackageDecoder()
        let decoded = try decoder.decode(archiveData)

        XCTAssertEqual(decoded.manifest.format, "folio-package")
        XCTAssertEqual(decoded.manifest.schemaVersion, 1)
        XCTAssertEqual(decoded.manifest.title, "冬日书简")
        XCTAssertTrue(decoded.manifest.hasDedication)
        XCTAssertEqual(decoded.dedication?.recipientName, "致远")
        XCTAssertEqual(decoded.dedication?.dedicationMessage, "  愿你冬夜安好\n\n常读诗。")
        XCTAssertEqual(decoded.assets["assets/cover-image.png"], pngHeader)

        let restoredSnapshot = decoded.toWebCollectionSnapshot()
        XCTAssertEqual(restoredSnapshot.coverStyle.imageData, pngHeader)
        XCTAssertEqual(restoredSnapshot.items.count, 2)
        XCTAssertEqual(restoredSnapshot.items[0].textContent, poemBody)
        XCTAssertEqual(restoredSnapshot.items[1].imageData, insertImg)
    }

    func testFolioPackageDecoderRejectsUnsafePathsAndTamperedChecksums() throws {
        // 1. Path traversal rejection
        let traversalArchive = FolioZipArchive.build(entries: [
            (path: "../etc/passwd", data: Data("root".utf8)),
            (path: "manifest.json", data: Data("{}".utf8))
        ])
        XCTAssertThrowsError(try FolioPackageDecoder().decode(traversalArchive)) { error in
            XCTAssertEqual(error as? FolioPackageError, .unsafePath("../etc/passwd"))
        }

        // 2. Tampered content.json checksum rejection
        let edition = Edition(
            versionNumber: "v1.0",
            collectionTitle: "Test",
            authorName: "Author",
            coverStyle: .default,
            typesettingStyle: .default,
            snapshotItems: [EditionItemSnapshot(orderIndex: 0, kind: .poem, title: "P", textContent: "Body")]
        )
        let validArchive = try FolioPackageEncoder().encode(edition: edition)
        var extracted = try FolioZipArchive.extract(validArchive)
        extracted["content.json"] = Data("{\"schemaVersion\":1,\"editionId\":\"\(edition.id.uuidString)\",\"items\":[]}".utf8)
        let tamperedArchive = FolioZipArchive.build(entries: extracted.map { (path: $0.key, data: $0.value) })

        XCTAssertThrowsError(try FolioPackageDecoder().decode(tamperedArchive)) { error in
            XCTAssertEqual(error as? FolioPackageError, .checksumMismatch(path: "content.json"))
        }
    }

    @MainActor
    func testHTTPPublicationAndShareServiceWithRetryAndRevocation() async throws {
        let store = InMemoryInstallationCredentialStore()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        let session = URLSession(configuration: config)

        StubURLProtocol.reset()
        let baseURL = URL(string: "https://folio.test")!
        let pubService = HTTPPublicationService(
            baseURL: baseURL,
            session: session,
            credentialStore: store,
            maxRetries: 2,
            retryDelayNanoseconds: 1_000_000
        )
        let shareService = HTTPShareService(publicationService: pubService)

        let edition = Edition(
            versionNumber: "v1.0",
            collectionTitle: "春风集",
            authorName: "林深",
            coverStyle: .default,
            typesettingStyle: .default,
            snapshotItems: [
                EditionItemSnapshot(orderIndex: 0, kind: .poem, title: "春", textContent: "  春风\n\n吹过山岗")
            ]
        )
        let snapshot = WebCollectionSnapshot(edition: edition)

        let result: ShareLinkResult = try await shareService.uploadSnapshot(
            snapshot,
            options: ShareUploadOptions(accessLevel: .publicLink, recipientName: "故人", dedicationMessage: "赠君")
        )
        XCTAssertEqual(result.shareId, "share_abc123")
        XCTAssertEqual(result.accessLevel, ShareAccessLevel.publicLink)

        // Credential should be persisted after auto-registration
        let savedCred = try store.load()
        XCTAssertEqual(savedCred?.managementToken, "tok_secret_123")

        // Fetch shared collection
        let fetched = try await shareService.fetchSharedCollection(shareId: "share_abc123", passcode: nil)
        XCTAssertEqual(fetched.title, "春风集")
        XCTAssertEqual(fetched.items.first?.textContent, "  春风\n\n吹过山岗")

        // Revoke share -> subsequent fetch throws .shareNotFound
        try await shareService.revokeShare(shareId: "share_abc123")
        do {
            _ = try await shareService.fetchSharedCollection(shareId: "share_abc123", passcode: nil)
            XCTFail("Expected shareNotFound after revocation")
        } catch let err as ShareServiceError {
            XCTAssertEqual(err, .shareNotFound)
        }
    }
}

// MARK: - URLProtocol Stub for Deterministic HTTP Tests

private final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    private static var uploadAttempts = 0
    private static var storedPackage: Data?
    private static var revoked = false

    static func reset() {
        lock.lock()
        defer { lock.unlock() }
        uploadAttempts = 0
        storedPackage = nil
        revoked = false
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let path = request.url?.path ?? ""
        let method = request.httpMethod ?? "GET"
        let bodyData = readBody(from: request)

        var status = 200
        var headers = ["Content-Type": "application/json"]
        var responseData = Data("{}".utf8)

        StubURLProtocol.lock.lock()
        if method == "POST" && path == "/api/v1/installations/register" {
            status = 201
            responseData = Data("""
            {"installationId":"11111111-1111-1111-1111-111111111111","managementToken":"tok_secret_123","createdAt":"2026-12-31T00:00:00Z"}
            """.utf8)
        } else if method == "POST" && path == "/api/v1/publications" {
            StubURLProtocol.uploadAttempts += 1
            if StubURLProtocol.uploadAttempts == 1 {
                // Simulate transient 503 on first attempt to verify retry logic
                status = 503
                responseData = Data("""
                {"code":"temporarily_unavailable","message":"retry"}
                """.utf8)
            } else {
                StubURLProtocol.storedPackage = bodyData
                status = 201
                responseData = Data("""
                {"id":"22222222-2222-2222-2222-222222222222","editionId":"33333333-3333-3333-3333-333333333333","title":"春风集","subtitle":"","authorName":"林深","versionNumber":"v1.0","itemCount":1,"packageSizeBytes":\(bodyData.count),"packageSha256":"abc","createdAt":"2026-12-31T00:00:00Z"}
                """.utf8)
            }
        } else if method == "POST" && path.hasSuffix("/shares") {
            status = 201
            responseData = Data("""
            {"shareId":"share_abc123","publicationId":"22222222-2222-2222-2222-222222222222","accessLevel":"public","requiresPasscode":false,"recipientName":"故人","hasDedication":true,"isRevoked":false,"shareUrl":"https://folio.test/api/v1/shares/share_abc123/package","createdAt":"2026-12-31T00:00:00Z","revokedAt":null}
            """.utf8)
        } else if method == "GET" && path == "/api/v1/shares/share_abc123/package" {
            if StubURLProtocol.revoked {
                status = 410
                responseData = Data("""
                {"code":"share_revoked","message":"revoked"}
                """.utf8)
            } else {
                status = 200
                headers["Content-Type"] = "application/vnd.folio+zip"
                responseData = StubURLProtocol.storedPackage ?? Data()
            }
        } else if method == "POST" && path == "/api/v1/shares/share_abc123/revoke" {
            StubURLProtocol.revoked = true
            status = 204
            responseData = Data()
        }
        StubURLProtocol.lock.unlock()

        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: status,
            httpVersion: "HTTP/1.1",
            headerFields: headers
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: responseData)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    private func readBody(from request: URLRequest) -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        let bufferSize = 4096
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
        defer { buffer.deallocate() }
        while stream.hasBytesAvailable {
            let read = stream.read(buffer, maxLength: bufferSize)
            if read > 0 { data.append(buffer, count: read) } else { break }
        }
        return data
    }
}
