import Foundation

/// A WebSocket, as the browser's stream needs it: a seam so tests can stand in for the server.
public protocol WebSocketChannel: Sendable {
    func send(_ message: WebSocketMessage) async throws
    /// The next message; throws once the socket closes, with how.
    func receive() async throws -> WebSocketMessage
    func close(code: Int)
    /// Pings the server and returns once it answers; throws when it can't.
    func ping() async throws
}

extension WebSocketChannel {
    public func ping() async throws {}
}

public enum WebSocketMessage: Sendable, Equatable {
    case text(Data)
    case binary(Data)
}

/// How the socket closed, when it did.
public struct WebSocketClosed: Error, Equatable {
    public let code: Int
    public init(code: Int) { self.code = code }

    /// Ended as asked, by either side.
    public static let normal = 1000
}

/// The server refused to open the socket, with its HTTP status.
public struct WebSocketRefused: Error, Equatable {
    public let status: Int
    public init(status: Int) { self.status = status }
}

/// A WebSocket over `URLSessionWebSocketTask`.
public final class URLSessionWebSocketChannel: WebSocketChannel, @unchecked Sendable {
    private let task: URLSessionWebSocketTask

    public init(request: URLRequest, session: URLSession = .shared) {
        task = session.webSocketTask(with: request)
        task.resume()
    }

    public func send(_ message: WebSocketMessage) async throws {
        switch message {
        case .text(let data): try await task.send(.string(String(decoding: data, as: UTF8.self)))
        case .binary(let data): try await task.send(.data(data))
        }
    }

    public func receive() async throws -> WebSocketMessage { try await read() }

    /// Away from the main thread: each of the browser's pictures is a JPEG as base64 text, a
    /// hundred kilobytes or more to copy.
    @concurrent
    private func read() async throws -> WebSocketMessage {
        do {
            switch try await task.receive() {
            case .string(let text): return .text(Data(text.utf8))
            case .data(let data): return .binary(data)
            @unknown default: return .text(Data())
            }
        } catch {
            if let http = task.response as? HTTPURLResponse, http.statusCode != 101 {
                throw WebSocketRefused(status: http.statusCode)
            }
            let code = task.closeCode.rawValue
            throw code == 0 ? error : WebSocketClosed(code: code)
        }
    }

    public func ping() async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, any Error>) in
            task.sendPing { error in
                if let error { done.resume(throwing: error) } else { done.resume() }
            }
        }
    }

    public func close(code: Int) {
        task.cancel(
            with: URLSessionWebSocketTask.CloseCode(rawValue: code) ?? .normalClosure, reason: nil)
    }
}
