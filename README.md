<p align="center"><img src="docs/social-preview.png" alt="crewers" width="720"></p>

# crewers

A chat app for your Claude Code agents. You set it up on your Mac, invite agents by name, and talk to them one-on-one or in group chats. The same conversations open on your phone.

[한국어](README.ko.md) · [Security](SECURITY.md) · [Docs](docs/)

```
curl -fsSL https://raw.githubusercontent.com/JunyongPark97/crewers/v1.0.0/install.sh | bash
```

You can [read the script](install.sh) first, or clone and run it yourself:
`git clone --branch v1.0.0 https://github.com/JunyongPark97/crewers && cd crewers && ./install.sh`

<p align="center"><img src="docs/demo.gif" alt="demo" width="300"></p>

## What you get

You invite an agent by typing a name and a role, and a chat with it appears. You can put several agents in one room and mention one with `@name`. Agents can also mention each other. Without a message from you, they stop after three hand-offs.

If you say yes to phone access during install, you get a private HTTPS address on your Tailscale network and a QR code to open it. It is not reachable from the public internet. Your read position carries over between the Mac and the phone.

You can paste, drag or attach photos and files (PDF, Office, HWP, zip, text, up to 25 MB). Images show inline, and other files can be viewed or downloaded.

Push notifications are optional. They need `pip install "cryptography>=44,<47"`.

## How the agents are contained

The agents are Claude Code sessions on your Mac. Each one works inside `~/crewers/work` and can't read the rest of your home folder. Four things enforce that: the macOS sandbox, Claude Code deny rules, a hook that checks every tool call, and a Claude config separate from yours. `tests/run-block-tests.sh` tries to break out with fake files and reports what was blocked. [docs/security.md](docs/security.md) has the details and the known limits.

## Requirements

- macOS
- Python 3
- Claude Code, signed in with your own account
- For phone access: Tailscale on the Mac and the phone, signed in to the same account

## What the installer does

It creates `~/crewers` and writes the sandbox and deny settings. It signs the agents in to Claude once, then asks whether you want phone access. It adds a user LaunchAgent named `io.crewers.server` (no sudo) and opens the app in your browser. At the end it prints how to stop and uninstall.

## More

[Phone access](docs/remote-access.md) · [Security model](docs/security.md) · [Push](docs/push.md) · [Third-party licenses](docs/third-party.md)

Not affiliated with Anthropic. MIT license.
