import ArgumentParser
import Foundation

private enum CLIContext {
    static func makeService() -> SimulatorService {
        SimulatorService(environment: EnvironmentValues(), runner: LiveProcessRunner())
    }
}

public struct IOSSimulatorCLI: ParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "ios-simulator",
        abstract: "CLI tools for interacting with the iOS Simulator.",
        subcommands: [
            DoctorCommand.self,
            BootedIDCommand.self,
            OpenCommand.self,
            DescribeAllCommand.self,
            TapCommand.self,
            TypeCommand.self,
            SwipeCommand.self,
            DescribePointCommand.self,
            ViewCommand.self,
            ScreenshotCommand.self,
            RecordVideoCommand.self,
            StopRecordingCommand.self,
            InstallAppCommand.self,
            LaunchAppCommand.self,
        ]
    )

    public init() {}
}

struct JSONFlag: ParsableArguments {
    @Flag(name: .long, help: "Emit machine-readable JSON output.")
    var json = false
}

struct TargetOptions: ParsableArguments {
    @Option(name: .long, help: "Simulator UDID. Defaults to the currently booted simulator.")
    var udid: String?
}

public struct DoctorCommand: ParsableCommand {
    public static let configuration = CommandConfiguration(commandName: "doctor", abstract: "Verify local simulator prerequisites and print remediation steps.")
    @OptionGroup var output: JSONFlag

    public init() {}

    public mutating func run() throws {
        let report = CLIContext.makeService().doctor()
        var io = CommandIO()
        try OutputRenderer.printDoctor(io: &io, json: output.json, report: report)
        if !report.ok {
            throw ExitCode.failure
        }
    }
}

public struct BootedIDCommand: ParsableCommand {
    public static let configuration = CommandConfiguration(commandName: "booted-id", abstract: "Print the currently booted simulator identifier.")
    @OptionGroup var output: JSONFlag

    public init() {}

    public mutating func run() throws {
        let device = try CLIContext.makeService().bootedDevice()
        var io = CommandIO()
        try OutputRenderer.printAction(io: &io, json: output.json, message: "Booted Simulator: \(device.name)", details: ["udid": JSONValue(.string(device.udid))])
    }
}

public struct OpenCommand: ParsableCommand {
    public static let configuration = CommandConfiguration(commandName: "open", abstract: "Open Simulator.app.")
    @OptionGroup var output: JSONFlag

    public init() {}

    public mutating func run() throws {
        try CLIContext.makeService().openSimulator()
        var io = CommandIO()
        try OutputRenderer.printAction(io: &io, json: output.json, message: "Simulator.app opened successfully")
    }
}

public struct DescribeAllCommand: ParsableCommand {
    public static let configuration = CommandConfiguration(commandName: "describe-all", abstract: "Describe accessibility information for the full screen.")
    @OptionGroup var target: TargetOptions
    @OptionGroup var output: JSONFlag

    public init() {}

    public mutating func run() throws {
        let raw = try CLIContext.makeService().describeAll(udid: target.udid)
        var io = CommandIO()
        try OutputRenderer.printRawJSON(io: &io, jsonMode: output.json, rawJSON: raw)
    }
}

public struct TapCommand: ParsableCommand {
    public static let configuration = CommandConfiguration(commandName: "tap", abstract: "Tap on the simulator screen.")
    @OptionGroup var target: TargetOptions
    @OptionGroup var output: JSONFlag
    @Option(name: .long, help: "Optional press duration in seconds.")
    var duration: String?
    @Argument(help: "The x-coordinate.")
    var x: Int
    @Argument(help: "The y-coordinate.")
    var y: Int

    public init() {}

    public mutating func run() throws {
        try CLIContext.makeService().tap(udid: target.udid, x: x, y: y, duration: duration)
        var io = CommandIO()
        try OutputRenderer.printAction(io: &io, json: output.json, message: "Tapped successfully")
    }
}

public struct TypeCommand: ParsableCommand {
    public static let configuration = CommandConfiguration(commandName: "type", abstract: "Type text into the simulator.")
    @OptionGroup var target: TargetOptions
    @OptionGroup var output: JSONFlag
    @Argument(help: "ASCII text to input.")
    var text: String

    public init() {}

    public mutating func run() throws {
        try CLIContext.makeService().typeText(udid: target.udid, text: text)
        var io = CommandIO()
        try OutputRenderer.printAction(io: &io, json: output.json, message: "Typed successfully")
    }
}

public struct SwipeCommand: ParsableCommand {
    public static let configuration = CommandConfiguration(commandName: "swipe", abstract: "Swipe across the simulator screen.")
    @OptionGroup var target: TargetOptions
    @OptionGroup var output: JSONFlag
    @Option(name: .long, help: "Swipe duration in seconds.")
    var duration: String?
    @Option(name: .long, help: "Distance in pixels between touch points.")
    var delta: Int?
    @Argument(help: "The start x-coordinate.")
    var xStart: Int
    @Argument(help: "The start y-coordinate.")
    var yStart: Int
    @Argument(help: "The end x-coordinate.")
    var xEnd: Int
    @Argument(help: "The end y-coordinate.")
    var yEnd: Int

    public init() {}

    public mutating func run() throws {
        try CLIContext.makeService().swipe(udid: target.udid, xStart: xStart, yStart: yStart, xEnd: xEnd, yEnd: yEnd, duration: duration, delta: delta)
        var io = CommandIO()
        try OutputRenderer.printAction(io: &io, json: output.json, message: "Swiped successfully")
    }
}

public struct DescribePointCommand: ParsableCommand {
    public static let configuration = CommandConfiguration(commandName: "describe-point", abstract: "Describe the element at a screen coordinate.")
    @OptionGroup var target: TargetOptions
    @OptionGroup var output: JSONFlag
    @Argument(help: "The x-coordinate.")
    var x: Int
    @Argument(help: "The y-coordinate.")
    var y: Int

    public init() {}

    public mutating func run() throws {
        let raw = try CLIContext.makeService().describePoint(udid: target.udid, x: x, y: y)
        var io = CommandIO()
        try OutputRenderer.printRawJSON(io: &io, jsonMode: output.json, rawJSON: raw)
    }
}

public struct ViewCommand: ParsableCommand {
    public static let configuration = CommandConfiguration(commandName: "view", abstract: "Capture a compressed view image and return its file path.")
    @OptionGroup var target: TargetOptions
    @OptionGroup var output: JSONFlag
    @Option(name: .long, help: "Optional output path for the compressed JPEG.")
    var outputPath: String?

    public init() {}

    public mutating func run() throws {
        let capture = try CLIContext.makeService().view(udid: target.udid, outputPath: outputPath)
        var io = CommandIO()
        try OutputRenderer.printAction(
            io: &io,
            json: output.json,
            message: "View captured",
            details: [
                "path": JSONValue(.string(capture.path)),
                "width": JSONValue(.integer(capture.width)),
                "height": JSONValue(.integer(capture.height)),
            ]
        )
    }
}

public struct ScreenshotCommand: ParsableCommand {
    public static let configuration = CommandConfiguration(commandName: "screenshot", abstract: "Take a screenshot with simctl.")
    @OptionGroup var target: TargetOptions
    @OptionGroup var output: JSONFlag
    @Option(name: .long, help: "Image format: png, tiff, bmp, gif, or jpeg.")
    var type: String?
    @Option(name: .long, help: "Display to capture: internal or external.")
    var display: String?
    @Option(name: .long, help: "Mask behavior: ignored, alpha, or black.")
    var mask: String?
    @Argument(help: "Output path for the screenshot.")
    var outputPath: String

    public init() {}

    public mutating func run() throws {
        let message = try CLIContext.makeService().screenshot(udid: target.udid, outputPath: outputPath, type: type, display: display, mask: mask)
        var io = CommandIO()
        try OutputRenderer.printAction(io: &io, json: output.json, message: message)
    }
}

public struct RecordVideoCommand: ParsableCommand {
    public static let configuration = CommandConfiguration(commandName: "record-video", abstract: "Start recording a simulator screen capture.")
    @OptionGroup var target: TargetOptions
    @OptionGroup var output: JSONFlag
    @Option(name: .long, help: "Optional output path for the recording.")
    var outputPath: String?
    @Option(name: .long, help: "Codec: h264 or hevc.")
    var codec: String?
    @Option(name: .long, help: "Display to capture: internal or external.")
    var display: String?
    @Option(name: .long, help: "Mask behavior: ignored, alpha, or black.")
    var mask: String?
    @Flag(name: .long, help: "Overwrite the output file if it already exists.")
    var force = false

    public init() {}

    public mutating func run() throws {
        let state = try CLIContext.makeService().recordVideo(udid: target.udid, outputPath: outputPath, codec: codec, display: display, mask: mask, force: force)
        var io = CommandIO()
        try OutputRenderer.printAction(
            io: &io,
            json: output.json,
            message: "Recording started. Run `ios-simulator stop-recording` to finalize the video.",
            details: [
                "outputPath": JSONValue(.string(state.outputPath)),
                "pid": JSONValue(.integer(Int(state.processIdentifier))),
            ]
        )
    }
}

public struct StopRecordingCommand: ParsableCommand {
    public static let configuration = CommandConfiguration(commandName: "stop-recording", abstract: "Stop the active recording started by record-video.")
    @OptionGroup var output: JSONFlag

    public init() {}

    public mutating func run() throws {
        let state = try CLIContext.makeService().stopRecording()
        var io = CommandIO()
        try OutputRenderer.printAction(io: &io, json: output.json, message: "Recording stopped successfully.", details: ["outputPath": JSONValue(.string(state.outputPath))])
    }
}

public struct InstallAppCommand: ParsableCommand {
    public static let configuration = CommandConfiguration(commandName: "install-app", abstract: "Install an .app or .ipa on the simulator.")
    @OptionGroup var target: TargetOptions
    @OptionGroup var output: JSONFlag
    @Argument(help: "Path to the .app or .ipa.")
    var appPath: String

    public init() {}

    public mutating func run() throws {
        let url = try CLIContext.makeService().installApp(udid: target.udid, appPath: appPath)
        var io = CommandIO()
        try OutputRenderer.printAction(io: &io, json: output.json, message: "App installed successfully.", details: ["path": JSONValue(.string(url.path))])
    }
}

public struct LaunchAppCommand: ParsableCommand {
    public static let configuration = CommandConfiguration(commandName: "launch-app", abstract: "Launch an installed app by bundle identifier.")
    @OptionGroup var target: TargetOptions
    @OptionGroup var output: JSONFlag
    @Flag(name: .long, help: "Terminate the app first if it is already running.")
    var terminateRunning = false
    @Argument(help: "The bundle identifier to launch.")
    var bundleIdentifier: String

    public init() {}

    public mutating func run() throws {
        let pid = try CLIContext.makeService().launchApp(udid: target.udid, bundleIdentifier: bundleIdentifier, terminateRunning: terminateRunning)
        var io = CommandIO()
        var details: [String: JSONValue] = [:]
        if let pid {
            details["pid"] = JSONValue(.integer(pid))
        }
        try OutputRenderer.printAction(io: &io, json: output.json, message: "App launched successfully.", details: details)
    }
}
