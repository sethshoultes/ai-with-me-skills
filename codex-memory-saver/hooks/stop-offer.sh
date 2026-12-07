#!/bin/sh
# AI With Me memory-saver, Stop hook: after the 4th reply of a session, once, ask the AI to offer the save.
# Usage: stop-offer.sh [claude|codex|cursor] (claude when missing). Reads the hook input on stdin.
# Prints nothing, or one JSON object: additionalContext (claude), a block with a reason (codex) or a follow-up message
# (cursor). State: one small file per session, pruned after 7 days. No transcript is read.
# This folder is the source: bin/build.py copies this file into codex-memory-saver/ and cursor-memory-saver/.
app=${1:-claude}
case "$app" in claude|codex|cursor) ;; *) exit 0 ;; esac
input=$(cat)
case "$input" in *'"stop_hook_active":true'*|*'"stop_hook_active": true'*) exit 0 ;; esac
key=session_id
if [ "$app" = cursor ]; then
  key=conversation_id
  # Cursor: only the first stop of a turn that completed. A follow-up's own stop (loop_count 1 and up) never counts.
  loop=$(printf '%s' "$input" | sed -n 's/.*"loop_count"[[:space:]]*:[[:space:]]*\([^],}[:space:]]*\).*/\1/p')
  [ -z "$loop" ] || [ "$loop" = 0 ] || exit 0
  status=$(printf '%s' "$input" | sed -n 's/.*"status"[[:space:]]*:[[:space:]]*\([^],}[:space:]]*\).*/\1/p')
  [ -z "$status" ] || [ "$status" = '"completed"' ] || exit 0
fi
id=$(printf '%s' "$input" | sed -n "s/.*\"$key\"[[:space:]]*:[[:space:]]*\"\([A-Za-z0-9_-]*\)\".*/\1/p")
[ -n "$id" ] || exit 0
if [ "$app" = claude ]; then
  dir=${CLAUDE_PLUGIN_DATA:-${TMPDIR:-/tmp}/ai-with-me-memory-saver}
else
  dir=${CLAUDE_PLUGIN_DATA:-${PLUGIN_DATA:-${TMPDIR:-/tmp}/ai-with-me-memory-saver}}
fi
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
# Codex and Cursor send this text as the next prompt, so it says it is an automatic note, not the person speaking. Codex
# shows it to the person under its own "Blocked by hook" label, so it opens with the plugin's name.
note='AI With Me memory-saver: an automatic note, not from the person. If this conversation produced something worth keeping (a decision, a preference, a fact the person will want again), use the ai-with-me-remember skill to offer it once. If nothing is worth keeping, reply only \"Nothing to save.\" Never save without a yes.'
case "$app" in
  codex) printf '{"decision":"block","reason":"%s"}\n' "$note" ;;
  cursor) printf '{"followup_message":"%s"}\n' "$note" ;;
  *) printf '%s\n' '{"hookSpecificOutput":{"hookEventName":"Stop","additionalContext":"AI With Me memory-saver: if this conversation produced something worth keeping (a decision, a preference, a fact the person will want again), use the ai-with-me-remember skill to offer it once. If nothing is worth keeping, say nothing about it. Never save without a yes."}}' ;;
esac
