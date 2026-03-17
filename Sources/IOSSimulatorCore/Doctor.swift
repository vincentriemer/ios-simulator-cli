import Foundation

public struct DoctorService {
    private let fileManager: FileManager
    private let environment: EnvironmentValues
    private let runner: ProcessRunning

    public init(fileManager: FileManager = .default, environment: EnvironmentValues, runner: ProcessRunning) {
        self.fileManager = fileManager
        self.environment = environment
        self.runner = runner
    }

    public func runChecks() -> DoctorReport {
        var checks: [DoctorCheck] = []
        #if os(macOS)
        checks.append(DoctorCheck(name: "Platform", status: .pass, message: "macOS detected."))
        #else
        checks.append(DoctorCheck(name: "Platform", status: .fail, message: "This CLI only supports macOS.", remediation: "Run ios-simulator on macOS with Xcode installed."))
        return DoctorReport(ok: false, checks: checks)
        #endif

        let xcodeSelect = runCheck(name: "Xcode selection", remediation: "Install Xcode and run `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`.") {
            let result = try runner.run(CommandInvocation(executable: "/usr/bin/xcode-select", arguments: ["-p"]))
            let path = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            return path.isEmpty
                ? DoctorCheck(name: "Xcode selection", status: .fail, message: "xcode-select did not return a developer directory.", remediation: "Run `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`.")
                : DoctorCheck(name: "Xcode selection", status: .pass, message: path)
        }
        checks.append(xcodeSelect)

        checks.append(runCheck(name: "xcrun", remediation: "Install Xcode command line tools and verify `/usr/bin/xcrun` is available.") {
            let result = try runner.run(CommandInvocation(executable: "/usr/bin/xcrun", arguments: ["--find", "simctl"]))
            let path = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            return DoctorCheck(name: "xcrun", status: .pass, message: "Resolved simctl at \(path)")
        })

        checks.append(runCheck(name: "CoreSimulator", remediation: "Restart the Simulator app, run `xcrun simctl shutdown all`, then retry. If it still fails, restart CoreSimulatorService or relaunch Xcode.") {
            let result = try runner.run(CommandInvocation(executable: "/usr/bin/xcrun", arguments: ["simctl", "list", "devices"]))
            let output = result.stdout + result.stderr
            if output.contains("Connection invalid") || output.contains("Connection refused") {
                return DoctorCheck(name: "CoreSimulator", status: .fail, message: "CoreSimulatorService is not healthy.", remediation: "Restart the Simulator app or Xcode, then run `xcrun simctl list devices` until it succeeds.")
            }
            return DoctorCheck(name: "CoreSimulator", status: .pass, message: "simctl can enumerate devices.")
        })

        checks.append(runCheck(name: "Simulator runtimes", remediation: "Install an iOS Simulator runtime from Xcode > Settings > Components.") {
            let result = try runner.run(CommandInvocation(executable: "/usr/bin/xcrun", arguments: ["simctl", "list", "devices"]))
            let output = result.stdout
            if output.contains("-- iOS ") {
                return DoctorCheck(name: "Simulator runtimes", status: .pass, message: "At least one iOS runtime is installed.")
            }
            return DoctorCheck(name: "Simulator runtimes", status: .fail, message: "No iOS runtimes were listed.", remediation: "Install an iOS runtime in Xcode > Settings > Components.")
        })

        checks.append(runCheck(name: "Booted simulator", remediation: "Boot a simulator with `open -a Simulator` or `xcrun simctl boot <UDID>` before using commands that default to the booted target.") {
            let result = try runner.run(CommandInvocation(executable: "/usr/bin/xcrun", arguments: ["simctl", "list", "devices"]))
            let output = result.stdout
            if output.contains("(Booted)") {
                return DoctorCheck(name: "Booted simulator", status: .pass, message: "A simulator is currently booted.")
            }
            return DoctorCheck(name: "Booted simulator", status: .warn, message: "No booted simulator detected.", remediation: "Boot a simulator before using commands without `--udid`.")
        })

        checks.append(runCheck(name: "sips", remediation: "Ensure `/usr/bin/sips` is available. It is required for the `view` command to compress screenshots.") {
            _ = try runner.run(CommandInvocation(executable: "/usr/bin/sips", arguments: ["--help"]))
            return DoctorCheck(name: "sips", status: .pass, message: "sips is available.")
        })

        checks.append(runCheck(name: "idb", remediation: "Install fb-idb and ensure it is in PATH, or set `IOS_SIMULATOR_IDB_PATH`. See TROUBLESHOOTING guidance in the README.") {
            let idbPath = Paths.idbExecutable(environment: environment)
            let invocation = CommandInvocation(executable: idbPath, arguments: ["list-targets", "--json"])
            let result = try runner.run(invocation)
            return DoctorCheck(name: "idb", status: .pass, message: "idb is available and listed \(result.stdout.split(separator: "\n").count) targets.")
        })

        checks.append(runCheck(name: "Default output directory", remediation: "Set `IOS_SIMULATOR_DEFAULT_OUTPUT_DIR` to a writable directory or use an absolute output path.") {
            let directory = URL(fileURLWithPath: Paths.defaultOutputDirectory(environment: environment), isDirectory: true)
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            let probe = directory.appendingPathComponent(".ios-simulator-doctor-\(UUID().uuidString)")
            fileManager.createFile(atPath: probe.path, contents: Data())
            try fileManager.removeItem(at: probe)
            return DoctorCheck(name: "Default output directory", status: .pass, message: directory.path)
        })

        let ok = checks.allSatisfy { $0.status != .fail }
        return DoctorReport(ok: ok, checks: checks)
    }

    private func runCheck(name: String, remediation: String, block: () throws -> DoctorCheck) -> DoctorCheck {
        do {
            return try block()
        } catch {
            return DoctorCheck(name: name, status: .fail, message: error.localizedDescription, remediation: remediation)
        }
    }
}
