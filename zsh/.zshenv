zmodload zsh/datetime; ZSH_STARTUP_T0=$EPOCHREALTIME

# Source a tool's `init`-style output from a cache file instead of spawning it
# every startup; regenerates when the tool's binary is newer than the cache.
# Reset manually with: rm -rf ~/.cache/zsh-init
cached_init() {
    local bin="${commands[$1]:-$1}"; shift
    local cache="$HOME/.cache/zsh-init/${bin:t}-${${(j:-:)@}//\//_}.zsh"
    if [[ ! -s "$cache" || "$bin" -nt "$cache" ]]; then
        mkdir -p "${cache:h}"
        "$bin" "$@" > "$cache" 2>/dev/null || { rm -f "$cache"; return 1; }
    fi
    source "$cache"
}

[[ -f "$HOME/.cargo/env" ]] && . "$HOME/.cargo/env"
[[ -d "/opt/homebrew/bin" ]] && export PATH="/opt/homebrew/bin:/opt/homebrew/sbin:$PATH"
[[ -d "$HOME/.local/share/mise/shims" ]] && export PATH="$HOME/.local/share/mise/shims:$PATH"
[[ -d "/opt/homebrew/opt/postgresql@16.10/bin" ]] && export PATH="/opt/homebrew/opt/postgresql@16.10/bin:$PATH"

# WSL: /etc/wsl.conf sets appendWindowsPath=false (the full Windows PATH slows
# command lookup), so add back only the core Windows tool dirs.
if [[ -d /mnt/c/Windows/System32 ]]; then
    for _d in /mnt/c/Windows/System32 /mnt/c/Windows/System32/WindowsPowerShell/v1.0 "/mnt/c/Program Files/Tailscale"; do
        [[ -d "$_d" && ":$PATH:" != *":$_d:"* ]] && PATH="$PATH:$_d"
    done
    unset _d; export PATH
fi

# Enable OpenCode's no-key Exa web-search tool for local models.
export OPENCODE_ENABLE_EXA=1

# Load machine-local secrets/env overrides (not tracked in git).
# Sourced here (not just .zshrc) so vars are available in ALL zsh contexts:
# interactive, non-interactive, login, non-login — including herdr plugin
# commands and hooks.
[[ -f "$HOME/.zshrc.env" ]] && source "$HOME/.zshrc.env"
