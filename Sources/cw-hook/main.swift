// cw-hook: run by Claude Code and Antigravity hooks. Appends a minimal record (event name, session or
// conversation, transcript path and a few status fields) to events.jsonl. It must never block or fail the
// agent: every path exits 0, quickly. For Antigravity it prints `{}`, the hook result that changes nothing.
import ContextWindowCore
import Foundation

let agent = CommandLine.arguments.dropFirst().first ?? "claude"
let input = FileHandle.standardInput.readDataToEndOfFile()
if let reply = HookRecord.reply(agent: agent) { FileHandle.standardOutput.write(reply) }

guard let payload = try? JSONSerialization.jsonObject(with: input) as? [String: Any],
      let line = HookRecord.line(agent: agent, payload: payload, now: Date())
else { exit(0) }

let url = Paths.live.eventsFile
try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
let fd = open(url.path, O_WRONLY | O_APPEND | O_CREAT, 0o644)
guard fd >= 0 else { exit(0) }
_ = line.withUnsafeBytes { write(fd, $0.baseAddress, $0.count) }
close(fd)
exit(0)
