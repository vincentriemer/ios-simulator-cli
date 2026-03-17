import ArgumentParser
import Darwin
import IOSSimulatorCore

do {
    var command = try IOSSimulatorCLI.parseAsRoot()
    do {
        try command.run()
    } catch {
        if let message = CLIErrorPresentation.message(for: error, isDoctorCommand: command is DoctorCommand) {
            var errorOut = FileHandleTextOutputStream.standardError
            print(message, to: &errorOut)
            Darwin.exit(ExitCode.failure.rawValue)
        }
        IOSSimulatorCLI.exit(withError: error)
    }
} catch {
    IOSSimulatorCLI.exit(withError: error)
}
