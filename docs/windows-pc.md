# The Windows PC (groot-windows) and its WSL

Read this before you work on the Windows PC. The feature map (`docs/feature-map.md`) covers the Mac.
`%USERPROFILE%` is the Windows home. `~` in WSL is the Linux home.

## Layout

| What | Where | Notes |
|---|---|---|
| Dotfiles, Windows clone | `%USERPROFILE%\dotfiles` | Windows Claude hooks run from here. |
| Dotfiles, WSL clone | `~/.dotfiles` | Stowed into `~`. |
| Mac path alias | `~/Projects/personal/dotfiles` | A junction on Windows and a symlink in WSL, so imports written for the Mac resolve here. |
| Claude Code, Windows | `%USERPROFILE%\.local\bin\claude.exe` (native) | herdr starts this one. |
| Claude Code, WSL | `~/.local/bin/claude` (native) | Do not install with npm: the auto-updater keeps it native only when `installMethod` is `native` in `~/.claude.json`. |
| Claude settings, Windows | `%USERPROFILE%\.claude\settings.json` | Made by `scripts/claude-windows.sh`. A WSL session started in `%USERPROFILE%` also loads this file as project settings, so every Windows-only hook has a guard that exits 0 on Linux. |
| Claude settings, WSL | `~/.claude/settings.json` | A real file, not tracked in git. |
| sd issues for this PC | `.seeds/` in the dotfiles repo | Start with `sd ready`. |

## herdr (agent sessions)

- The server runs as the scheduled task `herdr-server` (S4U logon, Session 0), so it runs without a sign-in.
- Binary: `%USERPROFILE%\.herdr\packages\standalone\releases\<version>\herdr.exe`. Config: `%APPDATA%\herdr\config.toml`. Panes start PowerShell.
- Control it with `herdr workspace|tab|pane|agent ...` (`herdr --skill` prints the guide). Start an agent in a new workspace's root pane with `herdr agent start <name> --kind claude --pane <id> -- --model opus`.
- Its JSON output can hold unescaped backslashes in Windows paths. Replace `\` before you parse it with `jq`.
- Long briefs: write a `BRIEF.md` in the project folder and prompt the agent to read it.

## Always-on services

- The scheduled task `WSL keepalive` (at boot and at logon) keeps WSL Ubuntu running. WSL uses systemd and mirrored networking, and `appendWindowsPath=false`. `.zshenv` adds back only System32, PowerShell and Tailscale.
- In WSL: `minidlna` (name "mimi", `media_dir=/mnt/i/Downloads`), `minidlna-tailnet` (announces it to the tailnet, rescans when idle), and a GitHub Actions runner. **Do not restart minidlna while the TV streams.** Check first: `ss -tn dst <tv-ip>`.
- hookd answers hooks on `127.0.0.1:8789`. Pages written in a project's `pages/` folder are published to the tailnet by page-drop, through the scheduled task `pages tailnet node`.
- `notify-discord "<message>"` posts to Callum's Discord. Use it when a long session is ready. The URL lives in `%USERPROFILE%\.config\notify\discord-webhook`, never in git.

## Drives and backups

| Drive | Type | Holds |
|---|---|---|
| C: | NVMe SSD | System, Docker disk image. `%USERPROFILE%\Downloads` is a junction to `I:\Downloads`. |
| I: | USB SSD, label "Immich" | The Immich library and `Downloads` (films and TV). It must stay plugged in. |
| E: | Internal HDD | The restic repository for Immich. |
| H: | Internal HDD | Not readable by Windows (probably a Linux file system). Unused. |

- The scheduled task `Immich nightly backup` runs restic at 03:00. Log: `C:\Immich\backup\backup.log`. It calls `WinGet\Links\restic.exe` and falls back to the newest restic package.
- There is no off-site copy yet.

## Known problems

- Since 2026-12-24 DPAPI fails for Callum's account (sd `dotfiles-f8a4`). Git Credential Manager, the ssh-agent and Credential Manager fail. Until it is fixed, push through the Mac: `ssh work` from Windows OpenSSH (`C:\Windows\System32\OpenSSH\ssh.exe`), then `git am` and push there.
- WSL `gh` is logged in to the work GitHub account only. It cannot push personal repos.
- UAC uses the secure desktop. An elevated change needs Callum at the PC to click Yes. Put all admin steps in one script and start it with `Start-Process powershell -Verb RunAs`.
- A winget upgrade without admin deletes its `WinGet\Links` alias. Developer Mode is now on, so new aliases can be made again.
