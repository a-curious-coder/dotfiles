<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://shieldcn.dev/header/graph.svg?title=dotfiles&subtitle=Plain-text+configs+for+macOS+and+Linux%2C+Neovim%2C+herdr+and+zsh%2C+managed+with+GNU+Stow&logo=gnu&align=left&mode=dark" />
    <img alt="dotfiles" src="https://shieldcn.dev/header/graph.svg?title=dotfiles&subtitle=Plain-text+configs+for+macOS+and+Linux%2C+Neovim%2C+herdr+and+zsh%2C+managed+with+GNU+Stow&logo=gnu&align=left&mode=light" />
  </picture>
</p>

<p align="center">
  <a href="https://github.com/a-curious-coder/dotfiles/actions/workflows/quick-checks.yml"><img alt="CI status" src="https://shieldcn.dev/github/ci/a-curious-coder/dotfiles.svg?workflow=quick-checks.yml&branch=main&variant=secondary" /></a>
  <a href="https://github.com/a-curious-coder/dotfiles/commits/main"><img alt="Last commit" src="https://shieldcn.dev/github/last-commit/a-curious-coder/dotfiles.svg?variant=secondary" /></a>
  <a href="LICENSE"><img alt="License" src="https://shieldcn.dev/github/license/a-curious-coder/dotfiles.svg?variant=secondary" /></a>
  <img alt="Managed with GNU Stow" src="https://shieldcn.dev/badge/managed%20with-GNU%20Stow.svg?variant=secondary&logo=gnu" />
</p>

Personal configurations managed with GNU Stow. Plain text, portable,
version-controlled.

## Quick start

```bash
git clone git@github.com:a-curious-coder/dotfiles.git ~/.dotfiles
cd ~/.dotfiles
./bootstrap.sh            # tools + stow
```

Stow packages by hand instead:

```bash
# Everyday
stow zsh starship nvim ghostty claude direnv herdr yazi btop lazygit lazydocker fastfetch

# Hyprland desktop (Linux only)
stow hypr kanshi waybar rofi swaync wlogout

# macOS only
stow llama opencode hammerspoon
```

Remove a package with `stow -D <package>`.

On Windows there is no stow and symlinks need admin rights. Run `scripts/claude-windows.sh` in Git Bash to set up the `claude` package.

Codex follows the same rules, skills and hooks as Claude: run `scripts/codex-sync.sh` after a change in `~/.claude`.

Full install options live in [SETUP.md](SETUP.md); day-to-day commands in
[docs/operations.md](docs/operations.md).

## Philosophy

Configs follow [Kepano's principles](kepano-philosophy.md): file over app,
radical minimalism, reduced friction, intentional constraints, clarity over
cleverness. Prefer deletion over addition; add abstraction only when it removes
real duplication.

Style and decision guidance lives in [style-guide.md](style-guide.md).

## Structure

Each directory below is a stow package — `stow <package>` symlinks it into
`$HOME`. Grouped by which OS(es) it applies to; `bootstrap.sh` gates
installation the same way.

**Shared (any OS)**

| Package | Contents |
|---------|----------|
| `btop/` | Resource monitor |
| `claude/` | Global Claude Code preferences (`~/.claude`) |
| `direnv/` | direnv config |
| `fastfetch/` | System info |
| `ghostty/` | Terminal emulator |
| `herdr/` | Herdr terminal multiplexer config + user service (replaced tmux) |
| `lazydocker/` | Docker TUI |
| `lazygit/` | Git TUI |
| `nvim/` | Neovim |
| `starship/` | Shell prompt |
| `yazi/` | Terminal file manager |
| `zsh/` | Shell config, aliases, functions |

**Linux / Hyprland only**

| Package | Contents |
|---------|----------|
| `hypr/` | Hyprland compositor |
| `kanshi/` | Wayland display profiles |
| `rofi/` | Application launcher |
| `swaync/` | Notification centre |
| `voxtype/` | Voxtype dictation config |
| `waybar/` | Status bar |
| `wlogout/` | Logout menu |

**macOS only**

| Package | Contents |
|---------|----------|
| `llama/` | llama.cpp local model server config |
| `opencode/` | opencode config (routed through the local llama.cpp server) |
| `hammerspoon/` | `Option+Space` menu: create an Obsidian note or find a file (macOS, `brew install --cask hammerspoon`) |

Not stow packages:

| Path | Contents |
|------|----------|
| `bin/` | Standalone utilities (`cloak.py`) |
| `docs/` | Repo docs (operations, refinement checklist) |
| `scripts/` | Repo maintenance (`doctor.sh`, `check-shell.sh`) |
| `transcription-stack/` | Offline dictation daemon — see its own [README](transcription-stack/README.md) |

## Scripts

| File | Purpose |
|------|---------|
| `bootstrap.sh` | Install + stow in one command |
| `install-modern-tools.sh` | Install CLI tools (oh-my-zsh + plugins, shellcheck, glow, mise, dust, navi, posting, …) |
| `detect-platform.sh` | Platform detection used by the setup scripts |
| `scripts/doctor.sh` | Run the repo health checks |
| `scripts/check-shell.sh` | `shellcheck` the maintained shell scripts |
| `scripts/check-stow-targets.sh` | Assert every package installs only dot-prefixed paths |

## Neovim

Requires Neovim >= 0.11, Node.js, ripgrep, fd, and a Nerd Font.

- Keymaps: find/search on `<leader>f*`, UI toggles on `<leader>u*`
- Markdown: `gf` follows `[[wikilinks]]` (including `[[note#heading]]`)
- Markdown reading: `<leader>um` read view, `<leader>uM` split preview
- Terminal: `<leader>tt` toggles a floating terminal
- Telescope: repo-scoped pickers by default, toggle with `<leader>fT`

## direnv

zsh initialises `direnv` after `zoxide`, so project `.envrc` files load on `cd`.
Run `direnv allow` once per project after creating or changing an `.envrc`.

For `nourish-organisations`, direnv is required so Rails uses the Docker
Postgres host and repo-pinned `pg_dump`. A loaded shell should show:

```bash
which pg_dump
echo "$EXPECTED_PG_DUMP_VERSION"
```

```text
/opt/homebrew/opt/postgresql@16.10/bin/pg_dump
16.10
```

## License

[MIT](LICENSE)
