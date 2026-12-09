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

## The memory-saver

A plugin, `ai-with-me-memory-saver`. While it's on, it offers once per conversation, after the fourth reply, to save one short note to your AI With Me memory. It shows the exact note first, and the app asks you before every memory save, including ones you request. It refuses notes that look like they hold a secret.

| App | Folder | How to install it |
|---|---|---|
| Claude Code | `claude-code-memory-saver/` | `/plugin install ai-with-me-memory-saver@ai-with-me`. Turn it off with `/plugin`. |
| Codex | `codex-memory-saver/` | See [Codex](#codex) below |
| Cursor | `cursor-memory-saver/` | See [Cursor](#cursor) below |

### Codex

**Codex app.** Run `codex plugin marketplace add sethshoultes/ai-with-me-skills`. Then install "AI With Me memory-saver" from Plugins in the Codex app, and trust its hooks in `/hooks`.

**Codex CLI.** The CLI doesn't run a plugin's hooks, so add them yourself:

1. Copy the `codex-memory-saver` folder somewhere, for example `~/ai-with-me/codex-memory-saver`.
2. Add its two hooks to `~/.codex/hooks.json`, with that folder's absolute path:

   ```json
   {
     "hooks": {
       "Stop": [
         { "hooks": [{ "type": "command", "command": "sh \"/ABSOLUTE/PATH/codex-memory-saver/hooks/stop-offer.sh\" codex", "timeout": 5 }] }
       ],
       "PreToolUse": [
         {
           "matcher": "^mcp__.+_ai_with_me_memory_save$|^mcp__[A-Za-z0-9_]*ai_with_me[A-Za-z0-9_]*__save$",
           "hooks": [{ "type": "command", "command": "sh \"/ABSOLUTE/PATH/codex-memory-saver/hooks/save-guard.sh\" codex", "timeout": 5 }]
         }
       ]
     }
   }
   ```

3. Trust them in `/hooks`.
4. Copy `codex-memory-saver/skills/ai-with-me-remember` into `~/.agents/skills/`.

**Keep Codex asking before every save (app and CLI).** Add this to `~/.codex/config.toml`:

```toml
[mcp_servers.<your-ai-with-me-server>.tools."ai-with-me-memory/save"]
approval_mode = "prompt"
```

Use the save tool's name as your server lists it: `ai-with-me-memory/save` on mcp.ai-with-me.com, `ai-with-me-memory-save` on a WordPress site. With it, Codex shows the note's text, topics and level and offers only Allow or Cancel, every time. Without it, Codex also offers "Allow for this session" and "Always allow", and after either one it saves without asking. Set it in `config.toml`: the same setting passed as `-c` on the command line didn't take effect when we tried it.

### Cursor

Add this repository as a plugin marketplace in Cursor, then install "AI With Me memory-saver". Cursor asks before it runs an MCP tool that isn't on its allow list, and shows the note in full. Never pick "Allowlist MCP Tool" for the save tool: Cursor would stop asking. Turn the plugin off in Cursor's plugin settings.

**What backs each part in Cursor.** The secret check and the ask are hook-backed: the plugin's `beforeMCPExecution` hook refuses secrets, and Cursor's own approval asks before every save. The offer is different. The plugin has a `stop` hook for it, but the Cursor CLI (`cursor-agent`) doesn't run stop hooks. So in the CLI the offer is best effort: it comes from a rule, not a hook, and the AI may or may not follow it. The plugin ships that rule (`rules/ai-with-me-memory-saver.mdc`), but in our tests the CLI didn't load a plugin's rules. Copy the file into your project's `.cursor/rules/` folder, and the CLI picks it up. You can always ask for a save yourself ("remember this").

### How it's built and tested

The three plugins run the same hook scripts. `claude-code-memory-saver/hooks/` is the source, and `python3 bin/build.py` copies them into the Codex and Cursor folders (`--check` fails when a copy differs). The hook tests run with `sh tests/memory-saver.sh`. The secret list is a copy of the cloud's (`src/lib/secrets.ts`): `python3 tests/secret_prefixes_sync.py` fails when a prefix there is missing here, or when a plugin's copy differs.

## Setup skills

For someone who isn't technical: build a site, and give them one AI With Me memory that follows them to every site and AI app. Their memory lives in their AI With Me account, not in any one site.

| Skill | Folder | What it does |
|---|---|---|
| Build a site on GitHub Pages | `setup/ai-with-me-setup-github-pages/` | A first page on GitHub Pages, notes in a private GitHub repo, and proof the memory follows them |
| Build a site on Cloudflare Pages | `setup/ai-with-me-setup-cloudflare-pages/` | A first page on Cloudflare Pages by drag and drop, notes in a private GitHub repo, and proof the memory follows them |
| Move between a static site and WordPress | `setup/ai-with-me-setup-static-and-wordpress/` | Either way round: the WordPress site for posts and drafts, the account for memory, and proof the memory follows them |
| Connect an AI to a WordPress site | `setup/ai-with-me-setup-agent-connection/` | Reads the site's published files, sets up AI With Me memory first, connects the app, and walks through Agent sign-in for an AI agent with its own inbox |
| Make a Link in Bio page | `setup/ai-with-me-setup-link-in-bio/` | A public page of their links from chat with the pages tools, a note copied only on their yes, and moving the page to their own site later (not switched on yet) |

## Writing skills

For someone connected to their WordPress site: the work itself, done in chat and left on their site as a draft.

| Skill | Folder | What it does |
|---|---|---|
| Write a blog post | `writing/ai-with-me-blog-writer/` | A brief, research from pages it opened, a draft in their voice, an edit, a fact-check that opens every cited link, a scored review, then a draft on their site with its edit and preview links. It adds no label about who wrote the post. |

## Recipes

One small job each, done in chat. Each starts by reading the site, and a recipe that writes leaves a draft with its edit and preview links.

| Recipe | Folder | What it does |
|---|---|---|
| Notes into a draft post | `recipes/ai-with-me-recipe-notes-to-draft/` | Turns pasted or saved notes into a post in the site's voice, using only what the notes say, and saves it as a draft. |
| Freshen an old post | `recipes/ai-with-me-recipe-freshen-a-post/` | Finds what has gone out of date in an older post, checks each change against a page it opened, and writes the update as a new draft. The live post is never touched. |
| Find what I haven't written about | `recipes/ai-with-me-recipe-find-gaps/` | Reads what the site has posted and suggests five topics it hasn't covered, each with the reader's question. It writes and changes nothing. |
| Fact-check a draft | `recipes/ai-with-me-recipe-fact-check/` | Opens the page each claim rests on, copies the sentence that backs it, and marks each claim supported, not supported or unchecked. It changes nothing in the post. |
| A weekly recap from memory | `recipes/ai-with-me-recipe-weekly-recap/` | Gathers the notes saved in the last seven days and writes a short recap, as a draft post or a note. Needs the Memory add-on, and stops politely without it. |

## Playbooks

A sequence of recipes for a bigger job.

| Playbook | Folder | What it does |
|---|---|---|
| One idea, a week of posts | `playbooks/ai-with-me-playbook-week-of-posts/` | Checks what the site covers, plans up to five posts from one idea, writes and fact-checks each, and leaves them as drafts with a suggested day. It schedules them only if publishing is on for the app and the person asks. Nothing goes live now. |

## Team skills

For a site with team memory switched on (the Memory add-on), so each job makes the next one faster.

| Skill | Folder | What it does |
|---|---|---|
| Promote a repeat | `team/ai-with-me-promote-a-repeat/` | Finds a job the person has done three or more times in their notes, drafts its steps as a team skill, and proposes it on their yes. It serves no one until an approver approves it on the Memory tab. |

## Craft packs

Ways of working, each named for its craft, that any of the skills can use when the person asks for one. The person's own voice is always the default. No craft carries a real person's name or copies anyone's lines.

| Pack | Folder | Crafts |
|---|---|---|
| Writing | `crafts/ai-with-me-craft-writing/` | 16, from The Spare Stylist to The Scene Card Interview |
| Publishing | `crafts/ai-with-me-craft-publishing/` | 8, covers, packaging and editorial direction |
| Marketing | `crafts/ai-with-me-craft-marketing/` | 8, including The Ad Man for headlines |
| Design | `crafts/ai-with-me-craft-design/` | 9, product, usability, charts, icons and identity |
| Teaching | `crafts/ai-with-me-craft-teaching/` | 3, explaining and building understanding step by step |
| Film | `crafts/ai-with-me-craft-film/` | 12, shots, suspense, sound, editing and score |
| Research | `crafts/ai-with-me-craft-research/` | 9, science writing and reporting (not academic advice) |
| Engineering | `crafts/ai-with-me-craft-engineering/` | 9, design reviews, performance, types and refactoring |
| Operations | `crafts/ai-with-me-craft-operations/` | 9, metrics, waste, teams and supply |
| Counsel | `crafts/ai-with-me-craft-counsel/` | 9 ways of reasoning about rules (not legal advice) |
| Leadership | `crafts/ai-with-me-craft-leadership/` | 14, strategy, creative direction and running a team |

The blog writer offers these crafts for its voice, edit and headline passes.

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
