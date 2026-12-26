# What the AI setup already has

Before you build a tool or start a side task, look here. If it exists, use it. If the work is not the task, say so.
Paths are for the Mac. `dot` = `~/Projects/personal/dotfiles`. The rot check tests each full path below.

| What | Starts | Config |
|---|---|---|
| Hooks: guards and session helpers | Claude Code events | `~/.claude/settings.json`, `~/.claude/hooks` |
| gauntlet: a red repo check blocks "done" | Stop hook, through hookd | `.claude/gauntlet` in each repo under `~/Projects/personal` |
| hookd: answers the Stop and PostToolUse hooks | LaunchAgent at login | `~/Projects/personal/dotfiles/scripts/hookd.py`, `~/Projects/personal/dotfiles/scripts/hookd-setup.sh` |
| page-drop: publishes HTML pages to the tailnet | hookd, on each `pages/` write; or `page-drop` | `~/.local/bin/page-drop`, `~/Projects/personal/dotfiles/pages-theme/RULES.md` |
| herdr: runs the agent sessions | LaunchAgent at login | `~/.config/herdr/config.toml` |
| The Windows PC and its WSL: herdr, Claude installs, drives, media, backups | read before work on groot-windows | `~/Projects/personal/dotfiles/docs/windows-pc.md` |
| notify-discord: tells Callum a session is ready | `notify-discord "<message>"` | `~/Projects/personal/dotfiles/bin/.local/bin/notify-discord` |
| VoiceType: voice control of herdr sessions | LaunchAgent; `install.sh` builds it | `~/Projects/personal/voice-type/README.md` |
| brief: a vault note and a page with the one next move on PRs and reviews | `brief`; `brief text` for the list | `~/.local/bin/brief`, `~/.config/cards-canvas/brief_page.py` |
| feed-watch: digest of new posts to learn from | LaunchAgent, 08:30, 12:30, 17:30 | `~/Projects/personal/feed-watch/sources.toml` |
| commit-review: Callum reviews a commit in the browser | hook on `git commit` | `~/Projects/personal/commit-review/README.md` |
| ai-doctor: checks and repairs this setup | session start | `~/.claude/hooks/ai-doctor.py` |
| Skills (Whetstone: card work) | `/<name>` | `~/.claude/skills`, `~/Projects/personal/whetstone/README.md` |
| Private feature maps across codebases | Automatic on relevant code tasks. Check source, update verified journeys and log local feedback. Codex `$feature-map`, Claude `/feature-map` | `~/.agents/skills/feature-map/SKILL.md`, `~/.claude/skills/feature-map/SKILL.md` |
| Card gates before a commit or PR | by hand, in order | `~/Projects/personal/whetstone/PROTOCOL.md` |
| sd: issue tracker, for all work that outlives a session | `sd`; `sd prime` at session start | `.seeds/` in each repo |
| Rot check: CLAUDE.md and this map stay true | dotfiles gauntlet, `scripts/doctor.sh` | `~/Projects/personal/dotfiles/scripts/check-setup-claims.sh` |

Add or remove a row when you add or remove a feature.
