[[ -x /opt/homebrew/bin/brew ]] && cached_init /opt/homebrew/bin/brew shellenv
[[ -d "$HOME/.local/share/mise/shims" ]] && export PATH="$HOME/.local/share/mise/shims:$PATH"

# Added by Toolbox App
[[ -d "/Users/callummclennan/Library/Application Support/JetBrains/Toolbox/scripts" ]] && export PATH="$PATH:/Users/callummclennan/Library/Application Support/JetBrains/Toolbox/scripts"

if [[ -z "${TMUX:-}" ]]; then
  # Avoid startup lock contention from implicit `pyenv rehash`.
  (( $+commands[pyenv] )) && cached_init pyenv init --path --no-rehash
fi

# Added by Obsidian
[[ -d "/Applications/Obsidian.app/Contents/MacOS" ]] && export PATH="$PATH:/Applications/Obsidian.app/Contents/MacOS"

# direnv + pg16 PATH setup live in .zshrc (interactive shells source it right
# after this file); .zshenv covers non-interactive shells' PATH.
