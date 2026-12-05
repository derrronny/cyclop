import Foundation

/// The one switch that touches the system instead of a file: `pmset
/// disablesleep 1` keeps the Mac awake with the lid closed, which is what
/// reaching it over the network — SSH, a running agent — takes.
///
/// The state is read from the system rather than kept in `config.json`: the
/// same switch exists in `pmset` and in the Terminal, and whatever touched
/// it last is the truth the pane has to show.
@MainActor
final class SleepStore: ObservableObject {
    enum Status: Equatable {
        case off
        case on
        /// sudo answered with a password prompt. A notch panel is no place
        /// to ask for one — the pane names the one Terminal command that
        /// installs the passwordless rule instead.
        case needsSudo
    }

    @Published private(set) var status: Status = .off

    init() { refresh() }

    func refresh() {
        status = parse(Self.readSettings())
    }

    func toggle() {
        let target = status == .on ? "0" : "1"
        let code = Self.runStatus("/usr/bin/sudo", ["-n", "/usr/bin/pmset", "-a", "disablesleep", target])
        if code == 0 {
            status = target == "1" ? .on : .off
        } else {
            status = .needsSudo
        }
    }

    var isPreventingSleep: Bool { status == .on }

    /// `pmset -g custom` prints one setting per line ("disablesleep  0");
    /// the first occurrence settles it, both power sources share the value.
    private func parse(_ output: String) -> Status {
        for line in output.split(separator: "\n") {
            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            if parts.count == 2, parts[0] == "disablesleep" {
                return parts[1] == "1" ? .on : .off
            }
        }
        return .off
    }

    private static func readSettings() -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        p.arguments = ["-g", "custom"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        try? p.run()
        p.waitUntilExit()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        return String(data: data, encoding: .utf8) ?? ""
    }

    @discardableResult
    private static func runStatus(_ path: String, _ arguments: [String]) -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = arguments
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try? p.run()
        p.waitUntilExit()
        return p.terminationStatus
    }
}
