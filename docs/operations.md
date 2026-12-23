# Operations

High-signal commands for common repo tasks.

## Jump to the repo

```bash
z dotfiles
```

## Bootstrap a new machine

```bash
./bootstrap.sh
```

## Stow common packages

```bash
stow git zsh starship nvim ghostty claude direnv herdr yazi
```

## Stow Linux desktop packages

```bash
stow hypr kanshi waybar rofi swaync wlogout
```

## Stow macOS-only packages

```bash
stow llama opencode
```

## Run repo checks

```bash
./scripts/doctor.sh
```

## Dry-run a stow operation

```bash
stow -nvt "$HOME" <package>
```

## Remove a package

```bash
stow -D <package>
```

## Hooks answered by hookd

```bash
scripts/hookd-setup.sh                       # install or restart; also points Claude's hooks at it
curl -s http://127.0.0.1:8789/health         # is it up?
```

`scripts/hookd.py` answers Claude Code's Stop and PostToolUse hooks over HTTP, so no process starts per hook (about 1 ms against 40 ms to 9 s). It runs each repo gauntlet in the background as files change, so a stop usually finds its verdict ready, and it publishes HTML sketches with `page-drop` on its own thread. Mac: LaunchAgent `com.callum.hookd`, log `~/Library/Logs/hookd.log`. Windows: scheduled task `hookd`. A down hookd makes Claude skip those hooks silently, so the SessionStart hook warns and the setup check fails. Codex has no HTTP hooks and keeps the command versions (`gauntlet.sh`, `page-drop-stop.sh`).

After an agent commits 20 or more lines of code, hookd names the gates that did not see that code: `teach-back`, `mutate-changed`, `code-review`. It does not block the commit. Each gate sends `POST /gate`, and hookd writes the record to `.git/gates.json`. Small commits and commits with no code files get no message.

## herdr starts at boot on Windows

```bash
powershell -File scripts/herdr-boot.ps1          # make herdr's own task start at boot, before sign-in
```

herdr registers a `herdr-server` task that runs at sign-in. The script keeps herdr's action and changes it to start at boot (S4U, priority 4), so a reboot brings herdr, its web UI and its restored Claude panes back with no sign-in. `herdr update` can put the sign-in trigger back; doctor runs the script with `-Check` on Windows and fails if it did. The task before the change is saved at `~/herdr-server.task-backup.xml`.

## Share a page with every device

```bash
page-drop            # uploads <git root>/pages to the page store, prints its URL
page-drop file.html  # uploads one file and its folder's CSS
```

Claude does not need the command: the `page-drop-hook.sh` PostToolUse hook runs it for every HTML sketch it writes.

The store is `C:\Users\callu\pages` on groot-windows. `scripts/pages-server.py` serves it on `127.0.0.1:8787`: GET reads, GET / lists pages newest first, PUT uploads (tailnet login header required). A second Tailscale node, `pages`, proxies https://pages.chimera-tiyanki.ts.net (personal tailnet only) to it. Two scheduled tasks start them at boot: `pages server` and `pages tailnet node`. The node's state is in `C:\Users\callu\.pages-node`. Stop either by ending its task.
