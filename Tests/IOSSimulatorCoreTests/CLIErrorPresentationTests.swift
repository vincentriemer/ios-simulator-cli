import XCTest
@testable import IOSSimulatorCore

final class CLIErrorPresentationTests: XCTestCase {
    func testEnvironmentFailureIncludesDoctorHint() {
        let error = CLIError.nonZeroExit(
            CommandInvocation(executable: "/usr/bin/xcrun", arguments: ["simctl", "list", "devices"]),
            CommandResult(stdout: "", stderr: "Connection invalid", exitCode: 1)
        )

        let message = CLIErrorPresentation.message(for: error, isDoctorCommand: false)
        XCTAssertNotNil(message)
        XCTAssertTrue(message?.contains("ios-simulator doctor") == true)
    }

    func testDoctorCommandDoesNotSelfReferenceDoctorHint() {
        let error = CLIError.nonZeroExit(
            CommandInvocation(executable: "/usr/bin/xcrun", arguments: ["simctl", "list", "devices"]),
            CommandResult(stdout: "", stderr: "Connection invalid", exitCode: 1)
        )

        XCTAssertNil(CLIErrorPresentation.message(for: error, isDoctorCommand: true))
    }

    func testValidationFailureDoesNotIncludeDoctorHint() {
        XCTAssertNil(CLIErrorPresentation.message(for: CLIError.invalidASCIIText, isDoctorCommand: false))
    }

    func testMissingBootedSimulatorIncludesDoctorHint() {
        let message = CLIErrorPresentation.message(for: CLIError.missingBootedSimulator, isDoctorCommand: false)
        XCTAssertNotNil(message)
        XCTAssertTrue(message?.contains("ios-simulator doctor") == true)
    }
}
