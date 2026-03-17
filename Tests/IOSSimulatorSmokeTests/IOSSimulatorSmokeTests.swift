import Foundation
import XCTest
import IOSSimulatorCore

final class SmokeFixtureEndToEndTests: XCTestCase {
    func testFixtureAppRoundTrip() throws {
        guard ProcessInfo.processInfo.environment["IOS_SIMULATOR_RUN_SMOKE_TESTS"] == "1" else {
            throw XCTSkip("Set IOS_SIMULATOR_RUN_SMOKE_TESTS=1 to enable simulator smoke tests.")
        }

        let executable = productsDirectory.appendingPathComponent("ios-simulator")
        guard let appPath = ProcessInfo.processInfo.environment["IOS_SIMULATOR_FIXTURE_APP_PATH"], !appPath.isEmpty else {
            throw XCTSkip("Set IOS_SIMULATOR_FIXTURE_APP_PATH to a built SmokeFixture.app before running smoke tests.")
        }
        let workDir = FileManager.default.temporaryDirectory.appendingPathComponent("ios-simulator-smoke-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: workDir) }

        let doctor = try run(executable: executable.path, arguments: ["doctor", "--json"])
        let doctorObject = try json(from: doctor.stdout)
        let doctorOK = doctorObject["ok"] as? Bool ?? false
        XCTAssertTrue(doctorOK, "doctor failed: \(doctor.stdout)\n\(doctor.stderr)")

        let udid = try selectSimulatorUDID()
        try run(executable: "/usr/bin/xcrun", arguments: ["simctl", "boot", udid], allowFailure: true)
        _ = try run(executable: "/usr/bin/xcrun", arguments: ["simctl", "bootstatus", udid, "-b"])
        XCTAssertTrue(FileManager.default.fileExists(atPath: appPath), "Expected built fixture app at \(appPath)")

        _ = try run(executable: executable.path, arguments: ["install-app", "--udid", udid, appPath])
        let launch = try run(executable: executable.path, arguments: ["launch-app", "--udid", udid, "--json", "--terminate-running", "com.vincentriemer.iossimulatorcli.SmokeFixture"])
        let launchObject = try json(from: launch.stdout)
        XCTAssertNotNil((launchObject["details"] as? [String: Any])?["pid"] as? NSNumber)
        Thread.sleep(forTimeInterval: 2.0)

        let initialDescription = try describeAll(executable: executable.path, udid: udid)
        XCTAssertTrue(initialDescription.raw.contains("Smoke Test Fixture"))
        XCTAssertTrue(initialDescription.raw.contains("Tap Me"))

        let tapFrame = try XCTUnwrap(initialDescription.findFrame(containingAnyOf: ["fixture.tap", "Tap Me"]))
        let inputFrame = try XCTUnwrap(initialDescription.findFrame(containingAnyOf: ["fixture.input", "Fixture Input"]))
        let tapX = Int(tapFrame.midX.rounded())
        let tapY = Int(tapFrame.midY.rounded())
        let inputX = Int(inputFrame.midX.rounded())
        let inputY = Int(inputFrame.midY.rounded())

        let describedPoint = try run(executable: executable.path, arguments: ["describe-point", "--udid", udid, "--json", "\(tapX)", "\(tapY)"])
        XCTAssertTrue(describedPoint.stdout.contains("Tap Me"))

        _ = try run(executable: executable.path, arguments: ["tap", "--udid", udid, "\(inputX)", "\(inputY)"])
        Thread.sleep(forTimeInterval: 0.5)
        _ = try run(executable: executable.path, arguments: ["type", "--udid", udid, "Codex"])
        Thread.sleep(forTimeInterval: 0.5)

        _ = try run(executable: executable.path, arguments: ["tap", "--udid", udid, "\(tapX)", "\(tapY)"])
        Thread.sleep(forTimeInterval: 0.5)

        let tappedDescription = try describeAll(executable: executable.path, udid: udid)
        XCTAssertTrue(tappedDescription.raw.contains("Tapped"))
        XCTAssertTrue(tappedDescription.raw.contains("Codex"))

        _ = try run(executable: executable.path, arguments: ["swipe", "--udid", udid, "\(tapX)", "640", "\(tapX)", "240"])
        Thread.sleep(forTimeInterval: 0.5)

        let swipedDescription = try describeAll(executable: executable.path, udid: udid)
        XCTAssertTrue(swipedDescription.raw.contains("Swiped"))

        let screenshotPath = workDir.appendingPathComponent("smoke.png").path
        _ = try run(executable: executable.path, arguments: ["screenshot", "--udid", udid, screenshotPath])
        XCTAssertTrue(FileManager.default.fileExists(atPath: screenshotPath))

        let viewPath = workDir.appendingPathComponent("view.jpg").path
        _ = try run(executable: executable.path, arguments: ["view", "--udid", udid, "--output-path", viewPath])
        XCTAssertTrue(FileManager.default.fileExists(atPath: viewPath))

        let videoPath = workDir.appendingPathComponent("smoke.mp4").path
        _ = try run(executable: executable.path, arguments: ["record-video", "--udid", udid, "--output-path", videoPath, "--force"])
        Thread.sleep(forTimeInterval: 2.0)
        _ = try run(executable: executable.path, arguments: ["stop-recording"])
        Thread.sleep(forTimeInterval: 1.0)
        let attributes = try FileManager.default.attributesOfItem(atPath: videoPath)
        let size = (attributes[.size] as? NSNumber)?.intValue ?? 0
        XCTAssertGreaterThan(size, 0)
    }

    private func selectSimulatorUDID() throws -> String {
        let result = try run(executable: Paths.idbExecutable(environment: EnvironmentValues()), arguments: ["list-targets", "--json"])
        let lines = result.stdout.split(separator: "\n")
        let targets = try lines.map { line -> [String: Any] in
            let data = Data(line.utf8)
            return try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        }
        if let booted = targets.first(where: { ($0["state"] as? String) == "Booted" }), let udid = booted["udid"] as? String {
            return udid
        }
        if let firstPhone = targets.first(where: { ($0["name"] as? String)?.contains("iPhone") == true }), let udid = firstPhone["udid"] as? String {
            return udid
        }
        throw XCTSkip("No iPhone simulator was available for smoke tests.")
    }

    private func describeAll(executable: String, udid: String) throws -> AccessibilityDump {
        let result = try run(executable: executable, arguments: ["describe-all", "--udid", udid, "--json"])
        let object = try json(from: result.stdout)
        guard let data = object["data"] as? [[String: Any]] else {
            XCTFail("Unexpected describe-all output: \(result.stdout)")
            return AccessibilityDump(raw: result.stdout, nodes: [])
        }
        return AccessibilityDump(raw: result.stdout, nodes: data)
    }

    @discardableResult
    private func run(executable: String, arguments: [String], allowFailure: Bool = false) throws -> (stdout: String, stderr: String, status: Int32) {
        let process = Process()
        let stdout = Pipe()
        let stderr = Pipe()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardOutput = stdout
        process.standardError = stderr
        try process.run()
        process.waitUntilExit()
        let stdoutString = String(data: stdout.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        let stderrString = String(data: stderr.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        if !allowFailure, process.terminationStatus != 0 {
            XCTFail("Command failed: \(executable) \(arguments.joined(separator: " "))\nstdout:\n\(stdoutString)\nstderr:\n\(stderrString)")
        }
        return (stdoutString, stderrString, process.terminationStatus)
    }

    private func json(from string: String) throws -> [String: Any] {
        let data = Data(string.utf8)
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }
}

private extension XCTestCase {
    var productsDirectory: URL {
        #if os(macOS)
        for bundle in Bundle.allBundles where bundle.bundlePath.hasSuffix(".xctest") {
            return bundle.bundleURL.deletingLastPathComponent()
        }
        #endif
        fatalError("Unable to locate products directory.")
    }
}

private struct AccessibilityDump {
    let raw: String
    let nodes: [[String: Any]]

    func findFrame(containingAnyOf matches: [String]) -> CGRect? {
        for node in flatten(nodes: nodes) {
            let values = node.values.compactMap { $0 as? String }
            if values.contains(where: { value in matches.contains(where: value.contains) }) {
                if let frame = node["frame"] as? [String: Any],
                   let x = (frame["x"] as? NSNumber)?.doubleValue,
                   let y = (frame["y"] as? NSNumber)?.doubleValue,
                   let width = (frame["width"] as? NSNumber)?.doubleValue,
                   let height = (frame["height"] as? NSNumber)?.doubleValue {
                    return CGRect(x: x, y: y, width: width, height: height)
                }
            }
        }
        return nil
    }

    private func flatten(nodes: [[String: Any]]) -> [[String: Any]] {
        var output: [[String: Any]] = []
        for node in nodes {
            output.append(node)
            if let children = node["children"] as? [[String: Any]] {
                output.append(contentsOf: flatten(nodes: children))
            }
        }
        return output
    }
}
