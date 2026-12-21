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

## Share a page with every device

```bash
page-drop            # sends <git root>/pages to the page store, prints its URL
```

The store is `C:\Users\callu\pages` on groot-windows, served at https://pages.chimera-tiyanki.ts.net (personal tailnet only) by a second Tailscale node, `pages`. The scheduled task `pages tailnet node` starts it at boot. `scripts/pages-index.ps1` rebuilds the newest-first index after each drop. The node's state is in `C:\Users\callu\.pages-node`; stop it by ending that task.
