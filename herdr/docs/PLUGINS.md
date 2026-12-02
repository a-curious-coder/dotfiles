# Herdr plugins

This document tells you how to use each herdr plugin on this machine. It
follows Simplified Technical English (ASD-STE100). Sentences are short.
Sentences give one instruction or one fact. Words repeat on purpose.

Config file: `~/.config/herdr/config.toml` (this repo:
`herdr/.config/herdr/config.toml`).

To see all installed plugins, run this command:

```
herdr plugin list
```

Note: these plugins were removed because other plugins do the same job:
`flock.farm`, `herdr.collie`, `mirror`, `devswha.herdr-web-ui` (now Ovis),
`chmarax.gitview` and `herdr-file-viewer` (now herdr-sidebar).

Note: `structupath.guard` (Guard) was installed, then removed. It got in the way.

Note: these plugins were removed on 2026-12-02 to reduce overlap or because they were not used:
`tdi.worktree-setup`, `herdr-workflows`, `furkankly.zoetrope`, `persiyanov.reviewr`,
`annotate`, `seeun.blueprint`, `jt.command-palette`, `herdr-keys`, `fullerzz.sesh`,
`herdr-focus-notify`.

Note: these TUI-only plugins were removed on 2026-12-02 because herdr is used mostly
through Ovis, which does not show herdr panes, popups or sidebar badges:
`herdr-sidebar`, `zenbu-labs.terminal-browser`, `termscope`, `triage`, `ohmyzsh.shell`,
`cmc.iris` (unlinked; its repo stays).

Note: `herdr.auto-title` was replaced on 2026-12-02 by `herdr-automatic-rename`, which does the same job.

Note: `unit1.claude-usage` (Claude Usage) was installed, then removed.
herdr's own built-in display already shows Claude usage. The plugin's
sidebar row was a duplicate of that.

## devswha.ovis — Ovis

Source: `github:devswha/ovis` (was `devswha/herdr-web-ui`)

### Purpose

This plugin lets you see and drive your agent panes from a browser or a
phone. It replaces Collie, Mirror and the old herdr web UI.

### How to use it

1. Ovis starts on its own when herdr starts.
2. To connect a phone, run
   `herdr plugin action invoke phone --plugin devswha.ovis`. Scan the QR
   code.
3. To check it, run
   `herdr plugin action invoke status --plugin devswha.ovis`.
4. To stop it, run
   `herdr plugin action invoke stop --plugin devswha.ovis`.

## vim-herdr-navigation — Vim Herdr Navigation

Source: `github:paulbkim-dev/vim-herdr-navigation`

### Purpose

This plugin lets you move between Neovim splits and herdr panes with one
set of keys. You do not need one key set for Neovim and a different key
set for herdr.

### How to use it

1. Press `ctrl+h`, `ctrl+j`, `ctrl+k`, or `ctrl+l`.
2. If Neovim has a split in that direction, focus moves to that split.
3. If Neovim is at the edge of its splits, focus moves to the next herdr
   pane in that direction.
4. The same four keys also move focus between herdr panes when you are not
   in Neovim.

### Setup notes on this machine

This repo does not use the file that vim-herdr-navigation suggests
(`editor/nvim.lua`). That file falls back to tmux commands that are not
installed here. This repo uses its own file:

`nvim/.config/nvim/lua/herdr-nav.lua`

This file loads on Neovim startup. You do not need to do anything more.

Caveat: binding `ctrl+l` and `ctrl+k` this way can block your shell's own
`ctrl+l` (clear screen) and `ctrl+k` (delete to end of line) inside plain
shell panes. This is a known trade-off, not a bug.

## claude-auto-retry — Claude Auto Retry

Source: `github:mo-arvan/herdr-claude-auto-retry`

### Purpose

This plugin waits for you when Claude Code hits a rate limit. When the
rate limit clears, the plugin resumes Claude Code on its own. You do not
need to watch the pane and retry by hand.

### How to use it

Do nothing. This plugin works on its own, in the background, once it is
watching a pane.

This machine ran this setup command once:

```
herdr plugin action invoke claude-auto-retry.watch-all
```

This command attached the plugin to every open Claude Code pane. New
Claude Code panes are picked up on their own after this. You do not need
to run the command again.

### Other commands, if you need them

- `herdr plugin action invoke claude-auto-retry.status` — show which panes
  the plugin is watching.
- `herdr plugin action invoke claude-auto-retry.arm` — watch only the
  pane you are focused on.
- `herdr plugin action invoke claude-auto-retry.stop` — stop watching all
  panes.
- `herdr plugin action invoke claude-auto-retry.logs` — show the plugin's
  log.

### Caveat

The plugin only acts when herdr reports that a pane has stopped. It does
not act while Claude Code is still working. If Claude Code is not in a
resumable state right when the rate limit clears, the plugin's auto-typed
message may not land. This is rare.

## gh-pr — GitHub PR Status

Source: `github:wyattjoh/herdr-plugin-gh-pr`

### Purpose

This plugin shows the pull request status for the branch in your focused
pane. It shows this status as a small label in the sidebar, for example
`#123 ✓`.

### Label icons

- `✓` — checks passed
- `✗` — checks failed
- `●` — checks running
- `◆` — review requested or changes requested
- `⊘` — no pull request found
- `⟳` — the plugin is refreshing the status now

### How to use it

1. Look at the sidebar row for a pane. If the pane's branch has a pull
   request, you see a label like `#123 ✓`.
2. To open that pull request in your browser, focus the pane and press
   `prefix+o`.
3. To force a refresh now, press `prefix+shift+g`. (The label also
   refreshes on its own, but at most once every 30 seconds.)

### Setup notes

Setup is already done on this machine:

- The sidebar row is turned on in `config.toml`, under
  `[ui.sidebar.agents]`.
- This plugin needs `gh` (the GitHub CLI) signed in. Check sign-in with:
  `gh auth status`
- This plugin needs `bun`. `bun` was installed with `mise`.

#### Known gotcha: herdr cannot see `mise`-installed tools by default

herdr runs plugin commands with a minimal `PATH`. This `PATH` does not
include mise's shim folder. This means a command like `bun`, installed
only through `mise`, is not found, even though it works in your normal
terminal.

Symptom: every action log for this plugin shows this error:
`No such file or directory (os error 2)`

Fix used on this machine: a symlink was added so `bun` is on the `PATH`
that herdr does use.

```
ln -s "$(mise which bun)" /opt/homebrew/bin/bun
```

`/opt/homebrew/bin` was picked because the `herdr` program itself already
runs from that folder. If a future plugin needs another `mise`-only tool,
use the same fix: symlink that tool into `/opt/homebrew/bin`.

## herdr-automatic-rename — Automatic Rename

Source: `github:qu8n/herdr-automatic-rename`

### Purpose

This plugin names each tab after its work. A shell tab gets the directory,
branch and program. An agent tab gets the task that the agent reports. Each
named agent also shows its name on its pane border.

### Setup on this machine

1. The zsh hook is in `zsh/.zshrc`. It renames the tab when a command starts.
   It does nothing outside a herdr pane.
2. `prompt_new_tab_name = false` is set in `config.toml`. A typed tab name
   stops automatic naming for that tab.
3. The settings file is
   `herdr/.config/herdr/plugins/config/herdr-automatic-rename/config.sh`.
   Jump-number prefixes (`[2] api`) are off, because Ovis does not use them.

### How to use it

1. To see why a tab has its name, run:
   `herdr plugin action invoke herdr-automatic-rename.doctor`
2. To put a renamed tab back on automatic naming, run:
   `herdr plugin action invoke herdr-automatic-rename.reset`

## New keybindings added for this setup

| Key | Plugin | Action |
| --- | --- | --- |
| `ctrl+h` / `ctrl+j` / `ctrl+k` / `ctrl+l` | vim-herdr-navigation | move focus left / down / up / right |
| `prefix+o` | gh-pr | open focused pane's pull request |
| `prefix+shift+g` | gh-pr | force-refresh pull request status |

