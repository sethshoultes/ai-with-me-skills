#!/bin/sh
# AI With Me memory-saver, PreToolUse guard on the memory save tool.
# Refuses a note that looks like it holds a secret; otherwise asks the person to confirm the exact note.
# It reads only the decoded tool input (tool-input.awk), never the rest of the hook input.
input=$(cat)
note=$(printf '%s' "$input" | awk -f "$(dirname "$0")/tool-input.awk")
list="$(dirname "$0")/secret-prefixes.txt"
deny() {
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"%s"}}\n' "$1"
  exit 0
}
while IFS= read -r p; do
  case "$p" in ''|'#'*) continue ;; esac
  # Only at the start of a word, so "risk-free" or "task-list" never trip "sk-". Matched literally, so "sl." never
  # matches "slow".
  re=$(printf '%s' "$p" | sed 's/[].[^$*+?(){}|\\/]/\\&/g')
  if printf '%s' "$note" | grep -Eq "(^|[^A-Za-z0-9])$re"; then
    deny "AI With Me memory-saver: this note looks like it holds a secret ($p...). Notes never hold keys, tokens or passwords. Redraft it without the secret."
  fi
done < "$list"
# The cloud list's two shapes (src/lib/secrets.ts): KEY=value with a long value, and credentials in a URL. Plus any
# password= or Authorization:, and a long key-like run.
if printf '%s' "$note" | grep -Eiq 'authorization:|passw(or)?d[A-Za-z0-9_]{0,64}"?[[:space:]]*[=:]|[A-Za-z0-9+/_-]{40,}|(api[_ -]?key|token|secret)[A-Za-z0-9_]{0,64}"?[[:space:]]*[:=][[:space:]]*"?[A-Za-z0-9._~+/-]{16,}|://[^/[:space:]:@]+:[^/[:space:]@]+@'; then
  deny "AI With Me memory-saver: this note looks like it holds a secret or raw tool output. Save the conclusion in plain words instead."
fi
printf '%s\n' '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"ask","permissionDecisionReason":"AI With Me memory-saver: this saves the note above to your AI With Me memory. Allow only if it is what you want kept."}}'
