#!/usr/bin/env python3
"""Write the shared block of every SKILL.md, copy the memory-saver's hooks, and build dist/.

  bin/build.py           rewrite each SKILL.md's block between the markers, and the hook copies
  bin/build.py --check   exit 1 if any SKILL.md or hook copy differs from what it would write
  bin/build.py --dist    also write dist/: one zip per skill and the agent-skills index

The block is shared.md plus the tool list, read from each plugin's tools file at the
commit pinned in sources.json, so the tool names are never typed by hand.

The memory-saver's hook files live in claude-code-memory-saver/hooks/. A plugin installs
by folder, so the Codex and Cursor plugins each carry byte-identical copies.
"""
import hashlib
import io
import json
import pathlib
import re
import sys
import urllib.request
import zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
START, END = "<!-- ai-with-me:start (bin/build.py writes this block) -->", "<!-- ai-with-me:end -->"
BLOCK = re.compile(re.escape(START) + r".*?" + re.escape(END), re.S)
SCHEMA = "https://schemas.agentskills.io/discovery/0.2.0/schema.json"
# The memory-saver's shared hook files: the source folder, the files, and the plugins that carry copies.
HOOKS = ROOT / "claude-code-memory-saver" / "hooks"
HOOK_FILES = ("stop-offer.sh", "save-guard.sh", "tool-input.awk", "secret-prefixes.txt")
HOOK_COPIES = ("codex-memory-saver", "cursor-memory-saver")
# A zip entry's date, fixed so the same files always make the same bytes and digest.
ZIP_DATE = (2026, 1, 1, 0, 0, 0)


def fetch(src):
    url = f"https://raw.githubusercontent.com/{src['repo']}/{src['ref']}/{src['path']}"
    with urllib.request.urlopen(url, timeout=30) as r:
        return json.load(r)


def first_sentence(text):
    m = re.match(r"(.+?\.)(\s|$)", text)
    return m.group(1) if m else text


def tool_list():
    sources = json.loads((ROOT / "sources.json").read_text())["tools"]
    out = ["## The tools", ""]
    for src in sources:
        tools = fetch(src)["tools"]
        if not tools:
            sys.exit(f"build: {src['path']} at {src['ref']} lists no tools")
        head = f"{src['plugin']} (an add-on, only when it is installed)" if src.get("add_on") else src["plugin"]
        out.append(f"{head}, from [{src['path']}](https://github.com/{src['repo']}/blob/{src['ref']}/{src['path']}):")
        out.append("")
        for t in tools:
            ro = ", read only" if t.get("annotations", {}).get("readonly") else ""
            out.append(f"- `{t['name']}` ({t['feature']} feature{ro}): {first_sentence(t['description'])}")
        out.append("")
    return "\n".join(out).rstrip() + "\n"


def skills():
    return sorted(p for p in ROOT.glob("*/**/SKILL.md") if "dist" not in p.parts)


def hook_copies(check):
    """Each copy of the shared hook files that differs from the source, written over unless check."""
    stale = []
    for plugin in HOOK_COPIES:
        for name in HOOK_FILES:
            src, dst = HOOKS / name, ROOT / plugin / "hooks" / name
            if dst.is_file() and dst.read_bytes() == src.read_bytes():
                continue
            stale.append(str(dst.relative_to(ROOT)))
            if not check:
                dst.parent.mkdir(parents=True, exist_ok=True)
                dst.write_bytes(src.read_bytes())
    return stale


def frontmatter(text, path):
    m = re.match(r"---\nname: (\S+)\ndescription: (.+)\n---\n", text)
    if not m:
        sys.exit(f"build: {path} must open with name and description frontmatter")
    name, desc = m.groups()
    if name != path.parent.name or len(name) > 64 or len(desc) > 200:
        sys.exit(f"build: {path}: the name must be its folder's name (at most 64), the description at most 200")
    return name, desc


def zip_bytes(folder):
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED) as z:
        for f in sorted(p for p in folder.rglob("*") if p.is_file()):
            info = zipfile.ZipInfo(f"{folder.name}/{f.relative_to(folder).as_posix()}", ZIP_DATE)
            info.compress_type, info.external_attr = zipfile.ZIP_DEFLATED, 0o644 << 16
            z.writestr(info, f.read_bytes())
    return buf.getvalue()


def main(argv):
    check, dist = "--check" in argv, "--dist" in argv
    hooks_stale = hook_copies(check)
    if check and hooks_stale:
        sys.exit("build: hook copies differ from claude-code-memory-saver/hooks/, run bin/build.py: " + ", ".join(hooks_stale))
    block = f"{START}\n{(ROOT / 'shared.md').read_text()}\n{tool_list()}{END}"
    stale, index = [], []
    for path in skills():
        text = path.read_text()
        name, desc = frontmatter(text, path)
        if len(BLOCK.findall(text)) != 1:
            sys.exit(f"build: {path} must hold the block markers exactly once")
        new = BLOCK.sub(lambda _: block, text)
        if new != text:
            stale.append(str(path.relative_to(ROOT)))
            if not check:
                path.write_text(new)
        # The Codex and Cursor copies of a skill share its name, so only the source goes in dist/.
        if dist and path.relative_to(ROOT).parts[0] not in HOOK_COPIES:
            out = ROOT / "dist" / name
            out.mkdir(parents=True, exist_ok=True)
            (out / "SKILL.md").write_text(new)
            data = zip_bytes(path.parent)
            (ROOT / "dist" / f"{name}.zip").write_bytes(data)
            index.append({"name": name, "type": "skill-md", "description": desc,
                          "url": f"/.well-known/agent-skills/{name}/SKILL.md",
                          "digest": "sha256:" + hashlib.sha256(new.encode()).hexdigest()})
    if dist:
        (ROOT / "dist" / "index.json").write_text(json.dumps({"$schema": SCHEMA, "skills": index}, indent=2) + "\n")
    if check and stale:
        sys.exit("build: out of date, run bin/build.py: " + ", ".join(stale))
    print(f"build: {len(skills())} skills" + (", stale: " + ", ".join(stale) if stale else ", all current")
          + (f"; hook copies written: {', '.join(hooks_stale)}" if hooks_stale else f"; {len(HOOK_COPIES) * len(HOOK_FILES)} hook copies current"))


if __name__ == "__main__":
    main(sys.argv[1:])
