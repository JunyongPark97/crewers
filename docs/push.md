# Phone notifications (optional)

Off by default. When on, your phone gets a short notification when a crew member replies.

## What it needs

- `pip install "cryptography>=44,<47"` for the Python that runs `crewers-server`. Without it the feature stays off and nothing else changes.
- HTTPS. Browsers only allow push on a secure page. Use Tailscale Serve (see [remote-access.md](remote-access.md)), for example `tailscale serve --bg 8750`, and open the `https://<machine>.<tailnet>.ts.net` address on your phone.
- iPhone/iPad: iOS 16.4 or later, and you must open the page in Safari, tap Share > **Add to Home Screen**, then open crewers from the Home Screen icon and turn notifications on there. Push does not work in a normal Safari tab.
- Android (Chrome) and desktop browsers work from a normal tab.

## What is sent

- Only the notification title (up to 60 characters, e.g. the crew member's name) and the first 120 characters of the reply.
- Never files, images, attachments or the full conversation.
- The message is end-to-end encrypted (RFC 8291) to your browser. The push service (Google, Apple, Mozilla or Microsoft) delivers it but cannot read it. It expires after 10 minutes if your phone is offline.
- Only these push services are accepted: `fcm.googleapis.com`, `updates.push.services.mozilla.com`, `web.push.apple.com`, `*.notify.windows.com`. At most 5 devices are kept.

## Files

- `<crewers home>/server/vapid.json` — the server's signing key (mode 600).
- `<crewers home>/server/push.json` — the subscribed devices (mode 600).

## How to turn it off

- In the page: the notifications switch (calls `POST /api/push/off`, which removes every subscribed device).
- Or delete `<crewers home>/server/push.json`.
- Or turn off notifications for the site / Home Screen app in your phone's settings.
- To stop it entirely, uninstall `cryptography` or delete both files above.
