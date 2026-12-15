import Foundation

/// JSON payloads exchanged over the IPC socket.
public enum DiscordProtocol {
    public enum Event: Equatable, Sendable {
        /// Handshake accepted: SET_ACTIVITY can be sent.
        case ready
        /// A refused command (evt ERROR) or the reason given with a close frame.
        case error(code: Int?, message: String?)
        case other(cmd: String?, evt: String?)
    }

    public static func handshakePayload(clientID: String) -> Data {
        encode(Handshake(v: 1, clientID: clientID))
    }

    /// `activity` nil clears the presence.
    public static func setActivityPayload(_ activity: Activity?, pid: Int32, nonce: String) -> Data {
        encode(SetActivity(args: .init(pid: pid, activity: activity), nonce: nonce))
    }

    public static func event(in payload: Data) -> Event? {
        guard let object = try? JSONSerialization.jsonObject(with: payload) as? [String: Any] else { return nil }
        let cmd = object["cmd"] as? String
        let evt = object["evt"] as? String
        let data = object["data"] as? [String: Any]

        if evt == "READY" { return .ready }
        if evt == "ERROR" {
            return .error(code: data?["code"] as? Int, message: data?["message"] as? String)
        }
        if cmd == nil, evt == nil, object["code"] != nil || object["message"] != nil {
            // Close frame: {"code": 4000, "message": "Invalid Client ID"}
            return .error(code: object["code"] as? Int, message: object["message"] as? String)
        }
        return .other(cmd: cmd, evt: evt)
    }

    // MARK: - Encoding

    private struct Handshake: Encodable {
        let v: Int
        let clientID: String

        enum CodingKeys: String, CodingKey {
            case v
            case clientID = "client_id"
        }
    }

    private struct SetActivity: Encodable {
        struct Args: Encodable {
            let pid: Int32
            let activity: Activity?
        }

        var cmd = "SET_ACTIVITY"
        let args: Args
        let nonce: String
    }

    private static func encode(_ value: some Encodable) -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        // Only fixed structs of strings and numbers are encoded here: this cannot fail.
        return (try? encoder.encode(value)) ?? Data("{}".utf8)
    }
}
