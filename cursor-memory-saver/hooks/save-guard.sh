#!/bin/sh
# AI With Me memory-saver, guard on the memory save tool.
# Usage: save-guard.sh [claude|codex|cursor] (claude when missing). Reads the hook input on stdin.
# Refuses a note that looks like it holds a secret. Otherwise claude and cursor ask the person to confirm the exact
# note, and codex prints nothing (Codex has no "ask": its own MCP approval asks instead).
# It reads only the decoded tool input (tool-input.awk), never the rest of the hook input. For cursor, whose
# beforeMCPExecution hook sees every MCP call, it also reads tool_name and mcp_server_name, and passes any other tool.
# This folder is the source: bin/build.py copies this file into codex-memory-saver/ and cursor-memory-saver/.
app=${1:-claude}
case "$app" in claude|codex|cursor) ;; *) exit 0 ;; esac
input=$(cat)
if [ "$app" = cursor ]; then
  field() { printf '%s' "$input" | sed -n "s/.*\"$1\"[[:space:]]*:[[:space:]]*\"\([^\"]*\)\".*/\1/p" | sed 's#\\/#/#g'; }
  tool=$(field tool_name)
  case "$tool" in
    ai-with-me-memory/save|ai-with-me-memory-save|ai-with-me-memory_save) ;;
    save) case "$(field mcp_server_name)" in *ai-with-me*) ;; *) exit 0 ;; esac ;;
    *) exit 0 ;;
  esac
fi
verdict() {
  if [ "$app" = cursor ]; then
    printf '{"permission":"deny","user_message":"%s","agent_message":"%s"}\n' "$1" "$1"
  else
    printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"%s"}}\n' "$1"
  fi
}
deny() { verdict "$1"; exit 0; }
# Fails closed: when the guard can't read the note or its own list, it refuses, never lets the save through unchecked.
# The deny goes on stdout, the reason on stderr, and exit 2 blocks the call in Claude Code, Codex and Cursor alike.
refuse() {
  why="AI With Me memory-saver: $1 so this save is refused, since the secret check couldn't run. Try again, or turn the memory-saver off and on."
  verdict "$why"; printf '%s\n' "$why" >&2; exit 2
}
note=$(printf '%s' "$input" | awk -f "$(dirname "$0")/tool-input.awk") || refuse "the note couldn't be read (awk or tool-input.awk failed),"
[ -n "$note" ] || refuse "the hook input had no note in tool_input,"
list="$(dirname "$0")/secret-prefixes.txt"
[ -f "$list" ] && [ -r "$list" ] || refuse "its list of secret prefixes is missing,"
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
case "$app" in
  codex) exit 0 ;;
  cursor) printf '%s\n' '{"permission":"ask","user_message":"AI With Me memory-saver: this saves the note above to your AI With Me memory. Allow only if it is what you want kept."}' ;;
  *) printf '%s\n' '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"ask","permissionDecisionReason":"AI With Me memory-saver: this saves the note above to your AI With Me memory. Allow only if it is what you want kept."}}' ;;
esac
