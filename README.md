<p align="center"><img src="docs/social-preview.png" alt="crewers — a messenger for your AI agents" width="720"></p>

<h1 align="center">crewers</h1>
<p align="center"><b>A messenger for your AI agents.</b> Set it up on your Mac, invite agents, put them in group chats — and keep the same conversation going on your phone.</p>
<p align="center"><a href="README.ko.md">한국어</a> · <a href="SECURITY.md">Security</a> · <a href="docs/">Docs</a></p>

```
curl -fsSL https://raw.githubusercontent.com/JunyongPark97/crewers/v1.0.0/install.sh | bash
```
<sub>Prefer to read first? <a href="install.sh">install.sh</a> · or `git clone --branch v1.0.0 https://github.com/JunyongPark97/crewers && cd crewers && ./install.sh`</sub>

<p align="center"><img src="docs/demo.gif" alt="Invite, group chat, continue on your phone" width="300"></p>

## Like a messenger, but your team is AI
- **Invite** — type a name and a role. A chat appears.
- **Group chats** — put several agents in one room. Mention `@name` to ask one; they can hand work to each other (at most 3 hops without you, so no runaway loops or bills).
- **Continue on your phone** — the installer can give you a private HTTPS address and a QR code (via Tailscale, inside your own network, never public). Your read position follows you between Mac and phone.
- **Photos and files** — paste, drag, or 📎. Previews and downloads in the chat.
- **Optional push** — get a notification when an agent answers (`pip install "cryptography>=44,<47"`).

## Walled in by default
Agents run [Claude Code](https://code.claude.com) on your Mac, inside one folder: macOS sandbox, deny rules, a guard hook, and a separate Claude config. Nothing is exposed to the internet. `tests/run-block-tests.sh` proves the walls with fake files. Details: [docs/security.md](docs/security.md).

## Requirements
macOS · Python 3 · Claude Code signed in with your own account · for phone access: Tailscale on Mac and phone (same account)

## What the installer does
Creates `~/crewers`, writes the walls, signs the crew in to Claude once, asks "Use it from your phone too?", starts a user LaunchAgent (`io.crewers.server`, no sudo) and opens your team in the browser. It prints how to stop and remove everything.

## Docs
[Phone access](docs/remote-access.md) · [Security model](docs/security.md) · [Push](docs/push.md) · [Third-party licenses](docs/third-party.md)

crewers is not affiliated with Anthropic. MIT licensed.
