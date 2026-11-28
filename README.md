# crewers

A first-run kit for a **private team of Claude Code agents** you chat with from a small web page — on your own Mac, walled off from the rest of your files.

[한국어 README](README.ko.md)

- **One install.** `./install.sh` sets up `~/crewers`, the walls, and the crew's own Claude sign-in.
- **A secretary and a security staff** to start. In the first chat the secretary asks you to name it, name the team, pick a screen style (messenger / channels / cards — shown as pictures), pick faces, colors and font size. Then it proposes and creates the staff you need.
- **On your phone, privately.** The installer asks "Use it from your phone too?", sets up a private HTTPS address with Tailscale Serve (your tailnet only, never public), and shows a **QR code** — scan it with your phone camera and you are in. Only your Tailscale login plus a one-time entry code per device gets in. Details: [docs/remote-access.md](docs/remote-access.md).
- **Walls you can test.** Separate Claude config, macOS sandbox, deny rules and a guard hook. `tests/run-block-tests.sh` proves them with fake files. Details: [docs/security.md](docs/security.md).
- **The page is yours.** The UI is a single HTML file inside the crew's folder; the secretary or a design staff can restyle it without touching the server.

## Requirements
- macOS (Seatbelt sandbox)
- Python 3
- [Claude Code](https://code.claude.com), signed in with **your own** account (the installer opens Anthropic's login once for the crew)
- For phone access: [Tailscale](https://tailscale.com) on the Mac and the phone, signed in with the same account

## Install
```
git clone <this repo> crewers && cd crewers
./install.sh                      # asks about phone access and shows a QR at the end
~/crewers/server/crewers-server keep &
~/crewers/server/crewers-server url   # open the printed link once (do not paste it into chats)
./tests/run-block-tests.sh            # all walls should say BLOCKED
```

## What's inside
| Path | What |
|---|---|
| `server/crewers-server` | The chat server (Python, no dependencies) |
| `server/guard` | PreToolUse hook that refuses out-of-bounds tool calls |
| `server/qr.swift` | Draws the phone-address QR (terminal + PNG) |
| `ui/index.html` | The chat page (installed next to the server; staff can change its settings, not its code) |
| `claude/CLAUDE.md` | Team rules and the secretary's onboarding flow |
| `install.sh` | Installer: folders, settings, sign-in |
| `tests/run-block-tests.sh` | Self-test with fake files |
| `docs/` | Remote access, security model, third-party licenses |

## Features
Chat with each staff · photos and files (PDF/Office/HWP/zip/text, 25MB) via 📎, paste or drag-and-drop · inline image previews and file view/download · links, bold, code · retry failed sends · older history · new-message marker · per-staff drafts · staff add/remove (max 6).

## Not (yet)
Push notifications, reactions, reply quotes, search. Windows/Linux.

## Security
The crew runs commands on your Mac inside walls you can test. Read [SECURITY.md](SECURITY.md) before installing.

## Third-party
crewers bundles no third-party tools. See [docs/third-party.md](docs/third-party.md). Claude Code is Anthropic's product and is used under Anthropic's terms; crewers is not affiliated with Anthropic.

## License
MIT — see [LICENSE](LICENSE).
