#!/bin/bash
# crewers installer — one run sets up your private team of Claude Code agents you chat with like a messenger.
# One line:  curl -fsSL https://raw.githubusercontent.com/JunyongPark97/crewers/v1.0.0/install.sh | bash
# Or:        git clone --branch v1.0.0 https://github.com/JunyongPark97/crewers && cd crewers && ./install.sh
# Everything runs inside main(), called on the very last line: a download cut short runs nothing.
set -euo pipefail
umask 077
CREWERS_REF="v1.0.0"
CREWERS_REPO="https://github.com/JunyongPark97/crewers"

bootstrap() {   # piped from curl: fetch the same tagged release, check it matches this script, then run it from the checkout
  local dst="$HOME/.crewers-src"
  command -v git >/dev/null || { echo "crewers: git is required (xcode-select --install)"; exit 1; }
  if [ -d "$dst/.git" ]; then git -C "$dst" fetch -q --tags origin && git -C "$dst" checkout -q "$CREWERS_REF"
  else git clone -q --branch "$CREWERS_REF" "$CREWERS_REPO" "$dst"; fi
  [ "$(git -C "$dst" rev-parse HEAD)" = "$(git -C "$dst" rev-parse "$CREWERS_REF^{commit}")" ] || { echo "crewers: checkout does not match $CREWERS_REF — stopping"; exit 1; }
  echo "crewers: using $CREWERS_REF at commit $(git -C "$dst" rev-parse HEAD) — compare it with the release page before trusting it"
  exec bash "$dst/install.sh"
}

main() {
case "$0" in bash|-bash|sh|-sh|/dev/stdin|/dev/fd/*) bootstrap ;; esac
SRC="$(cd "$(dirname "$0")" && pwd)"
[ -f "$SRC/server/crewers-server" ] || bootstrap
CK="${CREWERS_HOME:-$HOME/crewers}"
CK="$(python3 -c 'import os,sys;print(os.path.realpath(os.path.expanduser(sys.argv[1])))' "$CK")"
PORT="${CREWERS_PORT:-8750}"

say() { printf '\n== %s\n' "$*"; }
die() { printf 'crewers: %s\n' "$*" >&2; exit 1; }

# 0. requirements
[ "$(uname)" = "Darwin" ] || die "macOS only for now (the sandbox uses macOS Seatbelt)."
command -v python3 >/dev/null || die "python3 is required."
if ! command -v claude >/dev/null; then
  [ -x "$HOME/.local/bin/claude" ] && export PATH="$HOME/.local/bin:$PATH"
fi
if ! command -v claude >/dev/null; then
  printf '\nClaude Code is not installed. Install it now with the official installer (claude.ai/install.sh)? · Claude Code가 없어요. 공식 설치를 지금 할까요? [Y/n] '
  { read -r a < /dev/tty; } 2>/dev/null || a=n
  case "$a" in n|N|no) die "Install Claude Code (https://code.claude.com), then run this again.";; esac
  curl -fsSL https://claude.ai/install.sh | bash || die "Claude Code install failed — install it from https://code.claude.com and run this again."
  export PATH="$HOME/.local/bin:$PATH"
  command -v claude >/dev/null || die "Claude Code was installed but isn't on PATH yet — open a new terminal and run this again."
fi
case "$CK" in "$HOME"/*) ;; *) die "CREWERS_HOME must be inside your home folder.";; esac
case "${CK#"$HOME"/}" in */*) die "CREWERS_HOME must be directly inside your home folder (e.g. ~/crewers), not deeper.";; esac
[ "$CK" != "$HOME" ] || die "CREWERS_HOME cannot be your home folder itself."

say "Installing to $CK"
mkdir -p "$CK"/{server/ui,work/.claude,work/team,work/ui/previews,work/ui/avatars,work/uploads,work/tmp,.claude-home}
chmod 700 "$CK"

# 1. server and hook live in <home>/server — the crew can neither read nor edit them
install -m 700 "$SRC/server/crewers-server" "$CK/server/crewers-server"
install -m 700 "$SRC/server/guard" "$CK/server/guard"
install -m 600 "$SRC/server/qr.swift" "$CK/server/qr.swift"
install -m 700 "$SRC/bin/crewers" "$CK/server/crewers"
install -m 600 "$SRC/ui/icon.png" "$CK/server/ui/icon.png"
install -m 600 "$SRC/ui/index.html" "$CK/server/ui/index.html"   # the page lives with the server; staff cannot edit it
install -m 600 "$SRC/claude/STYLE-GUIDE.md" "$CK/work/ui/STYLE-GUIDE.md"   # how staff may change the look (refreshed on every update)
[ -f "$SRC/ui/sw.js" ] && install -m 600 "$SRC/ui/sw.js" "$CK/server/ui/sw.js"
for f in icon-192.png icon-512.png manifest.webmanifest; do [ -f "$SRC/ui/$f" ] && install -m 600 "$SRC/ui/$f" "$CK/server/ui/$f"; done   # phone "install as app" (manifest + icons)
[ -f "$SRC/server/push.py" ] && install -m 600 "$SRC/server/push.py" "$CK/server/push.py"   # optional phone notifications (needs: pip install cryptography)
if [ "${CREWERS_UPDATE_ONLY:-}" != 1 ]; then   # app update skips the team files (only adds missing ones on a full install)
[ -f "$CK/server/deny-words.txt" ] || printf '# one word per line that the crew must never touch (company names, client IDs …)\n' > "$CK/server/deny-words.txt"

# 2. team rules live in <home>/work; staff may change ui/settings.json, avatars and previews (not the page code)
[ -f "$CK/work/CLAUDE.md" ] || install -m 600 "$SRC/claude/CLAUDE.md" "$CK/work/CLAUDE.md"
fi

# 3. Claude Code project settings: sandbox + deny rules + guard hook (written fresh every install)
python3 - "$CK" <<'PY'
import json, os, sys
ck = sys.argv[1]; home = os.path.expanduser("~"); work = ck + "/work"
top = os.path.relpath(ck, home).split(os.sep)[0]
deny = []
for n in sorted(os.listdir(home)):
    if n == top:
        continue
    for t in ("Read", "Edit"):
        deny += [f"{t}(/{home}/{n})", f"{t}(/{home}/{n}/**)"]
for sub in ("server", ".claude-home"):
    for t in ("Read", "Edit"):
        deny.append(f"{t}(/{ck}/{sub}/**)")
deny += ["Read(//private/tmp/**)", "Read(//tmp/**)", "Read(//private/var/folders/**)", "Read(//Users/Shared/**)",
         "Edit(./.claude/**)", "Edit(./.mcp.json)", "WebFetch", "WebSearch",
         "SendMessage", "ListAgents", "RemoteTrigger", "PushNotification", "Workflow", "CronCreate", "CronDelete", "CronList",
         "ScheduleWakeup", "ReadMcpResourceTool", "ReadMcpResourceDirTool", "ListMcpResourcesTool"]
for c in ("open", "osascript", "security", "launchctl", "defaults", "ssh", "scp", "sudo", "tailscale", "gh", "npx", "pbcopy", "pbpaste", "screencapture", "cmux", "herdr", "aside"):
    deny.append(f"Bash({c}:*)")
s = {
    "env": {"CLAUDE_CODE_TMPDIR": work + "/tmp"},
    "disableClaudeAiConnectors": True,
    "hooks": {"PreToolUse": [{"matcher": "*", "hooks": [{"type": "command", "command": f'CREWERS_HOME="{ck}" "{ck}/server/guard"'}]}]},
    "permissions": {"defaultMode": "acceptEdits", "disableBypassPermissionsMode": "disable", "disableAutoMode": "disable",
                    "blockWritesOutsideWorkingDirectories": True, "deny": deny},
    "sandbox": {"enabled": True, "failIfUnavailable": True, "autoAllowBashIfSandboxed": True, "allowUnsandboxedCommands": False,
                "filesystem": {"denyRead": ["~/", "/private/tmp", "/tmp", "/private/var/folders", "/Users/Shared"],
                               "allowRead": ["."], "denyWrite": ["./.claude", "./.mcp.json"]},
                "network": {"allowedDomains": [], "allowLocalBinding": False, "allowUnixSockets": [], "allowAllUnixSockets": False}},
}
p = work + "/.claude/settings.json"
json.dump(s, open(p, "w"), ensure_ascii=False, indent=2); os.chmod(p, 0o600)
# trust the work folder in the crew's own Claude config (separate from yours)
c = ck + "/.claude-home/.claude.json"
d = json.load(open(c)) if os.path.exists(c) else {}
d.setdefault("projects", {}).setdefault(work, {})["hasTrustDialogAccepted"] = True
json.dump(d, open(c, "w"), indent=2); os.chmod(c, 0o600)
print(f"settings: {len(deny)} deny rules, sandbox on, guard hook on")
PY

# app update (the Mac app runs this when its bundled copy is newer): new server, page, guard and Claude settings
# (sandbox, deny rules, hook — rewritten on every install anyway), then restart the server. Sign-in, phone and team files stay.
if [ "${CREWERS_UPDATE_ONLY:-}" = 1 ]; then
  launchctl kickstart -k "gui/$(id -u)/io.crewers.server" >/dev/null 2>&1 || true
  say "Updated · 새 버전으로 바꿨어요"; exit 0
fi

# 4. the crew signs in to Claude once, in its own config folder (your ~/.claude is not shared)
if [ "${CREWERS_SKIP_LOGIN:-}" = 1 ]; then
  say "Skipping the crew's Claude sign-in (run: CLAUDE_CONFIG_DIR=\"$CK/.claude-home\" claude auth login)"
elif CLAUDE_CONFIG_DIR="$CK/.claude-home" claude auth status 2>/dev/null | grep -q '"loggedIn": *true'; then
  say "Claude sign-in for the crew: already done"
else
  say "Sign in to Claude for your agents (opens your browser once)"
  echo "Your agents use their own Claude settings, separate from your usual ~/.claude — so you sign in once more here."
  echo "AI 직원이 쓸 로그인을 한 번 해요. 내 평소 Claude 설정과 따로라서 한 번 더 로그인해요."
  CLAUDE_CONFIG_DIR="$CK/.claude-home" claude auth login || die "sign-in did not finish — run ./install.sh again."
fi

# 5. phone access (optional but recommended): Tailscale Serve inside your own tailnet — never Funnel
TS="$(command -v tailscale || true)"; [ -z "$TS" ] && [ -x /Applications/Tailscale.app/Contents/MacOS/Tailscale ] && TS=/Applications/Tailscale.app/Contents/MacOS/Tailscale
PHONE="${CREWERS_PHONE:-}"
if [ -z "$PHONE" ]; then printf '\nUse it from your phone too? · 폰에서도 쓸래요? [Y/n] '; read -r a || a=n; case "$a" in n|N|no) PHONE=0;; *) PHONE=1;; esac; fi
if [ "$PHONE" = 1 ]; then
  if [ -z "$TS" ] || ! "$TS" status >/dev/null 2>&1; then
    cat <<EOF

Phone access needs Tailscale (free for personal use):
  1) Mac:   install Tailscale from the App Store, open it, sign in
  2) Phone: install Tailscale from the App Store / Play Store, sign in with the SAME account
  3) Run ./install.sh again
폰 접속에는 Tailscale이 필요해요: 맥·폰에 깔고 같은 계정으로 로그인한 뒤 ./install.sh 를 다시 실행해 주세요.
EOF
  else
    if "$TS" serve status --json 2>/dev/null | python3 -c 'import json,sys;d=json.load(sys.stdin);sys.exit(0 if any(d.get("AllowFunnel") or {}) else 1)' 2>/dev/null || "$TS" funnel status 2>/dev/null | grep -qi "funnel on"; then die "Tailscale Funnel (public internet) is ON on this Mac. Turn it off first: tailscale funnel reset"; fi
    INFO="$("$TS" status --json | python3 -c 'import json,sys;d=json.load(sys.stdin);s=d["Self"];u=(d.get("User") or {}).get(str(s["UserID"]),{});print(s["DNSName"].rstrip("."), u.get("LoginName",""))')"
    DNS="${INFO% *}"; OWNER="${INFO#* }"
    [ -n "$DNS" ] && [ -n "$OWNER" ] || die "could not read this Mac's Tailscale name/login."
    printf '\nOnly this Tailscale account will get in from outside · 바깥에서는 이 계정만 들어와요:\n  %s\nCorrect? · 맞아요? [Y/n] ' "$OWNER"; read -r a || a=y
    case "$a" in n|N|no) die "Sign Tailscale in with your own account, then run ./install.sh again.";; esac
    if "$TS" serve status 2>/dev/null | grep -q ":8443" && ! "$TS" serve status 2>/dev/null | grep -q "127.0.0.1:$PORT"; then die "port 8443 of tailscale serve is already used by something else."; fi
    "$TS" serve --bg --https=8443 "http://127.0.0.1:$PORT" >/dev/null
    "$TS" serve status --json 2>/dev/null | python3 -c 'import json,sys;d=json.load(sys.stdin);sys.exit(0 if any(d.get("AllowFunnel") or {}) else 1)' 2>/dev/null && die "Funnel turned on unexpectedly — stopping. Run: tailscale serve --https=8443 off"
    printf '%s\n' "$DNS:8443" > "$CK/server/public-host"; printf '%s\n' "$OWNER" > "$CK/server/owner.txt"; chmod 600 "$CK/server/public-host" "$CK/server/owner.txt"
    [ -f "$CK/server/entry-code.txt" ] || python3 -c 'import random,sys;r=random.SystemRandom();open(sys.argv[1],"w").write("".join(r.choice("0123456789") for _ in range(8))+"\n")' "$CK/server/entry-code.txt"
    chmod 600 "$CK/server/entry-code.txt"
    URL="https://$DNS:8443"
    say "Phone address · 폰 주소: $URL"
    if xcrun --find swift >/dev/null 2>&1; then xcrun swift "$CK/server/qr.swift" "$URL" "$CK/server/qr.png" 2>/dev/null && chmod 600 "$CK/server/qr.png" || true; fi
    cat <<EOF
Scan the QR with your phone camera (the QR holds the address only). · 폰 카메라로 QR을 찍으세요(QR에는 주소만 들어 있어요).
On a new device you will be asked once for this entry code · 새 기기에서 한 번 묻는 입장 번호:  $(cat "$CK/server/entry-code.txt")
Keep it to yourself. It is stored in $CK/server/entry-code.txt (only you can read it).
EOF
  fi
fi

# 6. start it now and at login (user LaunchAgent only — no sudo)
PL="$HOME/Library/LaunchAgents/io.crewers.server.plist"
mkdir -p "$HOME/Library/LaunchAgents"
cat > "$PL" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>io.crewers.server</string>
  <key>ProgramArguments</key><array><string>$CK/server/crewers-server</string></array>
  <key>EnvironmentVariables</key><dict><key>CREWERS_HOME</key><string>$CK</string><key>CREWERS_PORT</key><string>$PORT</string><key>PATH</key><string>$(dirname "$(command -v claude)"):/usr/bin:/bin:/usr/sbin:/sbin</string></dict>
  <key>RunAtLoad</key><true/><key>KeepAlive</key><true/>
  <key>StandardErrorPath</key><string>$CK/server/server.log</string>
</dict></plist>
PLIST
chmod 600 "$PL"
launchctl bootout "gui/$(id -u)/io.crewers.server" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$PL"
for i in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "http://127.0.0.1:$PORT/" && break; sleep 0.5; done
# the 'crewers' command (open / phone / stop / start / status / uninstall)
mkdir -p "$HOME/.local/bin"
LNK="$HOME/.local/bin/crewers"
if [ ! -e "$LNK" ] && [ ! -L "$LNK" ]; then ln -s "$CK/server/crewers" "$LNK"
elif [ -L "$LNK" ]; then case "$(readlink "$LNK")" in */server/crewers) ln -sf "$CK/server/crewers" "$LNK";; *) echo "note: $LNK points somewhere else — left as is. Use $CK/server/crewers";; esac
else echo "note: $LNK already exists — left as is. Use $CK/server/crewers"; fi
case ":$PATH:" in *":$HOME/.local/bin:"*) CMD=crewers;; *) CMD="$HOME/.local/bin/crewers";; esac
URL="$(CREWERS_HOME="$CK" CREWERS_PORT="$PORT" "$CK/server/crewers-server" url)"
[ "${CREWERS_NO_OPEN:-}" = 1 ] || open "$URL" 2>/dev/null || true

say "Done. Your team is open in the browser."
cat <<EOF
Next · 다음:        tap an example (Writer / Researcher / Planner) to invite your first agent · 예시 버튼으로 첫 직원 초대
Open again:         $CMD open
Phone QR again:     $CMD phone
Stop / start:       $CMD stop   ·   $CMD start
Remove everything:  $CMD uninstall
Runs at login as:   io.crewers.server  (~/Library/LaunchAgents/io.crewers.server.plist)
Check the walls:    "${SRC}/tests/run-block-tests.sh"
EOF
}

main "$@"
