import FocusCore
import Foundation
import Network

final class BlockPageServer: BlockPageServing, @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.pauldaviesc.focusblock.blockpage")
    private var listener: NWListener?
    private var connections: [NWConnection] = []
    private let html: Data
    private(set) var port: UInt16?
    private(set) var blockPageURL: URL?

    init(html: Data? = nil) {
        if let html {
            self.html = html
        } else if let url = Bundle.main.url(forResource: "blocked", withExtension: "html"),
                  let data = try? Data(contentsOf: url) {
            self.html = data
        } else {
            self.html = Data("<html><body><h1>Blocked during focus</h1></body></html>".utf8)
        }
    }

    @discardableResult
    func start() -> URL? {
        if let blockPageURL {
            return blockPageURL
        }

        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = NWEndpoint.hostPort(host: .ipv4(.loopback), port: .any)
        parameters.acceptLocalOnly = true

        do {
            let listener = try NWListener(using: parameters)
            self.listener = listener
            let ready = DispatchSemaphore(value: 0)
            listener.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .ready:
                    if let assigned = listener.port {
                        self.port = assigned.rawValue
                        self.blockPageURL = URL(string: "http://127.0.0.1:\(assigned.rawValue)/blocked")
                    }
                    ready.signal()
                case .failed, .cancelled:
                    ready.signal()
                default:
                    break
                }
            }
            listener.newConnectionHandler = { [weak self] connection in
                self?.accept(connection)
            }
            listener.start(queue: queue)
            _ = ready.wait(timeout: .now() + 2)
            return blockPageURL
        } catch {
            NSLog("Focus Block could not start the block page server")
            return nil
        }
    }

    func stop() {
        queue.sync {
            connections.forEach { $0.cancel() }
            connections.removeAll()
            listener?.cancel()
            listener = nil
            port = nil
            blockPageURL = nil
        }
    }

    private func accept(_ connection: NWConnection) {
        connections.append(connection)
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .cancelled, .failed:
                self?.forget(connection)
            default:
                break
            }
        }
        connection.start(queue: queue)
        receive(on: connection)
    }

    private func receive(on connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if data != nil {
                self.respond(on: connection)
            } else if isComplete || error != nil {
                connection.cancel()
                self.forget(connection)
            } else {
                self.receive(on: connection)
            }
        }
    }

    private func respond(on connection: NWConnection) {
        var response = Data()
        response.append(Data("HTTP/1.1 200 OK\r\n".utf8))
        response.append(Data("Content-Type: text/html; charset=utf-8\r\n".utf8))
        response.append(Data("Content-Length: \(html.count)\r\n".utf8))
        response.append(Data("Connection: close\r\n\r\n".utf8))
        response.append(html)
        connection.send(content: response, completion: .contentProcessed { [weak self] _ in
            connection.cancel()
            self?.forget(connection)
        })
    }

    private func forget(_ connection: NWConnection) {
        connections.removeAll { $0 === connection }
    }
}
