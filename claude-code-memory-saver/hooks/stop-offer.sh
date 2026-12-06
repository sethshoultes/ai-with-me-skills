#!/bin/sh
# AI With Me memory-saver, Stop hook: after the 4th reply of a session, once, ask Claude to offer the save.
# Reads the hook input on stdin. Prints nothing, or one JSON object with additionalContext.
# State: one small file per session, pruned after 7 days. No transcript is read.
input=$(cat)
case "$input" in *'"stop_hook_active":true'*|*'"stop_hook_active": true'*) exit 0 ;; esac
id=$(printf '%s' "$input" | sed -n 's/.*"session_id"[[:space:]]*:[[:space:]]*"\([A-Za-z0-9_-]*\)".*/\1/p')
[ -n "$id" ] || exit 0
dir=${CLAUDE_PLUGIN_DATA:-${TMPDIR:-/tmp}/ai-with-me-memory-saver}
mkdir -p "$dir" 2>/dev/null || exit 0
find "$dir" -type f -mtime +7 -exec rm -f {} + 2>/dev/null
file="$dir/$id"
state=$(cat "$file" 2>/dev/null)
[ "$state" = offered ] && exit 0
count=$(( ${state:-0} + 1 ))
if [ "$count" -lt 4 ]; then
  printf '%s' "$count" > "$file"
  exit 0
fi
printf 'offered' > "$file"
printf '%s\n' '{"hookSpecificOutput":{"hookEventName":"Stop","additionalContext":"AI With Me memory-saver: if this conversation produced something worth keeping (a decision, a preference, a fact the person will want again), use the ai-with-me-remember skill to offer it once. If nothing is worth keeping, say nothing about it. Never save without a yes."}}'
