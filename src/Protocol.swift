import Foundation
import Darwin

enum MonitorError: Error {
    case codexNotFound
    case invalidResponse(String)
    case rpc
}

final class JSONLineReader {
    private let fd: Int32
    private var buffer = Data()

    init(handle: FileHandle) {
        self.fd = handle.fileDescriptor
    }

    func nextObject() throws -> [String: Any]? {
        while true {
            if let newline = buffer.firstIndex(of: 0x0A) {
                let line = buffer.prefix(upTo: newline)
                buffer.removeSubrange(...newline)

                guard !line.isEmpty else { continue }
                let value = try JSONSerialization.jsonObject(with: Data(line))
                if let object = value as? [String: Any] {
                    return object
                }
                continue
            }

            var bytes = [UInt8](repeating: 0, count: 4096)
            let count = Darwin.read(fd, &bytes, bytes.count)

            if count > 0 {
                guard buffer.count < 8 * 1024 * 1024 else { throw MonitorError.invalidResponse("Message too large") }
                buffer.append(contentsOf: bytes[0..<count])
                continue
            }

            if count == 0 {
                if buffer.isEmpty { return nil }
                let value = try JSONSerialization.jsonObject(with: buffer)
                buffer.removeAll()
                return value as? [String: Any]
            }

            if errno == EINTR {
                continue
            }

            throw MonitorError.invalidResponse(
                "read from Codex app-server failed: \(String(cString: strerror(errno)))"
            )
        }
    }

    func response(id: Int) throws -> [String: Any] {
        while let object = try nextObject() {
            if let responseID = object["id"] as? NSNumber, responseID.intValue == id {
                if object["error"] != nil { throw MonitorError.rpc }
                return object
            }
            // Notifications are expected and intentionally ignored here.
        }
        throw MonitorError.invalidResponse(
            "app-server connection closed while waiting for response \(id)"
        )
    }
}
