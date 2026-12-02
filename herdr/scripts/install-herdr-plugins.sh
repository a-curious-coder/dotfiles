#!/usr/bin/env bash
# Reinstalls this machine's herdr plugin set on a fresh machine. herdr has no
# declarative plugin config (config.toml only sets keybindings/UI for plugin
# actions) — plugins are installed imperatively via `herdr plugin install`,
# so this script just replays that. Pin refs so a plugin doesn't silently
# change behavior between machines; re-run `herdr plugin list` and update
# this file when you install/upgrade something.
set -euo pipefail

install() {
  herdr plugin install "$1" --ref "$2" -y
}

# Regenerate the list below from the live install (keeps it from drifting):
#   jq -r '.[] | select(.source.kind=="github") | "install \(.source.owner)/\(.source.repo)\(if .source.subdir then "/"+.source.subdir else "" end) \(.source.resolved_commit)"' ~/.config/herdr/plugins.json | sort -f

install ChmaraX/herdr-nvim                               e2ec32e7bbbb1eefd64363414b5806f84eedd6bc
install devswha/ovis                                     c3361acb771b28c29b5a6b02cf9a536d250b0510
install kryptamine/herdr-auto-title                      d01fe9f8d453120d17f6ea37845def420bcced9e
install mattyan1053/herdr-compose                        008162eef69ca393ee329e57e5aed97ffbcfa554
install mo-arvan/herdr-claude-auto-retry                 5c43811e3fd94f33e271c3550a378ce2d4bb43c2
install nicosuave/memex                                  649355e4b442de9b63c24a3702f5c765233a84e4
install ntindle/herdr-resurrect                          461e866cc772e156e39b94d085701972e24761af
install Numbered-com/herdr-ports                         bada711cac11c2243600019446c8a68216415569
install paulbkim-dev/vim-herdr-navigation                820d48f5d9c9a7dece6a4bebfa3982ec30bbfbb7
install razajamil/herdr-plugin-workspace-manager         8302970a088b8dff4aca9a3d9034907d66be80a7
install uwuclxdy/clauth/herdr-plugin                     823b89a07f958ccb5055696eda73f07b6f59bb99
install wyattjoh/herdr-plugin-gh-pr                      6fe22de9a90c569f2186595cfddc3707f55ba1bd

# Local plugins (own repos, linked not installed):
#   herdr plugin link ~/Projects/personal/herdr-plugin-manager

echo "Installed."
