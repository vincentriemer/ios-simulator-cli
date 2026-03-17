import Foundation

public struct BootedDevice: Equatable {
    public var name: String
    public var udid: String
}

public struct ViewCapture: Equatable, Sendable {
    public var path: String
    public var width: Int
    public var height: Int

    public init(path: String, width: Int, height: Int) {
        self.path = path
        self.width = width
        self.height = height
    }
}

public struct SimulatorService {
    private let fileManager: FileManager
    private let environment: EnvironmentValues
    private let runner: ProcessRunning
    private let recordingStateStore: RecordingStateStoring
    private let sleep: (TimeInterval) -> Void
    private let recordingStartupDelay: TimeInterval
    private let recordingStopTimeout: TimeInterval

    public init(
        fileManager: FileManager = .default,
        environment: EnvironmentValues,
        runner: ProcessRunning,
        recordingStateStore: RecordingStateStoring = RecordingStateStore(),
        sleep: @escaping (TimeInterval) -> Void = Thread.sleep,
        recordingStartupDelay: TimeInterval = 1.0,
        recordingStopTimeout: TimeInterval = 10.0
    ) {
        self.fileManager = fileManager
        self.environment = environment
        self.runner = runner
        self.recordingStateStore = recordingStateStore
        self.sleep = sleep
        self.recordingStartupDelay = recordingStartupDelay
        self.recordingStopTimeout = recordingStopTimeout
    }

    public func doctor() -> DoctorReport {
        DoctorService(fileManager: fileManager, environment: environment, runner: runner).runChecks()
    }

    public func bootedDevice() throws -> BootedDevice {
        let result = try runSimctl(["list", "devices"])
        for line in result.stdout.split(separator: "\n") where line.contains("(Booted)") {
            let string = String(line)
            guard let match = string.range(of: #"\(([0-9A-F-]{36})\)"#, options: .regularExpression) else {
                continue
            }
            let udid = String(string[match]).trimmingCharacters(in: CharacterSet(charactersIn: "()"))
            let name = string.split(separator: "(").first.map(String.init)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Booted Simulator"
            return BootedDevice(name: name, udid: udid)
        }
        throw CLIError.missingBootedSimulator
    }

    public func ensureUDID(_ value: String?) throws -> String {
        if let value, !value.isEmpty {
            try Paths.validateUDID(value)
            return value
        }
        return try bootedDevice().udid
    }

    public func openSimulator() throws {
        _ = try runner.run(CommandInvocation(executable: "/usr/bin/open", arguments: ["-a", "Simulator.app"]))
    }

    public func describeAll(udid: String?) throws -> String {
        let actualUDID = try ensureUDID(udid)
        let result = try runIDB(["ui", "describe-all", "--udid", actualUDID, "--json", "--nested"])
        return result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public func tap(udid: String?, x: Int, y: Int, duration: String?) throws {
        let actualUDID = try ensureUDID(udid)
        var args = ["ui", "tap", "--udid", actualUDID]
        if let duration {
            args += ["--duration", duration]
        }
        args += ["--json", "--", String(x), String(y)]
        _ = try runIDB(args)
    }

    public func typeText(udid: String?, text: String) throws {
        try Paths.validateASCIIText(text)
        let actualUDID = try ensureUDID(udid)
        _ = try runIDB(["ui", "text", "--udid", actualUDID, "--", text])
    }

    public func swipe(udid: String?, xStart: Int, yStart: Int, xEnd: Int, yEnd: Int, duration: String?, delta: Int?) throws {
        let actualUDID = try ensureUDID(udid)
        var args = ["ui", "swipe", "--udid", actualUDID]
        if let duration {
            args += ["--duration", duration]
        }
        if let delta {
            args += ["--delta", String(delta)]
        }
        args += ["--json", "--", String(xStart), String(yStart), String(xEnd), String(yEnd)]
        _ = try runIDB(args)
    }

    public func describePoint(udid: String?, x: Int, y: Int) throws -> String {
        let actualUDID = try ensureUDID(udid)
        let result = try runIDB(["ui", "describe-point", "--udid", actualUDID, "--json", "--nested", "--", String(x), String(y)])
        return result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public func view(udid: String?, outputPath: String?) throws -> ViewCapture {
        let actualUDID = try ensureUDID(udid)
        let description = try describeAll(udid: actualUDID)
        let screenSize = try parseScreenSize(from: description)

        let root = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true).appendingPathComponent("ios-simulator-view", isDirectory: true)
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        let rawPNG = root.appendingPathComponent("view-\(UUID().uuidString)-raw.png")
        let defaultOutput = root.appendingPathComponent("view-\(UUID().uuidString).jpg")
        let finalOutput = outputPath.map { Paths.resolveOutputPath($0, defaultDirectory: Paths.defaultOutputDirectory(environment: environment), fileManager: fileManager) } ?? defaultOutput
        try fileManager.createDirectory(at: finalOutput.deletingLastPathComponent(), withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: rawPNG) }

        _ = try runSimctl(["io", actualUDID, "screenshot", "--type=png", "--", rawPNG.path])
        _ = try runner.run(CommandInvocation(
            executable: "/usr/bin/sips",
            arguments: ["-z", String(screenSize.height), String(screenSize.width), "-s", "format", "jpeg", "-s", "formatOptions", "80", rawPNG.path, "--out", finalOutput.path]
        ))
        return ViewCapture(path: finalOutput.path, width: screenSize.width, height: screenSize.height)
    }

    public func screenshot(udid: String?, outputPath: String, type: String?, display: String?, mask: String?) throws -> String {
        let actualUDID = try ensureUDID(udid)
        let resolved = Paths.resolveOutputPath(outputPath, defaultDirectory: Paths.defaultOutputDirectory(environment: environment), fileManager: fileManager)
        try fileManager.createDirectory(at: resolved.deletingLastPathComponent(), withIntermediateDirectories: true)

        var args = ["io", actualUDID, "screenshot"]
        if let type { args.append("--type=\(type)") }
        if let display { args.append("--display=\(display)") }
        if let mask { args.append("--mask=\(mask)") }
        args += ["--", resolved.path]
        let result = try runSimctl(args)
        let message = ([result.stderr, result.stdout].first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ?? "Wrote screenshot to \(resolved.path)")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return message
    }

    public func recordVideo(udid: String?, outputPath: String?, codec: String?, display: String?, mask: String?, force: Bool) throws -> RecordingState {
        let actualUDID = try ensureUDID(udid)
        let defaultName = "simulator_recording_\(Int(Date().timeIntervalSince1970)).mp4"
        let output = Paths.resolveOutputPath(outputPath ?? defaultName, defaultDirectory: Paths.defaultOutputDirectory(environment: environment), fileManager: fileManager)
        try fileManager.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)

        let stderrURL = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true).appendingPathComponent("ios-simulator-record-\(UUID().uuidString).log")
        var args = ["simctl", "io", actualUDID, "recordVideo"]
        if let codec { args.append("--codec=\(codec)") }
        if let display { args.append("--display=\(display)") }
        if let mask { args.append("--mask=\(mask)") }
        if force { args.append("--force") }
        args += ["--", output.path]

        let launched = try runner.launchDetached(CommandInvocation(executable: "/usr/bin/xcrun", arguments: args), stdoutURL: nil, stderrURL: stderrURL)
        let state = RecordingState(processIdentifier: launched.processIdentifier, outputPath: output.path, stderrPath: stderrURL.path)
        try recordingStateStore.save(state)

        sleep(recordingStartupDelay)
        if !runner.isProcessRunning(launched.processIdentifier) {
            let log = (try? String(contentsOf: stderrURL))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            try? recordingStateStore.clear()
            throw CLIError.invalidResponse(log.isEmpty ? "simctl recordVideo exited before the recording started." : log)
        }

        return state
    }

    public func stopRecording() throws -> RecordingState {
        let state = try recordingStateStore.load()
        guard runner.isProcessRunning(state.processIdentifier) else {
            try recordingStateStore.clear()
            throw CLIError.staleRecordingState("Recording process \(state.processIdentifier) is no longer running.")
        }

        try runner.terminate(processIdentifier: state.processIdentifier, signal: SIGINT)
        let deadline = Date().addingTimeInterval(recordingStopTimeout)
        while runner.isProcessRunning(state.processIdentifier) && Date() < deadline {
            sleep(0.2)
        }
        // Leave the state file in place on failure so the caller can retry stop-recording
        // against the same process instead of losing the only precise handle we have.
        guard !runner.isProcessRunning(state.processIdentifier) else {
            throw CLIError.invalidResponse("Recording process \(state.processIdentifier) did not exit after SIGINT. Retry `ios-simulator stop-recording` or terminate it manually.")
        }
        try recordingStateStore.clear()
        return state
    }

    public func installApp(udid: String?, appPath: String) throws -> URL {
        let actualUDID = try ensureUDID(udid)
        let absolute = URL(fileURLWithPath: Paths.expandTilde(in: appPath))
        let resolved = absolute.path.hasPrefix("/") ? absolute : URL(fileURLWithPath: fileManager.currentDirectoryPath).appendingPathComponent(appPath)
        guard fileManager.fileExists(atPath: resolved.path) else {
            throw CLIError.missingFile(resolved.path)
        }
        _ = try runSimctl(["install", actualUDID, resolved.path])
        return resolved
    }

    public func launchApp(udid: String?, bundleIdentifier: String, terminateRunning: Bool) throws -> Int? {
        let actualUDID = try ensureUDID(udid)
        var args = ["simctl", "launch"]
        if terminateRunning {
            args.append("--terminate-running-process")
        }
        args += [actualUDID, bundleIdentifier]
        let result = try runner.run(CommandInvocation(executable: "/usr/bin/xcrun", arguments: args))
        let output = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        if let match = output.range(of: #"\b(\d+)\s*$"#, options: .regularExpression),
           let pid = Int(output[match].trimmingCharacters(in: .whitespacesAndNewlines)) {
            return pid
        }
        return nil
    }

    private func runIDB(_ arguments: [String]) throws -> CommandResult {
        let executable = Paths.idbExecutable(environment: environment)
        return try runner.run(CommandInvocation(executable: executable, arguments: arguments))
    }

    private func runSimctl(_ arguments: [String]) throws -> CommandResult {
        try runner.run(CommandInvocation(executable: "/usr/bin/xcrun", arguments: ["simctl"] + arguments))
    }

    private func parseScreenSize(from rawJSON: String) throws -> (width: Int, height: Int) {
        let data = Data(rawJSON.utf8)
        guard
            let object = try JSONSerialization.jsonObject(with: data) as? [[String: Any]],
            let frame = object.first?["frame"] as? [String: Any],
            let width = (frame["width"] as? NSNumber)?.intValue,
            let height = (frame["height"] as? NSNumber)?.intValue
        else {
            throw CLIError.invalidResponse("Could not determine screen dimensions from describe-all output.")
        }
        return (width, height)
    }
}
