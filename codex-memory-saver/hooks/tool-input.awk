# Prints the decoded value of the hook input's "tool_input" object: its keys and strings with JSON escapes undone
# (\n, \t, \", \\, \/ and \uXXXX below 128), so the guard reads what would be saved, whatever the field order.
# Cursor sends "tool_input" as a JSON string holding JSON: that string is decoded first, then its object, so a value
# escaped twice is still read in full.
# POSIX awk only: the guard must run wherever Claude Code's, Codex's and Cursor's hooks run, with no jq or python.
BEGIN { RS = "\001" }
function hex4(s, i,    h, v, j, d) {
  h = tolower(substr(s, i, 4)); v = 0
  for (j = 1; j <= 4; j++) { d = index("0123456789abcdef", substr(h, j, 1)) - 1; if (d < 0) return -1; v = v * 16 + d }
  return v
}
# The JSON string whose opening quote is at i, with its escapes undone. A character it can't print becomes a space.
function json_string(s, i,    c, n, v, out) {
  out = ""
  for (i++; i <= length(s); i++) {
    c = substr(s, i, 1)
    if (c == "\"") break
    if (c == "\\") {
      n = substr(s, i + 1, 1); i++
      if (n == "n") out = out "\n"
      else if (n == "t") out = out "\t"
      else if (n == "r") out = out "\r"
      else if (n == "u") {
        v = hex4(s, i + 1)
        if (v > 31 && v < 127) out = out sprintf("%c", v)
        else if (v == 10) out = out "\n"
        else if (v == 9) out = out "\t"
        else if (v == 13) out = out "\r"
        else out = out " "
        i += 4
      } else if (n == "\"" || n == "\\" || n == "/") out = out n
      else out = out " "
      continue
    }
    out = out c
  }
  return out
}
# The first object at or after i, with the escapes in its strings undone.
function json_object(s, i,    c, n, h, v, j, d, ok, depth, instr, out) {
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
  return out
}
{
  s = $0
  k = index(s, "\"tool_input\"")
  if (k == 0) exit
  i = k + 12
  # A string value (Cursor): decode it, then the object inside it. Never scan past it to some later "{".
  j = i
  while (j <= length(s) && index(" \t\n\r:", substr(s, j, 1)) > 0) j++
  if (substr(s, j, 1) == "\"") {
    t = json_string(s, j)
    m = 1
    while (m <= length(t) && index(" \t\n\r", substr(t, m, 1)) > 0) m++
    # Not an object: check the decoded text itself.
    if (substr(t, m, 1) == "{") printf "%s\n", json_object(t, m)
    else printf "%s\n", t
    exit
  }
  printf "%s\n", json_object(s, i)
}
