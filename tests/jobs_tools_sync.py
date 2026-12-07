#!/usr/bin/env python3
"""Fails when the jobs skill names a tool the cloud's jobs tools file doesn't have, or leaves one of them out.

The source is the cloud's tools/jobs.tools.json at the ref pinned below (the repo is private, so it is read with gh, as
secret_prefixes_sync.py reads its source). Every `ai-with-me-jobs/<name>` in the skill must be a tool there, and every
tool there must be named in the skill. It also fails when the skill's create call names an argument create doesn't take.

  python3 tests/jobs_tools_sync.py                 fetch the source at its pinned ref with gh
  python3 tests/jobs_tools_sync.py <tools.json>    read a local copy instead
"""
import base64, json, re, subprocess, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SKILL = ROOT / "setup/ai-with-me-schedule-jobs/SKILL.md"
REPO, PATH, REF = "sethshoultes/ai-with-me-cloud", "tools/jobs.tools.json", "4523b4b8e77750f6e8b935bb34e4b7521cb0d50b"
# the create arguments the skill names, each in backticks
CREATE_ARGS = ("kind", "text", "schedule", "timezone", "preview")


def source(argv):
    if argv:
        return json.loads(Path(argv[0]).read_text())
    out = subprocess.run(["gh", "api", f"repos/{REPO}/contents/{PATH}?ref={REF}"], capture_output=True, text=True, check=True)
    return json.loads(base64.b64decode(json.loads(out.stdout)["content"]))


def main(argv):
    data = source(argv)
    tools = {t["name"]: t for t in (data if isinstance(data, list) else data["tools"])}
    if not tools:
        sys.exit("the jobs tools file lists no tools: nothing was read")
    text = SKILL.read_text()
    named = set(re.findall(r"ai-with-me-jobs/[a-z_]+", text))
    bad = []
    if named - tools.keys():
        bad.append(f"the skill names tools the cloud doesn't have: {sorted(named - tools.keys())}")
    if tools.keys() - named:
        bad.append(f"the skill leaves out tools the cloud has: {sorted(tools.keys() - named)}")
    create = tools.get("ai-with-me-jobs/create", {})
    props = (create.get("inputSchema") or create.get("input_schema") or {}).get("properties", {})
    missing = [a for a in CREATE_ARGS if a not in props]
    if missing:
        bad.append(f"create doesn't take {missing}")
    unnamed = [a for a in CREATE_ARGS if f"`{a}`" not in text]
    if unnamed:
        bad.append(f"the skill doesn't name create's {unnamed}")
    if bad:
        sys.exit("\n".join(bad))
    print(f"ok: {len(tools)} jobs tools at {REF[:8]}, all named in the skill, none extra")


if __name__ == "__main__":
    main(sys.argv[1:])
