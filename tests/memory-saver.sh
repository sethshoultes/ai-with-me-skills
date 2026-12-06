#!/bin/sh
# shellcheck disable=SC2015 # ok() and echo never fail, so A && B || C is safe here.
# Unit tests for the memory-saver's two hook scripts. Run: sh tests/memory-saver.sh
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
hooks="$root/claude-code-memory-saver/hooks"
CLAUDE_PLUGIN_DATA=$(mktemp -d); export CLAUDE_PLUGIN_DATA
fail=0
ok() { printf 'ok   %s\n' "$1"; }
bad() { printf 'FAIL %s\n' "$1"; fail=1; }
stop() { printf '{"session_id":"%s","hook_event_name":"Stop","stop_hook_active":%s,"last_assistant_message":"done"}' "$1" "$2" | sh "$hooks/stop-offer.sh"; }
guard() { printf '{"session_id":"s","hook_event_name":"PreToolUse","tool_name":"mcp__ai-with-me__ai-with-me-memory-save","tool_input":{"text":"%s","topics":["x"],"level":"private"}}' "$1" | sh "$hooks/save-guard.sh"; }

# Stop: silent for replies 1-3, offers on the 4th, never again.
for i in 1 2 3; do [ -z "$(stop a false)" ] || bad "reply $i is silent"; done
ok "replies 1-3 are silent"
out=$(stop a false)
case "$out" in *additionalContext*ai-with-me-remember*) ok "the 4th reply offers" ;; *) bad "the 4th reply offers: $out" ;; esac
for i in 5 6 7 8; do [ -z "$(stop a false)" ] || bad "reply $i after the offer is silent"; done
ok "never again in that session"
# Stop: a continuation never counts or offers (no loop).
for i in 1 2 3 4 5; do [ -z "$(stop b true)" ] || bad "stop_hook_active stays silent"; done
[ ! -e "$CLAUDE_PLUGIN_DATA/b" ] && ok "stop_hook_active: silent and not counted" || bad "stop_hook_active was counted"
# Stop: sessions are separate.
for i in 1 2 3; do stop c false >/dev/null; done
[ -z "$(stop d false)" ] && ok "a new session starts from zero" || bad "a new session starts from zero"
# Stop: state older than 7 days is pruned on the next write.
touch -t 202001010000 "$CLAUDE_PLUGIN_DATA/old"
stop e false >/dev/null
[ ! -e "$CLAUDE_PLUGIN_DATA/old" ] && ok "old state is pruned" || bad "old state is pruned"
# Stop: a missing or odd session id does nothing.
[ -z "$(printf '{"hook_event_name":"Stop"}' | sh "$hooks/stop-offer.sh")" ] && ok "no session id: nothing" || bad "no session id: nothing"

# The guard's matcher (from hooks.json) catches the save tool under every name it gets: the WordPress site's
# (the MCP Adapter turns / into -) and the cloud's (Claude Code turns / into _), under any server name.
matcher=$(sed -n 's/.*"matcher": "\(.*\)",*$/\1/p' "$root/claude-code-memory-saver/hooks/hooks.json")
for n in mcp__ai-with-me__ai-with-me-memory-save mcp__ai-with-me__ai-with-me-memory_save mcp__my-site__ai-with-me-memory-save mcp__ai-with-me__save; do
  printf '%s\n' "$n" | grep -Eq "$matcher" || bad "matcher catches $n"
done
for n in mcp__ai-with-me__ai-with-me-memory_recall mcp__github__save mcp__ai-with-me__ai-with-me-memory_forget Write; do
  printf '%s\n' "$n" | grep -Eq "$matcher" && bad "matcher leaves $n alone"
done
ok "the matcher catches the save tool on a site and on the cloud, and nothing else"
# Guard: a plain note is asked about, never allowed outright.
case "$(guard 'Seth prefers drafts over publishing for new posts.')" in *'"permissionDecision":"ask"'*) ok "a plain note asks" ;; *) bad "a plain note asks" ;; esac
# Guard: every listed prefix is refused.
while IFS= read -r p; do
  case "$p" in ''|'#'*) continue ;; esac
  case "$(guard "the key is ${p}abc123")" in *'"permissionDecision":"deny"'*) ;; *) bad "prefix $p is refused" ;; esac
done < "$hooks/secret-prefixes.txt"
ok "every listed prefix is refused"
# Guard: a prefix inside an ordinary word is not a secret.
for s in 'a risk-free plan' 'the task-list app' 'devops_team notes' 'MASKIA test'; do
  case "$(guard "$s")" in *'"permissionDecision":"ask"'*) ;; *) bad "ordinary word not refused: $s" ;; esac
done
ok "a prefix inside an ordinary word is not refused"
# Guard: a prefix is matched literally, so "sl." or "ya29." never match "slow" or "ya290".
for s in 'that was slow' 'the ya290 model' 'eye level'; do
  case "$(guard "$s")" in *'"permissionDecision":"ask"'*) ;; *) bad "literal prefix only: $s" ;; esac
done
ok "prefixes are matched literally"
# Guard: the cloud list's shapes.
for s in 'api_key = abcdefghijklmnop1234' 'my token: Zm9vYmFyYmF6cXV4MTIzNDU2' 'see https://admin:hunter2@example.com/x'; do
  case "$(guard "$s")" in *'"permissionDecision":"deny"'*) ;; *) bad "shape refused: $s" ;; esac
done
case "$(guard 'my secret: be kind to customers')" in *'"permissionDecision":"ask"'*) ok "KEY=value and URL credentials refused, a plain sentence is not" ;; *) bad "a plain secret: sentence asks" ;; esac
# Guard: the patterns.
for s in 'Authorization: Bearer abc' 'password=hunter2' 'Password: hunter2' 'blob Zm9vYmFyYmF6cXV4Zm9vYmFyYmF6cXV4Zm9vYmFyYmF6cXV4MTIz end'; do
  case "$(guard "$s")" in *'"permissionDecision":"deny"'*) ;; *) bad "pattern refused: $s" ;; esac
done
ok "authorization, password and long runs are refused"
# Guard: JSON escapes (a newline or tab in the note) don't hide a secret.
for s in 'key:\nsk-abc123' 'first line\n\tghp_abc' 'password\t= hunter2'; do
  case "$(guard "$s")" in *'"permissionDecision":"deny"'*) ;; *) bad "escaped secret refused: $s" ;; esac
done
case "$(guard 'a risk-free plan\nnext line')" in *'"permissionDecision":"ask"'*) ;; *) bad "an escaped newline alone is not a secret" ;; esac
ok "a secret after an escaped newline or tab is refused, a plain multiline note is not"
# Guard: it reads only the decoded tool input, whatever the field order.
long='{"session_id":"s","tool_input":{"text":"likes tea"},"transcript_path":"/home/someone/.claude/projects/abcdefghijklmnopqrstuvwxyz0123456789abcdef/x.jsonl"}'
case "$(printf '%s' "$long" | sh "$hooks/save-guard.sh")" in *'"ask"'*) ok "a long field after tool_input is never read" ;; *) bad "a long field after tool_input is never read" ;; esac
case "$(guard 'key \u0073k-abc123')" in *'"deny"'*) ok "an escaped letter can't hide a prefix" ;; *) bad "an escaped letter can't hide a prefix" ;; esac
case "$(guard 'Store config: {\"password\": \"hunter2\"}')" in *'"deny"'*) ok "a quoted password field is refused" ;; *) bad "a quoted password field is refused" ;; esac
case "$(guard 'uses a password manager: 1Password')" in *'"ask"'*) ok "talking about passwords is not a password" ;; *) bad "talking about passwords is not a password" ;; esac
# Guard: the session id and tool name outside tool_input never trip it.
case "$(printf '{"session_id":"sk-not-a-key-0000000000000000000000000000000000000000","tool_input":{"text":"likes tea"}}' | sh "$hooks/save-guard.sh")" in *'"ask"'*) ok "only tool_input is checked" ;; *) bad "only tool_input is checked" ;; esac

rm -rf "$CLAUDE_PLUGIN_DATA"
[ "$fail" = 0 ] && echo "all passed" || { echo "FAILED"; exit 1; }
