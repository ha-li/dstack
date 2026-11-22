---
name: create-plugin
description: Use when the user wants to create, scaffold, or start a new Claude Code plugin, such as "make a plugin that...", "new plugin called X", "turn this into a plugin", or "add a plugin to the marketplace". Covers skills, subagents, hooks, slash commands, and registering the plugin in a marketplace. Not for editing a single existing skill's wording.
argument-hint: "[plugin-name] [what it should do]"
allowed-tools: Bash(bash *validate.sh*), Bash(ls:*), Bash(cat:*), Bash(git status:*)
---

# Create a plugin

Goal: a working plugin folder that installs cleanly, with each component in the
place Claude Code looks for it, and the plugin listed in the repo's marketplace.

## Step 1: Pin down what the plugin does

From the user's request, work out:

- **Name**: kebab-case (`lower-case-with-dashes`). If they gave one, use it.
- **Purpose**: one sentence. This becomes the description.
- **Components**: pick only the ones the purpose needs.

| The plugin needs to... | Component | Location |
|---|---|---|
| Teach Claude a procedure it runs when a request matches | Skill | `skills/<skill-name>/SKILL.md` |
| Hand off a focused job with its own tools/context | Subagent | `agents/<agent-name>.md` |
| Run something automatically on an event (block a command, format on save) | Hook | `hooks/hooks.json` + script |
| Connect an external tool/service | MCP server | `.mcp.json` |
| Ship a deterministic helper (checks, parsing) | Script | `skills/<skill-name>/scripts/` |

Prefer a skill over a slash command: skills are user-invocable as `/<name>` too,
and Claude can also pick them up on its own. Use a hook only when it must
happen every time without Claude choosing to; memory or instructions can't
guarantee that.

Ask the user only if the purpose is unclear. Don't ask about things with an
obvious default (name, version, author). State your choices and proceed.

## Step 2: Look at the surrounding repo

```bash
ls -a; cat .claude-plugin/marketplace.json 2>/dev/null; ls .agents/plugins 2>/dev/null
```

- If there's a `.claude-plugin/marketplace.json`, the plugin goes in a new
  top-level folder next to the others and must be added to that file.
- If there's also `.agents/plugins/marketplace.json` (Codex catalog), add it
  there too, copying the shape of the existing entries.
- Copy the existing plugins' conventions: author, version scheme, keywords,
  README table. Read one existing plugin first.
- If the name already exists as a folder or marketplace entry, stop and ask.

## Step 3: Write the files

Layout (only create what Step 1 chose):

```
<plugin-name>/
├── .claude-plugin/
│   └── plugin.json          # only the manifest goes in here
├── skills/<skill-name>/
│   ├── SKILL.md
│   └── scripts/             # optional
├── agents/<agent-name>.md
├── hooks/
│   ├── hooks.json
│   └── <script>.sh          # chmod +x
└── .mcp.json
```

Common mistakes that make a component silently not load:
- `skills/SKILL.md` directly — must be `skills/<skill-name>/SKILL.md`.
- Putting `skills/`, `agents/`, or `hooks/` inside `.claude-plugin/`.
- Hook script not executable, or hardcoded absolute path instead of `${CLAUDE_PLUGIN_ROOT}`.

### plugin.json

```json
{
  "name": "<plugin-name>",
  "version": "0.0.1",
  "description": "<one sentence>",
  "author": { "name": "<author>" },
  "keywords": ["..."]
}
```

### SKILL.md

```markdown
---
name: <skill-name>
description: Use when <trigger situations, with example phrasings the user might say>. Not for <near-misses>.
argument-hint: "[optional-args]"        # optional
allowed-tools: Bash(git status:*)       # optional; pre-approves read-only commands
---

# <Title>

Goal: <one or two sentences on the outcome and what "done safely" means>.

## Step 1: ...
```

The `description` decides when the skill fires, so it matters most. Write it
as "Use when..." with concrete trigger phrases and what it is *not* for. Keep
the body to steps Claude follows, with the reason behind any rule that isn't
obvious. Reference bundled files as `${CLAUDE_PLUGIN_ROOT}/skills/<skill-name>/...`.

### Subagent (`agents/<name>.md`)

```markdown
---
name: <agent-name>
description: <when to delegate to it and what it returns>
tools: Read, Grep, Glob          # least privilege; omit for all tools
model: haiku                     # optional: haiku | sonnet | opus | inherit
---

<System prompt: role, what to check in order, output format.>
```

### Hooks (`hooks/hooks.json`)

```json
{
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Bash",
        "hooks": [
          { "type": "command", "command": "${CLAUDE_PLUGIN_ROOT}/hooks/<script>.sh" }
        ]
      }
    ]
  }
}
```

Events include `PreToolUse`, `PostToolUse`, `UserPromptSubmit`, `Stop`,
`SessionStart`, `Notification`. The script gets the event as JSON on stdin
(read it with `jq`). Exit 0 to allow; exit 2 to block, and the stderr message
goes back to Claude, so say what was blocked and what to do instead.

## Step 4: Register it

1. Append an entry to `.claude-plugin/marketplace.json`:
   ```json
   { "name": "<plugin-name>", "source": "./<plugin-name>", "description": "<same sentence>", "author": { "name": "<author>" } }
   ```
2. If `.agents/plugins/marketplace.json` exists, append a matching entry in its format.
3. If the README has a plugin table, add a row.

## Step 5: Validate

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/create-plugin/scripts/validate.sh" <plugin-dir>
```

Fix every `ERROR`; mention any `WARN` to the user. If the `claude` CLI is
available, `claude plugin validate <plugin-dir>` is a further check.

## Step 6: Report

Show the file tree you created, one line per component on what it does, and
how to try it locally:

```
/plugin marketplace add <path-to-repo>
/plugin install <plugin-name>@<marketplace-name>
```

Don't commit unless the user asks.
