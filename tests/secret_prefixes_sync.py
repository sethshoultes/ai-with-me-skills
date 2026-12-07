#!/usr/bin/env python3
"""Fails when a key prefix in the cloud's secret list is missing from the memory-saver's list.

The source is named on the first lines of claude-code-memory-saver/hooks/secret-prefixes.txt (repo, path, ref). Each
pattern's literal start is expanded ((?:a|b) and [abc] at the start become every combination), and every result must be
a line of secret-prefixes.txt. Patterns with no literal start (KEY=value, credentials in a URL) are shapes, not
prefixes: the guard has its own pattern for each, named in SHAPES below.

It also fails when a plugin's copy of secret-prefixes.txt (COPIES below) differs from the source list.

  python3 tests/secret_prefixes_sync.py              fetch the source at its pinned ref with gh
  python3 tests/secret_prefixes_sync.py <file.ts>    read a local copy instead
"""
import base64, itertools, json, re, subprocess, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LIST = ROOT / "claude-code-memory-saver/hooks/secret-prefixes.txt"
COPIES = [ROOT / p / "hooks/secret-prefixes.txt" for p in ("codex-memory-saver", "cursor-memory-saver")]
SHAPES = ("(?:api[_ -]?key|token|secret|password|passwd)", ":\\/\\/[^/\\s:@]+:")  # matched by save-guard.sh's own patterns

def source_text(argv):
    if argv:
        return Path(argv[0]).read_text()
    head = LIST.read_text()
    repo, path, ref = (re.search(rf"^# {k}: (\S+)", head, re.M).group(1) for k in ("Source repo", "Source path", "Source ref"))
    out = subprocess.run(["gh", "api", f"repos/{repo}/contents/{path}?ref={ref}"], capture_output=True, text=True, check=True)
    return base64.b64decode(json.loads(out.stdout)["content"]).decode()

def literal_starts(src):
    """Every literal start of one pattern's source: (?:a|b), [abc] and plain characters, up to the first other token."""
    src = re.sub(r"^\\b", "", src)
    parts = []
    i = 0
    while i < len(src):
        m = re.match(r"\(\?:([A-Za-z0-9_|.-]+)\)(?![?*+{])", src[i:])
        if m:
            parts.append(m.group(1).split("|")); i += m.end(); continue
        m = re.match(r"\[([A-Za-z0-9]+)\](?![?*+{])", src[i:])
        if m:
            parts.append(list(m.group(1))); i += m.end(); continue
        m = re.match(r"\\([./-])", src[i:])
        if m and not re.match(r"[?*+{]", src[i + 2:i + 3]):
            parts.append([m.group(1)]); i += 2; continue
        c = src[i]
        if (c.isalnum() or c in "_- ") and not re.match(r"[?*+{]", src[i + 1:i + 2]):
            parts.append([c]); i += 1; continue
        break
    return {"".join(p) for p in itertools.product(*parts)} if parts else set()

def main(argv):
    differ = [str(c.relative_to(ROOT)) for c in COPIES if not c.is_file() or c.read_bytes() != LIST.read_bytes()]
    if differ:
        sys.exit("sync: differs from claude-code-memory-saver/hooks/secret-prefixes.txt, run bin/build.py: " + ", ".join(differ))
    text = source_text(argv)
    patterns = re.findall(r"^\s*/(.+)/[a-z]*,\s*//", text, re.M)
    if len(patterns) < 10:
        sys.exit(f"sync: read only {len(patterns)} patterns from the source; is it the right file?")
    have = {l for l in LIST.read_text().split("\n") if l and not l.startswith("#")}
    missing = []
    for p in patterns:
        starts = {s for s in literal_starts(p) if len(s.strip()) >= 2}
        if not starts:
            if not any(p.startswith(s) for s in SHAPES):
                missing.append(f"(no literal start, and not a known shape) /{p}/")
            continue
        missing += sorted(s for s in starts if s not in have)
    if missing:
        sys.exit("sync: in the cloud's list but not in secret-prefixes.txt: " + ", ".join(repr(m) for m in missing))
    print(f"sync: all {len(patterns)} patterns covered, and {len(COPIES)} copies match")

if __name__ == "__main__":
    main(sys.argv[1:])
