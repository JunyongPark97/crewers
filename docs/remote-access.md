# Phone access

The installer offers this as a normal step ("Use it from your phone too?"). You can also do it by hand.
crewers itself always listens on `127.0.0.1` only; the phone reaches it through **Tailscale Serve** inside your own tailnet (HTTPS, private). Never use Tailscale **Funnel** (public internet) for crewers — the installer refuses to continue if Funnel is on.

## What the installer does
1. Checks Tailscale is installed and signed in on the Mac (install it on the Mac and the phone, sign in with the same account).
2. Refuses if Funnel is on.
3. Reads this Mac's name and your Tailscale login from `tailscale status --json` and asks you to confirm the login. Only that login gets in from outside.
4. Runs `tailscale serve --bg --https=8443 http://127.0.0.1:8750` (one port only).
5. Writes `server/public-host` and `server/owner.txt` (mode 600) and creates a random 8-digit **entry code** in `server/entry-code.txt` (mode 600).
6. Shows the phone address as a QR code in the terminal and on the local page ("📱 Open on phone"). The QR holds the address only — never the code or a login link.

## Getting in from the phone
- Requests through Serve must carry your Tailscale login (`Tailscale-User-Login`) **and** come from a device registered with the entry code.
- The first time on a new device you type the entry code once; the device then gets an HttpOnly cookie for 90 days.
- 5 wrong codes in 10 minutes → locked for the rest of the 10 minutes. Codes are compared in constant time.
- The 5-try limit is shared, so someone who can reach the address could lock you out for 10 minutes by guessing wrong on purpose. Your tailnet policy (below) keeps others from reaching it at all.

## Lock it down further (recommended)
In your tailnet policy, allow only your own devices to reach port 8443 on this Mac. If you share the Mac with someone (Share), `autogroup:shared` is a source you can allow or deny; avoid broad `"src": ["*"]` rules — `*` includes shared users.

## Turn it off
```
tailscale serve --https=8443 off
```

## Limits — read this
- Any program on this Mac — run by you **or by another macOS user** — can reach `127.0.0.1:8750` and could fake the Tailscale login header. That alone is not enough: the entry-code device cookie is also required. Keep `server/` (mode 700) private.
- The local login link from `crewers-server url` works once and expires in 10 minutes. Do not paste it into chats.
