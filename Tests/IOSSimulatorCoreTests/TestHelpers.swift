import Foundation
import XCTest
@testable import IOSSimulatorCore

final class FakeProcessRunner: ProcessRunning {
    var invocations: [CommandInvocation] = []
    var results: [String: Result<CommandResult, Error>] = [:]
    var launched: [CommandInvocation] = []
    var launchedPID: Int32 = 4242
    var terminated: [(pid: Int32, signal: Int32)] = []
    var runningPIDs: Set<Int32> = [4242]
    var removesPIDOnTerminate = true
    var runHandler: ((CommandInvocation) throws -> CommandResult)?

    func enqueue(_ executable: String, _ arguments: [String], result: Result<CommandResult, Error>) {
        results["\(executable)|\(arguments.joined(separator: "\u{1F}") )"] = result
    }

    func run(_ invocation: CommandInvocation) throws -> CommandResult {
        invocations.append(invocation)
        let key = "\(invocation.executable)|\(invocation.arguments.joined(separator: "\u{1F}") )"
        guard let result = results[key] else {
            if let runHandler {
                return try runHandler(invocation)
            }
            throw CLIError.invalidResponse("Missing fake result for \(key)")
        }
        return try result.get()
    }

    func launchDetached(_ invocation: CommandInvocation, stdoutURL: URL?, stderrURL: URL?) throws -> LaunchedProcess {
        launched.append(invocation)
        return LaunchedProcess(processIdentifier: launchedPID)
    }

    func terminate(processIdentifier: Int32, signal: Int32) throws {
        terminated.append((processIdentifier, signal))
        if removesPIDOnTerminate {
            runningPIDs.remove(processIdentifier)
        }
    }

    func isProcessRunning(_ processIdentifier: Int32) -> Bool {
        runningPIDs.contains(processIdentifier)
    }
}

final class InMemoryRecordingStateStore: RecordingStateStoring {
    var state: RecordingState?

    func save(_ state: RecordingState) throws {
        self.state = state
    }

    func load() throws -> RecordingState {
        guard let state else { throw CLIError.missingStateFile("/tmp/recording-state.json") }
        return state
    }

    func clear() throws {
        state = nil
    }
}

extension XCTestCase {
    var productsDirectory: URL {
        #if os(macOS)
        for bundle in Bundle.allBundles where bundle.bundlePath.hasSuffix(".xctest") {
            return bundle.bundleURL.deletingLastPathComponent()
        }
        #endif
        fatalError("Unable to locate products directory.")
    }
}
