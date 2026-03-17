import Foundation
import XCTest

final class CLIHelpTests: XCTestCase {
    func testRootHelpIncludesDoctorAndRecordVideo() throws {
        let executable = productsDirectory.appendingPathComponent("ios-simulator")
        let process = Process()
        let stdout = Pipe()
        process.executableURL = executable
        process.arguments = ["--help"]
        process.standardOutput = stdout
        try process.run()
        process.waitUntilExit()
        let output = String(data: stdout.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        XCTAssertTrue(output.contains("doctor"))
        XCTAssertTrue(output.contains("record-video"))
        XCTAssertTrue(output.contains("launch-app"))
    }
}
