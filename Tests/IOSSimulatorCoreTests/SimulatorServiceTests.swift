import Foundation
import XCTest
@testable import IOSSimulatorCore

final class SimulatorServiceTests: XCTestCase {
    func testBootedDeviceParsesSimctlOutput() throws {
        let runner = FakeProcessRunner()
        runner.enqueue(
            "/usr/bin/xcrun",
            ["simctl", "list", "devices"],
            result: .success(CommandResult(
                stdout: """
                == Devices ==
                -- iOS 26.3 --
                    iPhone 17 Pro (2A548801-C2E4-425F-835B-D1144392D269) (Booted)
                """,
                stderr: "",
                exitCode: 0
            ))
        )

        let service = SimulatorService(environment: EnvironmentValues(values: [:]), runner: runner)
        let device = try service.bootedDevice()
        XCTAssertEqual(device.name, "iPhone 17 Pro")
        XCTAssertEqual(device.udid, "2A548801-C2E4-425F-835B-D1144392D269")
    }

    func testTypeTextRejectsNonASCII() {
        let runner = FakeProcessRunner()
        let service = SimulatorService(environment: EnvironmentValues(values: [:]), runner: runner)
        XCTAssertThrowsError(try service.typeText(udid: "2A548801-C2E4-425F-835B-D1144392D269", text: "héllo")) { error in
            XCTAssertEqual(error.localizedDescription, CLIError.invalidASCIIText.localizedDescription)
        }
    }

    func testInstallAppUsesAbsolutePath() throws {
        let runner = FakeProcessRunner()
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        let app = temp.appendingPathComponent("Fixture.app")
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }

        runner.enqueue(
            "/usr/bin/xcrun",
            ["simctl", "install", "2A548801-C2E4-425F-835B-D1144392D269", app.path],
            result: .success(CommandResult(stdout: "", stderr: "", exitCode: 0))
        )

        let service = SimulatorService(environment: EnvironmentValues(values: [:]), runner: runner)
        _ = try service.installApp(udid: "2A548801-C2E4-425F-835B-D1144392D269", appPath: app.path)

        XCTAssertEqual(runner.invocations.last?.arguments, ["simctl", "install", "2A548801-C2E4-425F-835B-D1144392D269", app.path])
    }

    func testDoctorTreatsMissingBootedDeviceAsWarning() throws {
        let runner = FakeProcessRunner()
        runner.enqueue("/usr/bin/xcode-select", ["-p"], result: .success(CommandResult(stdout: "/Applications/Xcode.app/Contents/Developer\n", stderr: "", exitCode: 0)))
        runner.enqueue("/usr/bin/xcrun", ["--find", "simctl"], result: .success(CommandResult(stdout: "/Applications/Xcode.app/Contents/Developer/usr/bin/simctl\n", stderr: "", exitCode: 0)))
        runner.enqueue("/usr/bin/xcrun", ["simctl", "list", "devices"], result: .success(CommandResult(stdout: "== Devices ==\n-- iOS 26.3 --\n    iPhone 17 (ABCDEF12-3456-7890-ABCD-EF1234567890) (Shutdown)\n", stderr: "", exitCode: 0)))
        runner.enqueue("/usr/bin/sips", ["--help"], result: .success(CommandResult(stdout: "sips", stderr: "", exitCode: 0)))
        let idbPath = Paths.idbExecutable(environment: EnvironmentValues(values: [:]))
        runner.enqueue(idbPath, ["list-targets", "--json"], result: .success(CommandResult(stdout: "{\"name\":\"iPhone 17\"}\n", stderr: "", exitCode: 0)))

        let report = DoctorService(environment: EnvironmentValues(values: [:]), runner: runner).runChecks()
        XCTAssertTrue(report.ok)
        XCTAssertEqual(report.checks.first(where: { $0.name == "Booted simulator" })?.status, .warn)
    }

    func testRecordVideoPersistsState() throws {
        let runner = FakeProcessRunner()
        final class BoxStore: RecordingStateStoring {
            var saved: RecordingState?
            func save(_ state: RecordingState) throws { saved = state }
            func load() throws -> RecordingState { saved! }
            func clear() throws { saved = nil }
        }
        let store = BoxStore()
        let service = SimulatorService(
            environment: EnvironmentValues(values: [:]),
            runner: runner,
            recordingStateStore: store,
            sleep: { _ in },
            recordingStartupDelay: 0
        )
        runner.enqueue(
            "/usr/bin/xcrun",
            ["simctl", "list", "devices"],
            result: .success(CommandResult(
                stdout: """
                == Devices ==
                -- iOS 26.3 --
                    iPhone 17 Pro (2A548801-C2E4-425F-835B-D1144392D269) (Booted)
                """,
                stderr: "",
                exitCode: 0
            ))
        )
        let state = try service.recordVideo(udid: nil, outputPath: "/tmp/out.mp4", codec: nil, display: nil, mask: nil, force: false)
        XCTAssertEqual(state.processIdentifier, 4242)
        XCTAssertEqual(store.saved?.outputPath, "/tmp/out.mp4")
        XCTAssertEqual(runner.launched.last?.arguments, ["simctl", "io", "2A548801-C2E4-425F-835B-D1144392D269", "recordVideo", "--", "/tmp/out.mp4"])
    }

    func testViewCreatesParentDirectoryAndReturnsMetadata() throws {
        let runner = FakeProcessRunner()
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        let nestedOutput = temp.appendingPathComponent("nested/folder/view.jpg")
        let udid = "2A548801-C2E4-425F-835B-D1144392D269"
        let description = """
        [{"frame":{"x":0,"y":0,"width":393,"height":852}}]
        """

        runner.enqueue(Paths.idbExecutable(environment: EnvironmentValues(values: [:])), ["ui", "describe-all", "--udid", udid, "--json", "--nested"], result: .success(CommandResult(stdout: description, stderr: "", exitCode: 0)))
        runner.runHandler = { invocation in
            if invocation.executable == "/usr/bin/xcrun",
               Array(invocation.arguments.prefix(4)) == ["simctl", "io", udid, "screenshot"] {
                return CommandResult(stdout: "", stderr: "", exitCode: 0)
            }
            if invocation.executable == "/usr/bin/sips" {
                return CommandResult(stdout: "", stderr: "", exitCode: 0)
            }
            throw CLIError.invalidResponse("Missing fake result for \(invocation.executable) \(invocation.arguments)")
        }

        let service = SimulatorService(environment: EnvironmentValues(values: [:]), runner: runner)

        let capture = try service.view(udid: udid, outputPath: nestedOutput.path)
        XCTAssertEqual(capture.path, nestedOutput.path)
        XCTAssertEqual(capture.width, 393)
        XCTAssertEqual(capture.height, 852)
        XCTAssertTrue(FileManager.default.fileExists(atPath: nestedOutput.deletingLastPathComponent().path))
        XCTAssertEqual(runner.invocations[0].arguments, ["ui", "describe-all", "--udid", udid, "--json", "--nested"])
        XCTAssertEqual(runner.invocations[1].arguments.prefix(4), ["simctl", "io", udid, "screenshot"])
        XCTAssertEqual(runner.invocations[2].executable, "/usr/bin/sips")
        XCTAssertEqual(runner.invocations[2].arguments.suffix(2), ["--out", nestedOutput.path])
    }

    func testLaunchAppParsesTrailingPIDFromSimctlOutput() throws {
        let runner = FakeProcessRunner()
        let udid = "2A548801-C2E4-425F-835B-D1144392D269"
        runner.enqueue(
            "/usr/bin/xcrun",
            ["simctl", "launch", udid, "com.example.fixture"],
            result: .success(CommandResult(stdout: "com.example.fixture: 2044\n", stderr: "", exitCode: 0))
        )

        let service = SimulatorService(environment: EnvironmentValues(values: [:]), runner: runner)
        let pid = try service.launchApp(udid: udid, bundleIdentifier: "com.example.fixture", terminateRunning: false)
        XCTAssertEqual(pid, 2044)
    }

    func testStopRecordingFailsIfProcessDoesNotExit() throws {
        let runner = FakeProcessRunner()
        runner.removesPIDOnTerminate = false
        let store = InMemoryRecordingStateStore()
        try store.save(RecordingState(processIdentifier: 4242, outputPath: "/tmp/out.mp4", stderrPath: "/tmp/out.log"))
        let service = SimulatorService(
            environment: EnvironmentValues(values: [:]),
            runner: runner,
            recordingStateStore: store,
            sleep: { _ in },
            recordingStopTimeout: 0
        )

        XCTAssertThrowsError(try service.stopRecording()) { error in
            XCTAssertTrue(error.localizedDescription.contains("did not exit after SIGINT"))
        }
        XCTAssertNotNil(store.state, "The persisted state should remain so the user can retry stop-recording.")
    }
}
