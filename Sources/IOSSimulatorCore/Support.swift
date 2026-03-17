import Foundation

public struct CommandInvocation: Equatable, Sendable {
    public var executable: String
    public var arguments: [String]

    public init(executable: String, arguments: [String]) {
        self.executable = executable
        self.arguments = arguments
    }
}

public struct CommandResult: Equatable, Sendable {
    public var stdout: String
    public var stderr: String
    public var exitCode: Int32

    public init(stdout: String, stderr: String, exitCode: Int32) {
        self.stdout = stdout
        self.stderr = stderr
        self.exitCode = exitCode
    }
}

public struct LaunchedProcess: Equatable, Sendable {
    public var processIdentifier: Int32

    public init(processIdentifier: Int32) {
        self.processIdentifier = processIdentifier
    }
}

public protocol ProcessRunning {
    func run(_ invocation: CommandInvocation) throws -> CommandResult
    func launchDetached(_ invocation: CommandInvocation, stdoutURL: URL?, stderrURL: URL?) throws -> LaunchedProcess
    func terminate(processIdentifier: Int32, signal: Int32) throws
    func isProcessRunning(_ processIdentifier: Int32) -> Bool
}

public enum CLIError: LocalizedError {
    case invalidUDID(String)
    case invalidASCIIText
    case missingBootedSimulator
    case missingStateFile(String)
    case staleRecordingState(String)
    case invalidResponse(String)
    case missingFile(String)
    case nonZeroExit(CommandInvocation, CommandResult)
    case unsupportedPlatform(String)

    public var errorDescription: String? {
        switch self {
        case let .invalidUDID(value):
            return "Invalid UDID: \(value)"
        case .invalidASCIIText:
            return "Text must contain only ASCII printable characters and be 500 characters or fewer."
        case .missingBootedSimulator:
            return "No booted simulator found."
        case let .missingStateFile(path):
            return "Recording state file not found at \(path)."
        case let .staleRecordingState(message):
            return message
        case let .invalidResponse(message):
            return message
        case let .missingFile(path):
            return "Required file not found at \(path)."
        case let .nonZeroExit(invocation, result):
            let stderr = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            let stdout = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            let detail = [stderr, stdout].first(where: { !$0.isEmpty }) ?? "Command exited with status \(result.exitCode)"
            return "\(invocation.executable) \(invocation.arguments.joined(separator: " ")): \(detail)"
        case let .unsupportedPlatform(message):
            return message
        }
    }
}

public struct EnvironmentValues: Sendable {
    public var values: [String: String]

    public init(values: [String: String] = ProcessInfo.processInfo.environment) {
        self.values = values
    }

    public func value(for key: String) -> String? {
        values[key]
    }
}

public struct FileHandleTextOutputStream: TextOutputStream, @unchecked Sendable {
    public static let standardOutput = FileHandleTextOutputStream(fileHandle: .standardOutput)
    public static let standardError = FileHandleTextOutputStream(fileHandle: .standardError)

    private let fileHandle: FileHandle

    public init(fileHandle: FileHandle) {
        self.fileHandle = fileHandle
    }

    public mutating func write(_ string: String) {
        guard let data = string.data(using: .utf8) else { return }
        try? fileHandle.write(contentsOf: data)
    }
}

public enum Paths {
    public static let udidRegex = try! NSRegularExpression(
        pattern: "^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}$"
    )

    public static func validateUDID(_ value: String) throws {
        let range = NSRange(location: 0, length: value.utf16.count)
        guard udidRegex.firstMatch(in: value, options: [], range: range) != nil else {
            throw CLIError.invalidUDID(value)
        }
    }

    public static func validateASCIIText(_ value: String) throws {
        guard value.count <= 500, value.unicodeScalars.allSatisfy({ (0x20...0x7E).contains($0.value) }) else {
            throw CLIError.invalidASCIIText
        }
    }

    public static func expandTilde(in path: String) -> String {
        guard path.hasPrefix("~/") else { return path }
        return NSString(string: path).expandingTildeInPath
    }

    public static func resolveOutputPath(
        _ filePath: String,
        defaultDirectory: String,
        fileManager: FileManager = .default
    ) -> URL {
        let expandedDefault = expandTilde(in: defaultDirectory)
        let expandedPath = expandTilde(in: filePath)
        if expandedPath.hasPrefix("/") {
            return URL(fileURLWithPath: expandedPath)
        }
        return URL(fileURLWithPath: expandedDefault, isDirectory: true).appendingPathComponent(expandedPath)
    }

    public static func defaultOutputDirectory(environment: EnvironmentValues) -> String {
        if let value = environment.value(for: "IOS_SIMULATOR_DEFAULT_OUTPUT_DIR"), !value.isEmpty {
            return expandTilde(in: value)
        }
        if let value = environment.value(for: "IOS_SIMULATOR_MCP_DEFAULT_OUTPUT_DIR"), !value.isEmpty {
            return expandTilde(in: value)
        }
        return NSString(string: "~/Downloads").expandingTildeInPath
    }

    public static func idbExecutable(environment: EnvironmentValues) -> String {
        if let value = environment.value(for: "IOS_SIMULATOR_IDB_PATH"), !value.isEmpty {
            return resolveExecutable(expandTilde(in: value), environment: environment)
        }
        if let value = environment.value(for: "IOS_SIMULATOR_MCP_IDB_PATH"), !value.isEmpty {
            return resolveExecutable(expandTilde(in: value), environment: environment)
        }
        return resolveExecutable("idb", environment: environment)
    }

    public static func resolveExecutable(_ executable: String, environment: EnvironmentValues) -> String {
        let expanded = expandTilde(in: executable)
        if expanded.contains("/") {
            return expanded
        }

        let pathValue = environment.value(for: "PATH") ?? ProcessInfo.processInfo.environment["PATH"] ?? ""
        for directory in pathValue.split(separator: ":") {
            let candidate = URL(fileURLWithPath: String(directory), isDirectory: true)
                .appendingPathComponent(expanded)
                .path
            if FileManager.default.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }

        return expanded
    }

    public static func stateDirectory(fileManager: FileManager = .default) -> URL {
        let supportDir = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        return supportDir.appendingPathComponent("ios-simulator", isDirectory: true)
    }

    public static func recordingStateFile(fileManager: FileManager = .default) -> URL {
        stateDirectory(fileManager: fileManager).appendingPathComponent("recording-state.json")
    }
}

public final class LiveProcessRunner: ProcessRunning {
    public init() {}

    public func run(_ invocation: CommandInvocation) throws -> CommandResult {
        let process = Process()
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.executableURL = URL(fileURLWithPath: invocation.executable)
        process.arguments = invocation.arguments
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        do {
            try process.run()
        } catch {
            throw CLIError.invalidResponse("Failed to run \(invocation.executable): \(error.localizedDescription)")
        }

        process.waitUntilExit()
        let stdout = String(data: stdoutPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        let stderr = String(data: stderrPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        let result = CommandResult(stdout: stdout, stderr: stderr, exitCode: process.terminationStatus)
        if result.exitCode != 0 {
            throw CLIError.nonZeroExit(invocation, result)
        }
        return result
    }

    public func launchDetached(_ invocation: CommandInvocation, stdoutURL: URL?, stderrURL: URL?) throws -> LaunchedProcess {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: invocation.executable)
        process.arguments = invocation.arguments
        process.standardInput = FileHandle.nullDevice

        if let stdoutURL {
            FileManager.default.createFile(atPath: stdoutURL.path, contents: nil)
            process.standardOutput = try FileHandle(forWritingTo: stdoutURL)
        } else {
            process.standardOutput = FileHandle.nullDevice
        }

        if let stderrURL {
            FileManager.default.createFile(atPath: stderrURL.path, contents: nil)
            process.standardError = try FileHandle(forWritingTo: stderrURL)
        } else {
            process.standardError = FileHandle.nullDevice
        }

        do {
            try process.run()
        } catch {
            throw CLIError.invalidResponse("Failed to launch \(invocation.executable): \(error.localizedDescription)")
        }

        return LaunchedProcess(processIdentifier: process.processIdentifier)
    }

    public func terminate(processIdentifier: Int32, signal: Int32) throws {
        guard kill(processIdentifier, signal) == 0 else {
            let message = String(cString: strerror(errno))
            throw CLIError.invalidResponse("Failed to signal process \(processIdentifier): \(message)")
        }
    }

    public func isProcessRunning(_ processIdentifier: Int32) -> Bool {
        kill(processIdentifier, 0) == 0
    }
}

public struct JSONValue: Codable, Equatable, Sendable {
    public enum Storage: Equatable, Sendable {
        case string(String)
        case number(Double)
        case integer(Int)
        case bool(Bool)
        case array([JSONValue])
        case object([String: JSONValue])
        case null
    }

    public var storage: Storage

    public init(_ storage: Storage) {
        self.storage = storage
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            storage = .null
        } else if let object = try? container.decode([String: JSONValue].self) {
            storage = .object(object)
        } else if let array = try? container.decode([JSONValue].self) {
            storage = .array(array)
        } else if let bool = try? container.decode(Bool.self) {
            storage = .bool(bool)
        } else if let int = try? container.decode(Int.self) {
            storage = .integer(int)
        } else if let double = try? container.decode(Double.self) {
            storage = .number(double)
        } else {
            storage = .string(try container.decode(String.self))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch storage {
        case let .string(value):
            try container.encode(value)
        case let .number(value):
            try container.encode(value)
        case let .integer(value):
            try container.encode(value)
        case let .bool(value):
            try container.encode(value)
        case let .array(value):
            try container.encode(value)
        case let .object(value):
            try container.encode(value)
        case .null:
            try container.encodeNil()
        }
    }

    public static func from(any value: Any) throws -> JSONValue {
        switch value {
        case let value as String:
            return JSONValue(.string(value))
        case _ as NSNull:
            return JSONValue(.null)
        case let value as NSNumber:
            if CFGetTypeID(value) == CFBooleanGetTypeID() {
                return JSONValue(.bool(value.boolValue))
            }
            if value.doubleValue.rounded() == value.doubleValue {
                return JSONValue(.integer(value.intValue))
            }
            return JSONValue(.number(value.doubleValue))
        case let value as [Any]:
            return JSONValue(.array(try value.map(JSONValue.from)))
        case let value as [String: Any]:
            let converted = try value.mapValues(JSONValue.from)
            return JSONValue(.object(converted))
        default:
            throw CLIError.invalidResponse("Unable to encode JSON value: \(value)")
        }
    }
}

public struct RecordingState: Codable, Equatable, Sendable {
    public var processIdentifier: Int32
    public var outputPath: String
    public var stderrPath: String

    public init(processIdentifier: Int32, outputPath: String, stderrPath: String) {
        self.processIdentifier = processIdentifier
        self.outputPath = outputPath
        self.stderrPath = stderrPath
    }
}

public protocol RecordingStateStoring {
    func save(_ state: RecordingState) throws
    func load() throws -> RecordingState
    func clear() throws
}

public struct RecordingStateStore: RecordingStateStoring {
    private let fileManager: FileManager
    private let url: URL

    public init(fileManager: FileManager = .default, url: URL = Paths.recordingStateFile()) {
        self.fileManager = fileManager
        self.url = url
    }

    public func save(_ state: RecordingState) throws {
        try fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(state)
        try data.write(to: url)
    }

    public func load() throws -> RecordingState {
        guard fileManager.fileExists(atPath: url.path) else {
            throw CLIError.missingStateFile(url.path)
        }
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(RecordingState.self, from: data)
    }

    public func clear() throws {
        if fileManager.fileExists(atPath: url.path) {
            try fileManager.removeItem(at: url)
        }
    }
}

public struct CommandIO {
    private var stdout: TextOutputStream
    private var stderr: TextOutputStream

    public init(
        stdout: TextOutputStream = FileHandleTextOutputStream.standardOutput,
        stderr: TextOutputStream = FileHandleTextOutputStream.standardError
    ) {
        self.stdout = stdout
        self.stderr = stderr
    }

    public mutating func write(line: String) {
        stdout.write(line + "\n")
    }

    public mutating func writeError(line: String) {
        stderr.write(line + "\n")
    }

    public mutating func writeJSON<T: Encodable>(_ value: T) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(value)
        guard let string = String(data: data, encoding: .utf8) else {
            throw CLIError.invalidResponse("Unable to encode JSON output.")
        }
        stdout.write(string + "\n")
    }
}

public enum CLIErrorPresentation {
    public static func message(for error: Error, isDoctorCommand: Bool) -> String? {
        guard !isDoctorCommand, shouldRecommendDoctor(for: error) else {
            return nil
        }

        let description = error.localizedDescription
        guard !description.isEmpty else {
            return "Error: Run `ios-simulator doctor` to check simulator prerequisites and remediation steps."
        }

        return """
        Error: \(description)
        Run `ios-simulator doctor` to check simulator prerequisites and remediation steps.
        """
    }

    private static func shouldRecommendDoctor(for error: Error) -> Bool {
        guard let error = error as? CLIError else {
            return false
        }

        switch error {
        case .missingBootedSimulator, .nonZeroExit, .unsupportedPlatform:
            return true
        case let .invalidResponse(message):
            return message.contains("Failed to run")
                || message.contains("Failed to launch")
                || message.contains("simctl")
                || message.contains("CoreSimulator")
                || message.contains("idb")
        case .invalidUDID, .invalidASCIIText, .missingStateFile, .staleRecordingState, .missingFile:
            return false
        }
    }
}
