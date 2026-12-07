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

# Claude, exactly: with no argument (or "claude") the output is the same bytes as before the app argument existed.
offer='{"hookSpecificOutput":{"hookEventName":"Stop","additionalContext":"AI With Me memory-saver: if this conversation produced something worth keeping (a decision, a preference, a fact the person will want again), use the ai-with-me-remember skill to offer it once. If nothing is worth keeping, say nothing about it. Never save without a yes."}}'
ask='{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"ask","permissionDecisionReason":"AI With Me memory-saver: this saves the note above to your AI With Me memory. Allow only if it is what you want kept."}}'
for i in 1 2 3; do stop exact false >/dev/null; done
[ "$(stop exact false)" = "$offer" ] && ok "claude: the offer is the same bytes" || bad "claude: the offer is the same bytes"
[ "$(guard 'likes tea')" = "$ask" ] && ok "claude: the ask is the same bytes" || bad "claude: the ask is the same bytes"
for i in 1 2 3; do printf '{"session_id":"named","stop_hook_active":false}' | sh "$hooks/stop-offer.sh" claude >/dev/null; done
[ "$(printf '{"session_id":"named","stop_hook_active":false}' | sh "$hooks/stop-offer.sh" claude)" = "$offer" ] && ok "claude: the argument claude is the default" || bad "claude: the argument claude is the default"
[ -z "$(printf '{"session_id":"odd","stop_hook_active":false}' | sh "$hooks/stop-offer.sh" vim)" ] && [ ! -e "$CLAUDE_PLUGIN_DATA/odd" ] && [ -z "$(printf '{"tool_input":{"text":"likes tea"}}' | sh "$hooks/save-guard.sh" vim)" ] && ok "an unknown app does nothing" || bad "an unknown app does nothing"

# The Codex and Cursor plugins carry byte-identical copies of the four shared hook files.
for p in codex-memory-saver cursor-memory-saver; do
  for f in stop-offer.sh save-guard.sh tool-input.awk secret-prefixes.txt; do
    cmp -s "$hooks/$f" "$root/$p/hooks/$f" || bad "$p/hooks/$f is a copy of the source"
  done
done
ok "the Codex and Cursor hook files are copies of the source"
# ...and bin/build.py --check fails when one differs (it checks the copies before it reads anything online).
scratch=$(mktemp -d)
mkdir -p "$scratch/bin" "$scratch/claude-code-memory-saver" "$scratch/codex-memory-saver" "$scratch/cursor-memory-saver"
cp "$root/bin/build.py" "$scratch/bin/"
for p in claude-code-memory-saver codex-memory-saver cursor-memory-saver; do cp -R "$root/$p/hooks" "$scratch/$p/"; done
printf '\n' >> "$scratch/cursor-memory-saver/hooks/tool-input.awk"
out=$(python3 "$scratch/bin/build.py" --check 2>&1) && bad "build.py --check fails on a changed copy" || {
  case "$out" in *'hook copies differ'*cursor-memory-saver/hooks/tool-input.awk*) ok "build.py --check fails on a changed copy" ;; *) bad "build.py --check names the changed copy: $out" ;; esac
}
rm -rf "$scratch"

# Codex: the same input as Claude's; the offer is a block whose reason Codex sends as the next prompt.
codex="$root/codex-memory-saver/hooks"
cstop() { printf '{"session_id":"%s","turn_id":"t1","transcript_path":null,"cwd":"/tmp","hook_event_name":"Stop","model":"gpt-5","permission_mode":"default","stop_hook_active":%s,"last_assistant_message":"Hello there!"}' "$1" "$2" | sh "$codex/stop-offer.sh" codex; }
for i in 1 2 3; do [ -z "$(cstop cx-1 false)" ] || bad "codex: reply $i is silent"; done
ok "codex: replies 1-3 are silent"
out=$(cstop cx-1 false)
case "$out" in '{"decision":"block","reason":"AI With Me memory-saver: an automatic note, not from the person. If '*ai-with-me-remember*'"}') ok "codex: the 4th reply blocks with the skill in the reason" ;; *) bad "codex: the 4th reply blocks: $out" ;; esac
for i in 5 6 7; do [ -z "$(cstop cx-1 false)" ] || bad "codex: reply $i after the offer is silent"; done
ok "codex: never again in that session"
for i in 1 2 3 4 5; do [ -z "$(cstop cx-2 true)" ] || bad "codex: stop_hook_active stays silent"; done
[ ! -e "$CLAUDE_PLUGIN_DATA/cx-2" ] && ok "codex: stop_hook_active is silent and not counted" || bad "codex: stop_hook_active was counted"
pd=$(mktemp -d)
printf '{"session_id":"cx-3","stop_hook_active":false}' | env -u CLAUDE_PLUGIN_DATA PLUGIN_DATA="$pd" sh "$codex/stop-offer.sh" codex
[ "$(cat "$pd/cx-3" 2>/dev/null)" = 1 ] && ok "codex: without CLAUDE_PLUGIN_DATA, state goes in PLUGIN_DATA" || bad "codex: state goes in PLUGIN_DATA"
printf '{"session_id":"cl-pd","stop_hook_active":false}' | env -u CLAUDE_PLUGIN_DATA PLUGIN_DATA="$pd" TMPDIR="$pd/tmp" sh "$hooks/stop-offer.sh"
[ ! -e "$pd/cl-pd" ] && [ -e "$pd/tmp/ai-with-me-memory-saver/cl-pd" ] && ok "claude: PLUGIN_DATA is never read" || bad "claude: PLUGIN_DATA is never read"
rm -rf "$pd"
cguard() { printf '{"session_id":"s","turn_id":"t","hook_event_name":"PreToolUse","model":"gpt-5","tool_name":"mcp__aiwm__ai_with_me_memory_save","tool_input":{"text":"%s","topics":["x"],"level":"private"},"tool_use_id":"call_1"}' "$1" | sh "$codex/save-guard.sh" codex; }
deny='{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"AI With Me memory-saver: '
out=$(cguard 'Seth prefers drafts over publishing for new posts.'; echo "exit $?")
[ "$out" = "exit 0" ] && ok "codex: a plain note prints nothing (Codex's own approval asks)" || bad "codex: a plain note prints nothing: $out"
# Every secret the Claude cases refuse: the prefixes, the shapes, the patterns, and the escapes that try to hide them.
secrets='api_key = abcdefghijklmnop1234|my token: Zm9vYmFyYmF6cXV4MTIzNDU2|see https://admin:hunter2@example.com/x|Authorization: Bearer abc|password=hunter2|Password: hunter2|blob Zm9vYmFyYmF6cXV4Zm9vYmFyYmF6cXV4Zm9vYmFyYmF6cXV4MTIz end|key:\nsk-abc123|first line\n\tghp_abc|password\t= hunter2|key \u0073k-abc123|Store config: {\"password\": \"hunter2\"}'
while IFS= read -r p; do
  case "$p" in ''|'#'*) continue ;; esac
  case "$(cguard "the key is ${p}abc123")" in "$deny"*) ;; *) bad "codex: prefix $p is refused" ;; esac
done < "$codex/secret-prefixes.txt"
ok "codex: every listed prefix is refused, with the PreToolUse deny"
printf '%s\n' "$secrets" | tr '|' '\n' | while IFS= read -r s; do
  case "$(cguard "$s")" in "$deny"*) ;; *) printf 'codex: refused: %s\n' "$s" ;; esac
done > "$CLAUDE_PLUGIN_DATA/missed"
[ -s "$CLAUDE_PLUGIN_DATA/missed" ] && bad "$(cat "$CLAUDE_PLUGIN_DATA/missed")" || ok "codex: every shape, pattern and escaped secret is refused"
# Codex turns the / and - of a tool name into _: the matcher catches the save under any server name, and nothing else.
matcher=$(sed -n 's/.*"matcher": "\(.*\)",*$/\1/p' "$root/codex-memory-saver/hooks/hooks.json")
[ -n "$matcher" ] || bad "codex: hooks.json has a matcher"
for n in mcp__aiwm__ai_with_me_memory_save mcp__my_site__ai_with_me_memory_save mcp__codex_apps__ai_with_me_ai_with_me_memory_save mcp__ai_with_me__save; do
  printf '%s\n' "$n" | grep -Eq "$matcher" || bad "codex: matcher catches $n"
done
for n in mcp__aiwm__ai_with_me_memory_recall mcp__github__save mcp__aiwm__ai_with_me_memory_forget shell; do
  printf '%s\n' "$n" | grep -Eq "$matcher" && bad "codex: matcher leaves $n alone"
done
ok "codex: the matcher catches the save tool and nothing else"
grep -q 'stop-offer.sh\\" codex"' "$root/codex-memory-saver/hooks/hooks.json" && grep -q 'save-guard.sh\\" codex"' "$root/codex-memory-saver/hooks/hooks.json" && ok "codex: hooks.json passes codex to both scripts" || bad "codex: hooks.json passes codex to both scripts"

# Cursor: counts per conversation_id, on the first stop of a completed turn; the offer is a follow-up message.
cursor="$root/cursor-memory-saver/hooks"
ustop() { printf '{"conversation_id":"%s","generation_id":"g","model":"m","status":"%s","loop_count":%s,"hook_event_name":"stop","cursor_version":"2.0"}' "$1" "$2" "$3" | sh "$cursor/stop-offer.sh" cursor; }
for i in 1 2 3; do [ -z "$(ustop cu-1 completed 0)" ] || bad "cursor: reply $i is silent"; [ -z "$(ustop cu-2 completed 0)" ] || bad "cursor: other conversation reply $i is silent"; done
ok "cursor: replies 1-3 are silent, in two conversations at once"
out=$(ustop cu-1 completed 0)
case "$out" in '{"followup_message":"AI With Me memory-saver: an automatic note, not from the person. If '*ai-with-me-remember*'"}') ok "cursor: the 4th reply sends a follow-up message with the skill" ;; *) bad "cursor: the 4th reply sends a follow-up: $out" ;; esac
[ "$(cat "$CLAUDE_PLUGIN_DATA/cu-2")" = 3 ] && ok "cursor: each conversation_id counts on its own" || bad "cursor: each conversation_id counts on its own"
for i in 5 6 7; do [ -z "$(ustop cu-1 completed 0)" ] || bad "cursor: reply $i after the offer is silent"; done
ok "cursor: never again in that conversation"
for i in 1 2 3 4 5; do [ -z "$(ustop cu-3 completed 1)" ] || bad "cursor: loop_count 1 stays silent"; done
[ ! -e "$CLAUDE_PLUGIN_DATA/cu-3" ] && ok "cursor: loop_count 1 is silent and not counted" || bad "cursor: loop_count 1 was counted"
for s in aborted error; do for i in 1 2 3 4 5; do [ -z "$(ustop "cu-$s" "$s" 0)" ] || bad "cursor: status $s stays silent"; done; done
[ ! -e "$CLAUDE_PLUGIN_DATA/cu-aborted" ] && [ ! -e "$CLAUDE_PLUGIN_DATA/cu-error" ] && ok "cursor: status aborted or error is silent and not counted" || bad "cursor: status aborted or error was counted"
printf '{"session_id":"cu-sess","stop_hook_active":false}' | sh "$cursor/stop-offer.sh" cursor
[ ! -e "$CLAUDE_PLUGIN_DATA/cu-sess" ] && ok "cursor: no conversation_id, nothing" || bad "cursor: no conversation_id, nothing"
# Cursor's guard sees every MCP call, and its tool_input is a JSON string holding JSON.
uguard() {
  inner=$(printf '{"text":"%s","topics":["test"],"level":"private"}' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g')
  printf '{"conversation_id":"c","generation_id":"g","model":"m","tool_name":"%s","tool_input":"%s","tool_use_id":"u","mcp_server_name":"%s","command":"python3 server.py","hook_event_name":"beforeMCPExecution"}' "${2:-ai-with-me-memory/save}" "$inner" "${3:-aiwm}" | sh "$cursor/save-guard.sh" cursor
}
uask='{"permission":"ask","user_message":"AI With Me memory-saver: this saves the note above to your AI With Me memory. Allow only if it is what you want kept."}'
udeny='{"permission":"deny","user_message":"AI With Me memory-saver: '
[ "$(uguard 'Seth prefers drafts over publishing for new posts.')" = "$uask" ] && ok "cursor: a plain note in a string tool_input asks" || bad "cursor: a plain note asks"
for t in ai-with-me-memory/save ai-with-me-memory-save ai-with-me-memory_save 'ai-with-me-memory\/save'; do
  [ "$(uguard 'likes tea' "$t")" = "$uask" ] || bad "cursor: $t is the save tool"
  case "$(uguard 'sk-abc123' "$t")" in "$udeny"*) ;; *) bad "cursor: $t is checked" ;; esac
done
ok "cursor: every name of the save tool is checked"
while IFS= read -r p; do
  case "$p" in ''|'#'*) continue ;; esac
  case "$(uguard "the key is ${p}abc123")" in "$udeny"*'","agent_message":"AI With Me memory-saver: '*) ;; *) bad "cursor: prefix $p is refused" ;; esac
done < "$cursor/secret-prefixes.txt"
ok "cursor: every listed prefix is refused, with user_message and agent_message"
printf '%s\n' "$secrets" | tr '|' '\n' | while IFS= read -r s; do
  case "$(uguard "$s")" in "$udeny"*) ;; *) printf 'cursor: refused: %s\n' "$s" ;; esac
done > "$CLAUDE_PLUGIN_DATA/missed"
[ -s "$CLAUDE_PLUGIN_DATA/missed" ] && bad "$(cat "$CLAUDE_PLUGIN_DATA/missed")" || ok "cursor: every shape, pattern and escaped secret is refused"
# Written out by hand: a secret after an escaped newline in the inner JSON (\\n in the outer string), and an escaped s.
raw='{"conversation_id":"c","tool_name":"ai-with-me-memory/save","tool_input":"{\"text\":\"first line\\nsk-abc123\",\"topics\":[\"test\"],\"level\":\"private\"}","mcp_server_name":"aiwm"}'
case "$(printf '%s' "$raw" | sh "$cursor/save-guard.sh" cursor)" in "$udeny"*) ok "cursor: a secret after a double-escaped newline is refused" ;; *) bad "cursor: a secret after a double-escaped newline is refused" ;; esac
raw='{"conversation_id":"c","tool_name":"ai-with-me-memory/save","tool_input":"{\"text\":\"key \\u0073k-abc123\"}","mcp_server_name":"aiwm"}'
case "$(printf '%s' "$raw" | sh "$cursor/save-guard.sh" cursor)" in "$udeny"*) ok "cursor: an escaped letter in the inner JSON can't hide a prefix" ;; *) bad "cursor: an escaped letter in the inner JSON can't hide a prefix" ;; esac
raw='{"conversation_id":"c","tool_name":"ai-with-me-memory/save","tool_input":"{\"text\":\"key \u0073k-abc123\"}","mcp_server_name":"aiwm"}'
case "$(printf '%s' "$raw" | sh "$cursor/save-guard.sh" cursor)" in "$udeny"*) ok "cursor: an escaped letter in the outer string can't hide a prefix" ;; *) bad "cursor: an escaped letter in the outer string can't hide a prefix" ;; esac
for s in 'a risk-free plan' 'that was slow' 'uses a password manager: 1Password' 'a risk-free plan\nnext line'; do
  [ "$(uguard "$s")" = "$uask" ] || bad "cursor: not a secret: $s"
done
ok "cursor: ordinary words and a plain multiline note ask"
# Only the save, and only its tool input: other MCP calls and other fields are never read.
[ -z "$(uguard 'sk-abc123' ai-with-me-memory/recall)" ] && ok "cursor: recall prints nothing" || bad "cursor: recall prints nothing"
[ -z "$(uguard 'sk-abc123' save github)" ] && ok "cursor: save on server github prints nothing" || bad "cursor: save on server github prints nothing"
case "$(uguard 'sk-abc123' save ai-with-me)" in "$udeny"*) ok "cursor: save on server ai-with-me is checked" ;; *) bad "cursor: save on server ai-with-me is checked" ;; esac
[ "$(uguard 'likes tea' save my-ai-with-me-site)" = "$uask" ] && ok "cursor: save on a server named for ai-with-me asks" || bad "cursor: save on a server named for ai-with-me asks"
order='{"tool_input":"{\"text\":\"likes tea\"}","mcp_server_name":"aiwm","command":"node sk-live-0000000000000000000000000000000000000000.js","tool_name":"ai-with-me-memory/save","conversation_id":"sk-not-a-key"}'
[ "$(printf '%s' "$order" | sh "$cursor/save-guard.sh" cursor)" = "$uask" ] && ok "cursor: field order and fields outside tool_input don't matter" || bad "cursor: field order and fields outside tool_input don't matter"
grep -q '"command": "sh ./hooks/stop-offer.sh cursor"' "$root/cursor-memory-saver/hooks/hooks.json" && grep -q '"command": "sh ./hooks/save-guard.sh cursor"' "$root/cursor-memory-saver/hooks/hooks.json" && ok "cursor: hooks.json passes cursor to both scripts" || bad "cursor: hooks.json passes cursor to both scripts"
# Cursor's CLI runs no stop hooks, so the plugin also ships an always-on rule for the offer (best effort).
rule="$root/cursor-memory-saver/rules/ai-with-me-memory-saver.mdc"
grep -q '"rules": "./rules/"' "$root/cursor-memory-saver/.cursor-plugin/plugin.json" && grep -qx 'alwaysApply: true' "$rule" && grep -q 'ai-with-me-remember' "$rule" && grep -q 'Never save without a yes' "$rule" && ok "cursor: the plugin ships its always-on offer rule" || bad "cursor: the plugin ships its always-on offer rule"

# Fails closed (maint-review's read of #12): when the guard can't read the note or its own list, it refuses with
# exit 2, the deny on stdout and the reason on stderr. Never a silent pass, which on Codex looks like "clean".
fc=$(mktemp -d)
key='sk_live_abcdefghij1234567890'
mkdir "$fc/bin"
for c in cat dirname sed grep; do ln -s "$(command -v "$c")" "$fc/bin/$c"; done # a PATH with no awk on it
input_for() { # input_for <app> <tool_input JSON, or "" for none>
  if [ "$1" = cursor ]; then
    printf '{"tool_name":"ai-with-me-memory/save","mcp_server_name":"aiwm"%s}' "${2:+,\"tool_input\":$2}"
  else
    printf '{"hook_event_name":"PreToolUse","tool_name":"mcp__aiwm__ai_with_me_memory_save"%s}' "${2:+,\"tool_input\":$2}"
  fi
}
refused() { # refused <label> <hooks dir> <app> <input> [PATH]
  out=$(printf '%s' "$4" | env PATH="${5:-$PATH}" /bin/sh "$2/save-guard.sh" "$3" 2>"$fc/err"); rc=$?
  case "$out" in *'"permissionDecision":"deny"'*|*'"permission":"deny"'*) d=yes ;; *) d=no ;; esac
  if [ "$rc" = 2 ] && [ "$d" = yes ] && grep -q "the secret check couldn't run" "$fc/err"; then ok "$3: $1: refused, exit 2, with the reason"; else bad "$3: $1: refused (exit $rc, deny=$d, stderr: $(cat "$fc/err"))"; fi
}
for p in claude:claude-code-memory-saver codex:codex-memory-saver cursor:cursor-memory-saver; do
  app=${p%%:*}; dir=${p#*:}
  for case in list awk; do cp -R "$root/$dir/hooks" "$fc/$dir-$case"; done
  rm "$fc/$dir-list/secret-prefixes.txt" "$fc/$dir-awk/tool-input.awk"
  if [ "$app" = cursor ]; then note="\"{\\\"text\\\":\\\"the key is $key\\\"}\""; else note="{\"text\":\"the key is $key\"}"; fi
  refused "no tool_input" "$root/$dir/hooks" "$app" "$(input_for "$app" "")"
  refused "tool_input an array" "$root/$dir/hooks" "$app" "$(input_for "$app" '[]')"
  refused "the prefix list missing" "$fc/$dir-list" "$app" "$(input_for "$app" "$note")"
  refused "tool-input.awk missing" "$fc/$dir-awk" "$app" "$(input_for "$app" "$note")"
  refused "no awk on the PATH" "$root/$dir/hooks" "$app" "$(input_for "$app" "$note")" "$fc/bin"
done
for app in claude codex; do refused "input that is not JSON" "$hooks" "$app" 'not json at all'; done
rm -rf "$fc"

rm -rf "$CLAUDE_PLUGIN_DATA"
[ "$fail" = 0 ] && echo "all passed" || { echo "FAILED"; exit 1; }
