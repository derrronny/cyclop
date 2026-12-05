import Foundation

/// The narrowest grant that makes the switch passwordless: `pmset -a
/// disablesleep` and nothing else, admins only. Everything else `sudo` on the
/// Mac keeps asking for a password.
private let passwordlessRule =
    "%admin ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 1, /usr/bin/pmset -a disablesleep 0"

/// Installed through the system's own admin prompt (`do shell script … with
/// administrator privileges`), so the pane asks for a password once and nobody
/// is sent to a Terminal. The rule is written next to the real file and checked
/// by `visudo` first: a broken `sudoers.d` entry locks `sudo` out for the whole
/// machine, and a one-panel switch has no right to do that.
private let installRuleScript = """
do shell script "T=/etc/sudoers.d/.cyclop-pmset.tmp; umask 077; printf '%s\\n' '\(passwordlessRule)' > $T; chmod 440 $T; chown root:wheel $T; if /usr/sbin/visudo -cf $T > /dev/null; then mv -f $T /etc/sudoers.d/cyclop-pmset; else rm -f $T; exit 1; fi" with administrator privileges
"""

/// The one switch that touches the system instead of a file: `pmset
/// disablesleep 1` keeps the Mac awake with the lid closed, which is what
/// reaching it over the network — SSH, a running agent — takes.
///
/// The state is read from the system rather than kept in `config.json`: the
/// same switch exists in `pmset` and in the Terminal, and whatever touched
/// it last is the truth the pane has to show.
///
/// `pmset` wants root, and a notch panel is no place to type a password on
/// every tap. So the first tap installs the one rule above through the system's
/// admin prompt; after that the switch is passwordless and the prompt never
/// comes back.
@MainActor
final class SleepStore: ObservableObject {
    enum Status: Equatable {
        case off
        case on
        /// The rule is missing and the last prompt was dismissed: the next tap
        /// asks again.
        case needsPassword
        /// The system's admin prompt is on screen right now.
        case askingPassword
    }

    @Published private(set) var status: Status = .off

    /// One prompt at a time: a second tap while the dialog is up would start a
    /// second `sudoers` write, and two of those at once are not worth debugging.
    private var isInstalling = false

    init() { refresh() }

    func refresh() {
        status = parse(Self.readSettings())
    }

    func toggle() {
        guard !isInstalling else { return }
        let target = status == .on ? "0" : "1"

        if Self.setDisablesleep(target) {
            status = target == "1" ? .on : .off
            return
        }

        // No passwordless rule yet. Ask for the password, install the rule, and
        // flip the same switch the tap was about — not whichever state the
        // dialog left behind.
        isInstalling = true
        status = .askingPassword
        Task { [weak self] in
            var done = await Self.installRule()
            if done { done = Self.setDisablesleep(target) }
            guard let self else { return }
            self.isInstalling = false
            self.status = done ? (target == "1" ? .on : .off) : .needsPassword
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

    /// Off the main actor: the dialog waits for a human, and a person deciding
    /// whether to type their password can take a while.
    private nonisolated static func installRule() async -> Bool {
        await Task.detached(priority: .userInitiated) { () -> Bool in
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            p.arguments = ["-e", installRuleScript]
            p.standardOutput = FileHandle.nullDevice
            p.standardError = FileHandle.nullDevice
            do { try p.run() } catch { return false }
            p.waitUntilExit()
            return p.terminationStatus == 0
        }.value
    }

    @discardableResult
    private static func setDisablesleep(_ target: String) -> Bool {
        run("/usr/bin/sudo", ["-n", "/usr/bin/pmset", "-a", "disablesleep", target]) == 0
    }

    private static func run(_ path: String, _ arguments: [String]) -> Int32 {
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
