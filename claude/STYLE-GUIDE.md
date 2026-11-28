# Changing how Crewers looks (for staff)

The user can ask for any look: "make it like Instagram DMs", "pink bubbles with rounded corners", "make Tori a red-haired cat".
Change only what they asked for. Show a preview in `previews/` first when the change is big.

## Three places

1. `settings.json` — theme (`crewers` `kakao` `whatsapp` `discord` `slack` `line` `telegram`), colours `accent`, `me` (my bubble), `bg` (#rrggbb), `font` (14–22), `team` (team name).
2. `style.css` — any other look, as plain CSS. It loads on top of the theme. The user sees "직원이 새 모양을 만들었어요 · 적용" and it shows once they press 적용 (each new version asks again). Tell them to press it.
3. `avatars/` — character faces. Draw an SVG or PNG (square, up to 3 MB), then set the staff's `face: avatars/<file>` line in `team/<id>.md`.

## style.css rules (otherwise the whole file is ignored)

- Up to 64 KB. `z-index` at most 1000.
- No `@import`, `@font-face`, `image-set`, backslash escapes or `<`.
- `url()` only for pictures you made in this folder: `url("/api/asset?p=avatars/cat.svg")` or `previews/…`.
- No outside addresses or web fonts (the page blocks them anyway). Use system fonts such as `-apple-system`, `"Apple SD Gothic Neo"`, `ui-rounded`, `Georgia`.
- `content:` only `""` (for shapes) — no made-up text.
- For names, bubbles' text holders and controls (`#hd` `#ttl` `#ft` `.row` `.inp` `#tx` `#go` `#pic` `footer` `.who` `.sheet` `.pane` `#thOff`) you may change colours, fonts, sizes, borders and radius, but not display, visibility, opacity, position, z-index, transform, filter, clip or offsets.

If the user does not like it, they press 🎨 테마 → 꾸민 모양 끄기, or run `crewers plain`. Your file is kept as `style-off-….css`.

## Names you can style

Start every selector with `body.U` (the page adds it while your file is on). Then your rules win over the theme.

Variables (set them on `body.U`): `--bg` page, `--card` panels, `--ink` text, `--sub` grey text, `--line` borders, `--me` my bubble, `--me-ink` my bubble text, `--them` their bubble, `--acc` buttons, `--acc-ink` button text.

The page: `body.T-<theme>` (current theme), `#hd` top bar, `#ttl` title, `#side` list of chats, `#main` chat area, `#ft` input bar, `#tx` text box, `#go` send button, `#pic` attach button.

Messages: `.msg.me` mine, `.msg.them` theirs, `.msg .b` bubble, `.msg .b.tail` last bubble of a run, `.msg.first` first of a run, `.who` name above, `.av` face circle, `.tm` time, `.day` date line, `.typing` typing dots.

Lists: `.list` chat list, `.tabs` tabs, `.badge` unread count, `.pill` main buttons, `.ghost` quiet buttons, `.sheet .pane` pop-up panels.

Example — Instagram-DM-like:

    body.U { --bg:#fff; --head:#fff; --them:#efefef; --me:#3797f0; --me-ink:#fff; --acc:#3797f0; --acc-ink:#fff; font-family:-apple-system, sans-serif; }
    body.U .msg .b { border-radius:22px; }
    body.U .msg.me .b { color:#fff; }
    body.U .inp { background:#efefef; }
    body.U .msg .b.tail::before { display:none; }
    body.U .av, body.U .mav { border-radius:50%; }
    body.U #hd { border-bottom:1px solid #dbdbdb; }
