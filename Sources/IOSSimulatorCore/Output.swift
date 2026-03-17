import Foundation

public struct ActionEnvelope: Encodable, Equatable {
    public var ok: Bool
    public var message: String
    public var details: [String: JSONValue]

    public init(ok: Bool = true, message: String, details: [String: JSONValue] = [:]) {
        self.ok = ok
        self.message = message
        self.details = details
    }
}

public struct DoctorCheck: Encodable, Equatable {
    public enum Status: String, Encodable {
        case pass
        case warn
        case fail
    }

    public var name: String
    public var status: Status
    public var message: String
    public var remediation: String?

    public init(name: String, status: Status, message: String, remediation: String? = nil) {
        self.name = name
        self.status = status
        self.message = message
        self.remediation = remediation
    }
}

public struct DoctorReport: Encodable, Equatable {
    public var ok: Bool
    public var checks: [DoctorCheck]

    public init(ok: Bool, checks: [DoctorCheck]) {
        self.ok = ok
        self.checks = checks
    }
}

public enum OutputRenderer {
    public static func printAction(io: inout CommandIO, json: Bool, message: String, details: [String: JSONValue] = [:]) throws {
        if json {
            try io.writeJSON(ActionEnvelope(message: message, details: details))
        } else {
            io.write(line: message)
            for key in details.keys.sorted() {
                if let rendered = details[key].flatMap(renderScalarDetail) {
                    io.write(line: "\(key): \(rendered)")
                }
            }
        }
    }

    public static func printRawJSON(io: inout CommandIO, jsonMode: Bool, rawJSON: String) throws {
        if jsonMode {
            let data = Data(rawJSON.utf8)
            let object = try JSONSerialization.jsonObject(with: data)
            let value = try JSONValue.from(any: object)
            try io.writeJSON([
                "ok": JSONValue(.bool(true)),
                "data": value,
            ])
        } else {
            io.write(line: rawJSON)
        }
    }

    public static func printDoctor(io: inout CommandIO, json: Bool, report: DoctorReport) throws {
        if json {
            try io.writeJSON(report)
            return
        }

        io.write(line: report.ok ? "doctor: OK" : "doctor: FAILED")
        for check in report.checks {
            io.write(line: "[\(check.status.rawValue.uppercased())] \(check.name): \(check.message)")
            if let remediation = check.remediation, !remediation.isEmpty {
                io.write(line: "  remediation: \(remediation)")
            }
        }
    }

    private static func renderScalarDetail(_ value: JSONValue) -> String? {
        switch value.storage {
        case let .string(string):
            return string
        case let .number(number):
            return String(number)
        case let .integer(integer):
            return String(integer)
        case let .bool(bool):
            return String(bool)
        case .null:
            return "null"
        case .array, .object:
            return nil
        }
    }
}
