# AI With Me skills

Skills that connect an AI app to a WordPress site running [AI With Me](https://ai-with-me.com), in one step. Once connected, the app can read the site and leave draft posts for the person to review. It publishes only if the person lets that app publish: under Your AI apps in WordPress, each app says whether it can.

Each folder holds one skill, in a `SKILL.md` with a name and a description:

| App | Folder | How to install the skill |
|---|---|---|
| Claude Code | `claude-code/` | `/plugin marketplace add sethshoultes/ai-with-me-skills`, then `/plugin install ai-with-me@ai-with-me` |
| Claude (claude.ai, desktop) | `claude-ai/` | Download `ai-with-me-install-claude-ai.zip` from [ai-with-me.com/connect/](https://ai-with-me.com/connect/), then Customize > Skills, "+", "Upload a skill" |
| ChatGPT | `chatgpt/` | Steps for adding a custom MCP server on the web |
| Codex | `codex/` | Copy the `ai-with-me-install-codex` folder into `~/.codex/skills/` (or `$CODEX_HOME/skills/`) |
| VS Code | `vscode/` | `code --add-mcp`, or a `.mcp.json` snippet |
| Cursor | `cursor/` | Coming soon |
| Muse | `muse/` | Coming soon |

**The memory-saver (Claude Code).** A second plugin, `ai-with-me-memory-saver` in `claude-code-memory-saver/`. Install it with `/plugin install ai-with-me-memory-saver@ai-with-me`. While it's on, it offers once per conversation, after the fourth reply, to save one short note to your AI With Me memory. It shows the exact note first and asks you before every memory save, including ones you request. It refuses notes that look like they hold a secret. Turn it off with `/plugin`. Its hook tests run with `sh tests/memory-saver.sh`. Its secret list is a copy of the cloud's (`src/lib/secrets.ts`): `python3 tests/secret_prefixes_sync.py` fails when a prefix there is missing here.

## Setup skills

For someone who isn't technical: build a site, and give them one AI With Me memory that follows them to every site and AI app. Their memory lives in their AI With Me account, not in any one site.

| Skill | Folder | What it does |
|---|---|---|
| Build a site on GitHub Pages | `setup/ai-with-me-setup-github-pages/` | A first page on GitHub Pages, notes in a private GitHub repo, and proof the memory follows them |
| Build a site on Cloudflare Pages | `setup/ai-with-me-setup-cloudflare-pages/` | A first page on Cloudflare Pages by drag and drop, notes in a private GitHub repo, and proof the memory follows them |
| Move between a static site and WordPress | `setup/ai-with-me-setup-static-and-wordpress/` | Either way round: the WordPress site for posts and drafts, the account for memory, and proof the memory follows them |
| Connect an AI to a WordPress site | `setup/ai-with-me-setup-agent-connection/` | Reads the site's published files, sets up AI With Me memory first, connects the app, and walks through Agent sign-in for an AI agent with its own inbox |

## Connecting to a WordPress site

You need AI With Me active on a site with a public https address. Its connection address is in WordPress: open the AI With Me menu, pick the app under Connect an AI app, and press Copy address. It ends in `/wp-json/ai-with-me/v1/mcp`.

## How the skills are built

Every `SKILL.md` ends with a block that `bin/build.py` writes. It holds `shared.md`, which covers drafts, refused tools and memory, and the tool list. The tool list is read from each plugin's tools file at the commit pinned in `sources.json`, so no tool name is typed by hand. To move to a new plugin release, change the pinned commit and run:

```bash
python3 bin/build.py          # rewrite the blocks
python3 bin/build.py --check  # fails if a block is out of date; run it before every push
python3 bin/build.py --dist   # dist/: each skill, a zip per skill, and the agent-skills index
```

`dist/index.json` is the [agent skills discovery](https://schemas.agentskills.io/discovery/0.2.0/schema.json) index. Each skill is served on ai-with-me.com, so every url in it is a path on that site.

## License

GPL-2.0-or-later, the same as AI With Me.
