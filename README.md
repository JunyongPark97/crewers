<p align="center"><img src="docs/social-preview.png" alt="Crewers" width="720"></p>

# Crewers

Talk to your AI agents in a chat app that feels like the messenger you already use.

- **KakaoTalk- or WhatsApp-style look.** Bubbles, chat rooms and group chats work the way you expect.
- **Agents talk to each other.** Put a few in a group chat and they hand work to one another.
- **Start on your laptop, continue on your phone.** Your Claude Code agents run on your Mac, and the same chats open on your phone.

[한국어](README.ko.md) · [Security](SECURITY.md) · [Docs](docs/)

**Mac app:** download [crewers.dmg](https://github.com/JunyongPark97/crewers/releases/latest/download/crewers.dmg), open it and drag Crewers to Applications. It is signed and notarized by Apple, sets everything up from its window, and updates itself.

**Or in Terminal:**

```
curl -fsSL https://raw.githubusercontent.com/JunyongPark97/crewers/v1.0.0/install.sh | bash
```

You can [read the script](install.sh) first, or clone and run it yourself:
`git clone --branch v1.0.0 https://github.com/JunyongPark97/crewers && cd crewers && ./install.sh`

To use it from your phone as well, install Tailscale (free for personal use) on the Mac and the phone and sign in with the same account: [Mac](https://tailscale.com/download/mac) · [iPhone](https://tailscale.com/download/ios) · [Android](https://tailscale.com/download/android). If you only use it on the Mac, you don't need Tailscale.

<p align="center"><img src="docs/demo.gif" alt="demo" width="300"></p>

## Make it look like your messenger

Pick a theme from **🎨 Theme**: KakaoTalk, WhatsApp, Discord, Slack, LINE or Telegram style, or the default. Then change the button colour, your bubble colour and the background, or just ask your secretary ("make it dark", "make it look like Instagram DMs", "give Tori red hair"). A look your staff makes shows after you press **Apply**, and **Turn off the custom look** (or `crewers plain`) undoes it.

<p align="center"><img src="docs/themes.png" alt="KakaoTalk-style and WhatsApp-style themes" width="600"></p>

## Your first 5 minutes

1. Paste the command above into Terminal. If Claude Code isn't installed, it offers to install it for you.
2. Sign in once in the browser. This sign-in is for your agents and is kept apart from your usual Claude settings.
3. Your team opens in the browser.
4. Tap **Writer**, **Researcher** or **Planner** to invite your first agent, then say hi.
5. For your phone: install Tailscale there, run `crewers phone`, scan the QR, enter the 8-digit code once, and add it to your Home Screen.

Later, `crewers open` opens it again, `crewers stop` and `crewers start` turn it off and on, and `crewers uninstall` removes everything.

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

Not affiliated with Anthropic, Kakao, Meta (WhatsApp), Discord, Slack (Salesforce), LINE or Telegram. The themes only borrow colours and bubble shapes; no logos or icons are included. Names belong to their owners. MIT license.
