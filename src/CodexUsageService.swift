import Foundation
import Darwin

final class CodexUsageService {
    private let root: URL
    private let executable: String?

    init(root: URL = profileRoot, executable: String? = nil) {
        self.root = root
        self.executable = executable
    }

    func readUsage(home: URL?, linked: URL?, listWorkspaces: Bool) throws -> UsageSnapshot {
        guard let linked = linked else { return try fetch(home: home, listWorkspaces: listWorkspaces) }
        guard home == nil else { throw MonitorError.invalidResponse("Ambiguous profile") }
        let reader = CodexUsageService(root: linked.deletingLastPathComponent(), executable: executable)
        return try reader.fetch(home: linked, listWorkspaces: false)
    }

    private func withServer<T>(home: URL?, signingIn: Bool = false, switching: Bool = false,
                               started: ((Process) -> Void)? = nil,
                               execute: (JSONLineReader, FileHandle, Process) throws -> T) throws -> T {
        if let home = home {
            guard isProfileHome(home, under: root) else { throw MonitorError.invalidResponse("Invalid profile") }
        } else if signingIn || switching {
            throw MonitorError.invalidResponse("Sign-in requires a separate profile")
        }
        let codexPath = try executable ?? resolveCodexPath()

        let process = Process()
        process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
        process.executableURL = URL(fileURLWithPath: codexPath)
        process.arguments = ["app-server", "--listen", "stdio://"]

        let stdin = Pipe()
        let stdout = Pipe()
        var env = ProcessInfo.processInfo.environment
        // npm-based installations may need Node from the same directory.
        let bin = URL(fileURLWithPath: codexPath).deletingLastPathComponent().path
        env["PATH"] = [bin, "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"].joined(separator: ":")
        if let home = home {
            for key in env.keys where key.hasPrefix("CODEX_") || key.hasPrefix("OPENAI_") { env[key] = nil }
            env["CODEX_HOME"] = home.path
            process.currentDirectoryURL = home
            process.arguments = ["-c", "cli_auth_credentials_store=\"file\""] + (process.arguments ?? [])
        }
        process.environment = env
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice

        try process.run()
        started?(process)

        let timeout = DispatchWorkItem {
            if process.isRunning {
                process.terminate()
            }
        }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + (signingIn ? 660 : 150), execute: timeout)

        defer {
            timeout.cancel()
            try? stdin.fileHandleForWriting.close()
            try? stdout.fileHandleForReading.close()
            if process.isRunning {
                process.terminate()
            }
        }

        let reader = JSONLineReader(handle: stdout.fileHandleForReading)

        try send([
            "id": 1,
            "method": "initialize",
            "params": [
                "clientInfo": [
                    "name": "weekly_for_codex",
                    "title": "Weekly for Codex",
                    "version": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
                ],
                "capabilities": [
                    "experimentalApi": home != nil
                ]
            ] as [String: Any]
        ], to: stdin.fileHandleForWriting)

        _ = try reader.response(id: 1)

        try send([
            "method": "initialized"
        ], to: stdin.fileHandleForWriting)

        return try execute(reader, stdin.fileHandleForWriting, process)
    }

    // Re-authentication may land back in Personal. Re-select a previously
    // verified workspace only if that membership is still available.
    func signIn(home: URL, saved: RequestedWorkspace?, login: @escaping (URL) throws -> Void,
                started: ((Process) -> Void)? = nil) throws -> UsageSnapshot {
        let initial = try fetch(home: home, login: login, started: started)
        guard let saved = saved, !saved.accepts(initial.workspace) else { return initial }
        guard initial.choices.contains(where: { $0.id == saved.id }) else {
            throw MonitorError.invalidResponse("Saved workspace unavailable")
        }
        return try fetch(home: home, target: saved, login: login, started: started)
    }

    func fetch(home: URL? = nil, target: RequestedWorkspace? = nil,
               login: ((URL) throws -> Void)? = nil, started: ((Process) -> Void)? = nil,
               listWorkspaces: Bool = true) throws -> UsageSnapshot {
        try withServer(home: home, signingIn: login != nil, switching: target != nil, started: started) {
            reader, input, _ in
            func request(_ id: Int, _ method: String, _ params: [String: Any]) throws -> [String: Any] {
                try send(["id": id, "method": method, "params": params], to: input)
                guard let result = try reader.response(id: id)["result"] as? [String: Any] else {
                    throw MonitorError.invalidResponse("Missing result")
                }
                return result
            }
            func session() throws -> ActiveSession? {
                try ActiveSession(request(5, "accountSession/list", ["refreshWorkspaceMetadata": true]))
            }
            func authorize(_ result: [String: Any]) throws {
                guard let open = login,
                      let id = (result["loginId"] ?? result["login_id"]) as? String,
                      let raw = (result["authUrl"] ?? result["auth_url"]) as? String,
                      let url = URL(string: raw), url.scheme == "https",
                      url.user == nil, url.password == nil, url.port == nil || url.port == 443,
                      ["auth.openai.com", "chatgpt.com"].contains(url.host ?? "") else {
                    throw MonitorError.invalidResponse("Login unavailable")
                }
                if let target = target {
                    let fields = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
                    let scope = fields.filter { $0.name == "allowed_workspace_id" }
                    guard scope.count == 1, scope.first?.value?.lowercased() == target.id.uuidString.lowercased() else {
                        throw MonitorError.invalidResponse("Unverified workspace login")
                    }
                }
                try open(url)
                while let event = try reader.nextObject() {
                    guard event["method"] as? String == "account/login/completed",
                          let params = event["params"] as? [String: Any],
                          params["loginId"] as? String == id else { continue }
                    if params["success"] as? Bool == true { return }
                    break
                }
                throw MonitorError.invalidResponse("Login failed")
            }

            var active: ActiveSession?
            if let target = target {
                // Re-check membership at click time. Never switch the user's main CLI.
                guard login != nil, let current = try session(),
                      current.choices.contains(where: { $0.id == target.id }) else {
                    throw MonitorError.invalidResponse("Workspace unavailable")
                }
                active = current
                if current.selected != target.id {
                    let result = try request(6, "accountSession/switch", [
                        "sessionId": current.id, "accountId": target.id.uuidString.lowercased(),
                        "allowBrowserLogin": true
                    ])
                    if result["authUrl"] != nil || result["auth_url"] != nil { try authorize(result) }
                }
            } else if login != nil {
                try authorize(request(3, "account/login/start", ["type": "chatgpt"]))
            }
            let details = try request(4, "account/read", ["refreshToken": false])
            guard details["account"] is [String: Any] else { throw MonitorError.invalidResponse("Sign in required") }
            let result = try request(2, "account/rateLimits/read", ["excludeResetCreditDetails": false])
            let byID = result["rateLimitsByLimitId"] as? [String: Any]
            guard let limits = (byID?["codex"] ?? result["rateLimits"]) as? [String: Any] else {
                throw MonitorError.invalidResponse("Missing usage")
            }
            let workspace = Workspace(accountInfo: details, usage: result)
            if let target = target, !target.accepts(workspace) {
                throw MonitorError.invalidResponse("Unexpected workspace")
            }
            // Older CLI versions can still show usage without the experimental session methods.
            if home != nil && listWorkspaces && active == nil { active = try? session() }
            return UsageSnapshot(workspace: workspace, primary: parseWindow(limits["primary"]),
                                 secondary: parseWindow(limits["secondary"]),
                                 choices: active?.choices ?? [], fetchedAt: Date(),
                                 bank: ResetBank(result["rateLimitResetCredits"]))
        }
    }

    private func parseWindow(_ value: Any?) -> UsageWindow? {
        guard let object = value as? [String: Any],
              let used = object["usedPercent"] as? NSNumber else {
            return nil
        }

        let duration = (object["windowDurationMins"] as? NSNumber)?.intValue
        let reset = (object["resetsAt"] as? NSNumber)?.doubleValue

        return UsageWindow(
            usedPercent: used.intValue,
            durationMinutes: duration,
            resetsAt: reset
        )
    }

    private func send(_ object: [String: Any], to handle: FileHandle) throws {
        let data = try JSONSerialization.data(withJSONObject: object)
        var line = data
        line.append(0x0A)

        let fd = handle.fileDescriptor
        try line.withUnsafeBytes { rawBuffer in
            guard let base = rawBuffer.baseAddress else { return }

            var offset = 0
            while offset < rawBuffer.count {
                let written = Darwin.write(
                    fd,
                    base.advanced(by: offset),
                    rawBuffer.count - offset
                )

                if written > 0 {
                    offset += written
                    continue
                }

                if written < 0 && errno == EINTR {
                    continue
                }

                throw MonitorError.invalidResponse(
                    "write to Codex app-server failed: \(String(cString: strerror(errno)))"
                )
            }
        }
    }

    private func resolveCodexPath() throws -> String {
        let fm = FileManager.default
        let known = [
            // Prefer the separately updatable CLI when desktop apps ship older builds.
            NSHomeDirectory() + "/.codex/packages/standalone/current/codex",
            NSHomeDirectory() + "/.codex/packages/standalone/current/bin/codex",
            "/opt/homebrew/bin/codex",
            "/usr/local/bin/codex",
            NSHomeDirectory() + "/.local/bin/codex",
            NSHomeDirectory() + "/.npm-global/bin/codex",
            NSHomeDirectory() + "/bin/codex",

            // Recent desktop apps bundle the CLI inside CodexCLI.app.
            "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex",
            "/Applications/Codex.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex",
            NSHomeDirectory() + "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex",
            NSHomeDirectory() + "/Applications/Codex.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex",

            // Older desktop app bundles placed the executable here.
            "/Applications/ChatGPT.app/Contents/Resources/codex",
            "/Applications/Codex.app/Contents/Resources/codex",
            NSHomeDirectory() + "/Applications/ChatGPT.app/Contents/Resources/codex",
            NSHomeDirectory() + "/Applications/Codex.app/Contents/Resources/codex"
        ]

        for path in known where fm.isExecutableFile(atPath: path) {
            return path
        }

        throw MonitorError.codexNotFound
    }
}
