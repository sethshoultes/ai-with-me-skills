# Prints the decoded value of the hook input's "tool_input" object: its keys and strings with JSON escapes undone
# (\n, \t, \", \\, \/ and \uXXXX below 128), so the guard reads what would be saved, whatever the field order.
# POSIX awk only: the guard must run wherever Claude Code's hooks run, with no jq or python.
BEGIN { RS = "\001" }
{
  s = $0
  k = index(s, "\"tool_input\"")
  if (k == 0) exit
  i = k + 12
  while (i <= length(s) && substr(s, i, 1) != "{") i++
  depth = 0; instr = 0; out = ""
  for (; i <= length(s); i++) {
    c = substr(s, i, 1)
    if (instr) {
      if (c == "\\") {
        n = substr(s, i + 1, 1); i++
        if (n == "n") out = out "\n"
        else if (n == "t") out = out "\t"
        else if (n == "r") out = out "\n"
        else if (n == "u") {
          h = tolower(substr(s, i + 1, 4)); v = 0; ok = 1
          for (j = 1; j <= 4; j++) { d = index("0123456789abcdef", substr(h, j, 1)) - 1; if (d < 0) ok = 0; v = v * 16 + d }
          if (ok && v > 31 && v < 127) out = out sprintf("%c", v); else out = out " "
          i += 4
        } else out = out n
        continue
      }
      if (c == "\"") { instr = 0; out = out "\""; continue }
      out = out c
      continue
    }
    if (c == "\"") { instr = 1; out = out "\""; continue }
    if (c == "{") depth++
    if (c == "}") { depth--; if (depth == 0) { out = out c; break } }
    out = out c
  }
  printf "%s\n", out
}
