import Foundation
import Testing

@testable import AriKit

/// The models that ask the server are on the main actor, where drawing happens. What their answers
/// cost (decoding, writing the copy, reading it back) happens away from it.
@MainActor
@Suite("Answers away from the main thread")
struct OffMainTests {
    @Test("an answer decodes and is kept off the main thread, and the copy reads back off it too")
    func answersDecodeOffMain() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "AriKitTests/\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let copies = LocalCopy(directory: directory)
        let client = ItoClient(
            address: try ServerAddress("https://studio.example"),
            token: Token("ito_example_not_a_real_token_00000000000000000000"),
            transport: Answering(body: Data(#"{"pages":[]}"#.utf8)), copies: copies)

        let answer: Probe = try await client.call(HTTPRequest(.get, "/probe"), keeping: true)
        #expect(!answer.decodedOnMain)
        #expect(copies.data("/probe") == Data(#"{"pages":[]}"#.utf8))

        let kept: Probe? = await client.kept("/probe")
        #expect(kept?.decodedOnMain == false)
    }
}

/// Says where it was decoded.
private struct Probe: Decodable, Sendable {
    let decodedOnMain: Bool

    init(from decoder: any Decoder) throws {
        decodedOnMain = Thread.isMainThread
    }
}

/// Answers every request with the same body.
private struct Answering: Transport {
    let body: Data

    func send(_ request: HTTPRequest, to base: URL) async throws -> HTTPResponse {
        HTTPResponse(status: 200, headers: ["Content-Type": "application/json"], body: body)
    }

    func open(_ request: HTTPRequest, to base: URL) async throws -> HTTPStream {
        throw URLError(.unsupportedURL)
    }
}
