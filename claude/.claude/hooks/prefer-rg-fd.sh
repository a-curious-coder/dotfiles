#!/usr/bin/env bash
# PreToolUse(Bash): block grep/find in command position; rg and fd replace them.
# Replaces the CLAUDE.md prose rule, so the rule costs no context and cannot be ignored.
cmd=$(jq -r '.tool_input.command // empty')
# Drop quoted strings so a pattern like "find me" does not count.
bare=$(printf '%s' "$cmd" | sed -E "s/\"([^\"\\]|\\.)*\"/ /g; s/'[^']*'/ /g")
if printf '%s' "$bare" | grep -qE '(^|[|;&(`]|\$\()[[:space:]]*(sudo[[:space:]]+|xargs[[:space:]]+)?(grep|egrep|fgrep|find)([[:space:]]|$)'; then
  echo "Use rg instead of grep and fd instead of find (also mid-pipe). fd skips gitignored and hidden files: add -H -I for a full sweep. Prefer the Grep/Glob tools when present." >&2
  exit 2
fi
exit 0
