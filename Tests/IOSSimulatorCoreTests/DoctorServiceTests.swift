import Foundation
import XCTest
@testable import IOSSimulatorCore

final class DoctorServiceTests: XCTestCase {
    func testDoctorFailsWhenCoreSimulatorIsUnhealthy() throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let runner = FakeProcessRunner()
        let environment = EnvironmentValues(values: [
            "IOS_SIMULATOR_DEFAULT_OUTPUT_DIR": tempDir.path,
        ])
        enqueueHealthyChecks(runner: runner, environment: environment, devicesOutput: "Connection invalid\n")

        let report = DoctorService(environment: environment, runner: runner).runChecks()

        XCTAssertFalse(report.ok)
        let check = try XCTUnwrap(report.checks.first(where: { $0.name == "CoreSimulator" }))
        XCTAssertEqual(check.status, .fail)
        XCTAssertTrue(check.message.contains("not healthy"))
        XCTAssertTrue(check.remediation?.contains("Restart") == true)
    }

    func testDoctorFailsWhenNoRuntimesAreInstalled() throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let runner = FakeProcessRunner()
        let environment = EnvironmentValues(values: [
            "IOS_SIMULATOR_DEFAULT_OUTPUT_DIR": tempDir.path,
        ])
        enqueueHealthyChecks(runner: runner, environment: environment, devicesOutput: "== Devices ==\n")

        let report = DoctorService(environment: environment, runner: runner).runChecks()

        XCTAssertFalse(report.ok)
        let runtimes = try XCTUnwrap(report.checks.first(where: { $0.name == "Simulator runtimes" }))
        XCTAssertEqual(runtimes.status, .fail)
        XCTAssertTrue(runtimes.message.contains("No iOS runtimes"))
        let booted = try XCTUnwrap(report.checks.first(where: { $0.name == "Booted simulator" }))
        XCTAssertEqual(booted.status, .warn)
    }

    func testDoctorFailsWhenIDBIsMissing() throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let runner = FakeProcessRunner()
        let environment = EnvironmentValues(values: [
            "IOS_SIMULATOR_DEFAULT_OUTPUT_DIR": tempDir.path,
            "IOS_SIMULATOR_IDB_PATH": "/opt/homebrew/bin/idb",
        ])
        enqueueHealthyChecks(runner: runner, environment: environment)
        runner.enqueue(
            "/opt/homebrew/bin/idb",
            ["list-targets", "--json"],
            result: .failure(CLIError.invalidResponse("No such file or directory"))
        )

        let report = DoctorService(environment: environment, runner: runner).runChecks()

        XCTAssertFalse(report.ok)
        let check = try XCTUnwrap(report.checks.first(where: { $0.name == "idb" }))
        XCTAssertEqual(check.status, .fail)
        XCTAssertTrue(check.message.contains("No such file or directory"))
        XCTAssertTrue(check.remediation?.contains("IOS_SIMULATOR_IDB_PATH") == true)
    }

    func testDoctorFailsWhenDefaultOutputDirectoryIsUnwritable() throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let blockingFile = tempDir.appendingPathComponent("not-a-directory")
        FileManager.default.createFile(atPath: blockingFile.path, contents: Data())

        let runner = FakeProcessRunner()
        let environment = EnvironmentValues(values: [
            "IOS_SIMULATOR_DEFAULT_OUTPUT_DIR": blockingFile.path,
        ])
        enqueueHealthyChecks(runner: runner, environment: environment)

        let report = DoctorService(environment: environment, runner: runner).runChecks()

        XCTAssertFalse(report.ok)
        let check = try XCTUnwrap(report.checks.first(where: { $0.name == "Default output directory" }))
        XCTAssertEqual(check.status, .fail)
        XCTAssertTrue(check.remediation?.contains("IOS_SIMULATOR_DEFAULT_OUTPUT_DIR") == true)
    }

    private func enqueueHealthyChecks(
        runner: FakeProcessRunner,
        environment: EnvironmentValues,
        devicesOutput: String = """
        == Devices ==
        -- iOS 26.3 --
            iPhone 17 Pro (2A548801-C2E4-425F-835B-D1144392D269) (Booted)
        """
    ) {
        runner.enqueue(
            "/usr/bin/xcode-select",
            ["-p"],
            result: .success(CommandResult(stdout: "/Applications/Xcode.app/Contents/Developer\n", stderr: "", exitCode: 0))
        )
        runner.enqueue(
            "/usr/bin/xcrun",
            ["--find", "simctl"],
            result: .success(CommandResult(stdout: "/Applications/Xcode.app/Contents/Developer/usr/bin/simctl\n", stderr: "", exitCode: 0))
        )
        runner.enqueue(
            "/usr/bin/xcrun",
            ["simctl", "list", "devices"],
            result: .success(CommandResult(stdout: devicesOutput, stderr: "", exitCode: 0))
        )
        runner.enqueue(
            "/usr/bin/sips",
            ["--help"],
            result: .success(CommandResult(stdout: "sips", stderr: "", exitCode: 0))
        )
        let idbPath = Paths.idbExecutable(environment: environment)
        runner.enqueue(
            idbPath,
            ["list-targets", "--json"],
            result: .success(CommandResult(stdout: "{\"udid\":\"2A548801-C2E4-425F-835B-D1144392D269\"}\n", stderr: "", exitCode: 0))
        )
    }

    private func makeTempDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
