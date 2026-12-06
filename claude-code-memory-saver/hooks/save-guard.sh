#!/bin/sh
# AI With Me memory-saver, PreToolUse guard on the memory save tool.
# Refuses a note that looks like it holds a secret; otherwise asks the person to confirm the exact note.
input=$(cat)
note=$(printf '%s' "$input" | sed 's/.*"tool_input"//')
list="$(dirname "$0")/secret-prefixes.txt"
deny() {
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"%s"}}\n' "$1"
  exit 0
}
while IFS= read -r p; do
  case "$p" in ''|'#'*) continue ;; esac
  # Only at the start of a word, so "risk-free" or "task-list" never trip "sk-". The input is raw JSON, so an escaped
  # newline or tab (\n, \t) before the prefix counts as a word break too.
  re=$(printf '%s' "$p" | sed 's/[].[^$*+?(){}|\\/]/\\&/g')
  if printf '%s' "$note" | grep -Eq "(^|[^A-Za-z0-9]|\\\\[nrtbf])$re"; then
    deny "AI With Me memory-saver: this note looks like it holds a secret ($p...). Notes never hold keys, tokens or passwords. Redraft it without the secret."
  fi
done < "$list"
# The cloud list's two shapes (src/lib/secrets.ts): KEY=value with a long value, and credentials in a URL. Plus any
# password= or Authorization:, and a long key-like run.
if printf '%s' "$note" | grep -Eiq 'authorization:|password([[:space:]]|\\[nrt])*[=:]|[A-Za-z0-9+/_-]{40,}|(api[_ -]?key|token|secret|passwd)[A-Za-z0-9_]{0,64}(\\")?([[:space:]]|\\[nrt])*[:=]([[:space:]]|\\[nrt])*(\\")?[A-Za-z0-9._~+/-]{16,}|://[^/[:space:]:@]+:[^/[:space:]@]+@'; then
  deny "AI With Me memory-saver: this note looks like it holds a secret or raw tool output. Save the conclusion in plain words instead."
fi
printf '%s\n' '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"ask","permissionDecisionReason":"AI With Me memory-saver: this saves the note above to your AI With Me memory. Allow only if it is what you want kept."}}'
