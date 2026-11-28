# What the walls are

| Layer | What it does |
|---|---|
| Separate Claude config (`<home>/.claude-home`) | The crew does not share your Claude settings, memory, plugins, connectors or chat history. You sign it in once. |
| No long-running agent terminals | Each message runs `claude -p --resume` once with a fresh environment (no inherited tokens or sockets). |
| Page code (`server/ui/index.html`) | The chat page lives with the server. Staff can change only `work/ui/settings.json` (validated), avatars and previews — never the page code (a compromised staff can't plant scripts in your browser). |
| Project settings (`work/.claude/settings.json`) | Bypass/auto modes disabled; edits only inside `work/`; Read/Edit denied for every other top-level folder in your home, for `server/` and `.claude-home/`; WebFetch/WebSearch and cross-session tools denied; claude.ai connectors disabled. |
| Bash sandbox (macOS Seatbelt) | Reads denied for `~/`, `/tmp`, `/private/var/folders`, `/Users/Shared` except `work/`; no network (no allowed domains, no local binding, no unix sockets); no unsandboxed fallback. |
| PreToolUse hook (`server/guard`) | Resolves file paths (`../`, symlinks) and refuses anything outside `work/`; refuses words from `server/deny-words.txt`; refuses tools like `security`, `osascript`, `open`, `ssh` even behind wrappers (`command`, `nohup`, `env`, `caffeinate`, `bash -c`, quoted in scripts). |
| Server | 127.0.0.1 only; allow-listed routes; Host/Origin checks; `X-Crewers` header on POST; one-time local login link (10 min, single use); phone: Tailscale owner login **and** an entry-code device cookie (5 tries / 10 min); files served only from `work/` (no dot folders, keys, tmp). |
| Uploads | Images up to 10MB; files only PDF/text/Office/HWP/zip, magic-byte checked, up to 25MB, names sanitized, stored in `work/uploads/`. |

## Verify
Run `tests/run-block-tests.sh` after installing and after every Claude Code update.

## Not covered
- The macOS sandbox may not stop a command from asking macOS to open an app or URL; the guard hook refuses such commands on a best-effort basis (it cannot catch every way of spelling them).
- Programs on this Mac (yours or another macOS user's) can reach the server port; remote entry also needs the entry-code device cookie (see docs/remote-access.md).
- Hooks and the Claude binary run outside the sandbox by design; deny rules and the hook guard those paths.
- Claude usage limits are shared with whatever account the crew signs in with.

## Known noise
Commands inside the sandbox may end with `zsh:1: operation not permitted: /tmp/claude-501/cwd-…` and exit code 1.
That is Claude Code's shell trying to record the working folder in `/tmp`, which the sandbox blocks on purpose (other apps' temp files live there).
The command itself ran; only the cwd bookkeeping failed.
