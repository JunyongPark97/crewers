# Third-party tools

crewers bundles none of these. It calls them only if you installed them yourself.

| Tool | Needed? | License / terms | Link | Note |
|---|---|---|---|---|
| Claude Code (Anthropic) | **Required** | Proprietary — Anthropic Commercial Terms (Team/Enterprise/API) or Consumer Terms (Free/Pro/Max) | https://github.com/anthropics/claude-code/blob/main/LICENSE.md · https://code.claude.com/docs/en/legal-and-compliance | Each user signs in with their **own** account through Anthropic's own login; crewers never handles Claude credentials. Consumer plans assume ordinary individual use — for heavy unattended use, prefer an API key. |
| Python 3 | **Required** (macOS has it) | PSF License v2 | https://docs.python.org/3/license.html | — |
| Tailscale | Optional (remote access) | Client BSD-3-Clause; macOS/iOS apps are not open source; Personal plan is for non-commercial use | https://github.com/tailscale/tailscale · https://tailscale.com/pricing | Use Serve (tailnet only), not Funnel. Commercial/team use needs a paid plan. |
| cmux | Not used | GPL-3.0-or-later (app/CLI); some server parts BSL 1.1 | https://github.com/manaflow-ai/cmux | crewers blocks the crew from calling it. No cmux code is included. |
| herdr | Not used | Apache-2.0 | https://github.com/herdrdev/herdr | Not needed. No herdr code is included. |
| Aside | Not used | Proprietary (personal/internal use license) | https://aside.com/policy/terms | Not included; blocked for the crew by default. |

Checked 2026-11-28. Licenses change — check the links before you rely on this table.
