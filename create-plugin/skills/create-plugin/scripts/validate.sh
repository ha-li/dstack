#!/usr/bin/env bash
# Checks a plugin folder's layout. Prints ERROR/WARN/OK lines; exits 1 on any ERROR.
set -uo pipefail

dir="${1:?usage: validate.sh <plugin-dir>}"
dir="${dir%/}"
errors=0
err()  { echo "ERROR: $*"; errors=$((errors + 1)); }
warn() { echo "WARN: $*"; }

json_ok() { python3 -c 'import json,sys; json.load(open(sys.argv[1]))' "$1" 2>/dev/null; }
json_get() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get(sys.argv[2], ""))' "$1" "$2" 2>/dev/null; }

[ -d "$dir" ] || { echo "ERROR: $dir is not a directory"; exit 1; }
name=$(basename "$dir")

# Manifest
manifest="$dir/.claude-plugin/plugin.json"
if [ ! -f "$manifest" ]; then
  err "missing $manifest"
elif ! json_ok "$manifest"; then
  err "$manifest is not valid JSON"
else
  mname=$(json_get "$manifest" name)
  [ -n "$mname" ] || err "plugin.json has no \"name\""
  [ "$mname" = "$name" ] || warn "plugin.json name '$mname' differs from folder '$name'"
  echo "$mname" | grep -Eq '^[a-z0-9]+(-[a-z0-9]+)*$' || err "name '$mname' is not kebab-case"
  [ -n "$(json_get "$manifest" description)" ] || warn "plugin.json has no description"
  [ -n "$(json_get "$manifest" version)" ] || warn "plugin.json has no version"
fi

# Components misplaced inside .claude-plugin/
for c in skills agents hooks commands; do
  [ -e "$dir/.claude-plugin/$c" ] && err "$c/ is inside .claude-plugin/; move it to the plugin root"
done

# Skills
[ -f "$dir/skills/SKILL.md" ] && err "skills/SKILL.md must be skills/<skill-name>/SKILL.md"
for skill in "$dir"/skills/*/SKILL.md; do
  [ -f "$skill" ] || continue
  sname=$(basename "$(dirname "$skill")")
  head -1 "$skill" | grep -q '^---$' || { err "$skill has no frontmatter"; continue; }
  fm=$(awk 'NR==1{next} /^---$/{exit} {print}' "$skill")
  echo "$fm" | grep -q '^description:' || err "$skill frontmatter has no description"
  fmname=$(echo "$fm" | sed -n 's/^name:[[:space:]]*//p')
  [ -z "$fmname" ] || [ "$fmname" = "$sname" ] || warn "$skill name '$fmname' differs from folder '$sname'"
done

# Agents
for agent in "$dir"/agents/*.md; do
  [ -f "$agent" ] || continue
  head -1 "$agent" | grep -q '^---$' || { err "$agent has no frontmatter"; continue; }
  fm=$(awk 'NR==1{next} /^---$/{exit} {print}' "$agent")
  echo "$fm" | grep -q '^name:' || err "$agent frontmatter has no name"
  echo "$fm" | grep -q '^description:' || err "$agent frontmatter has no description"
done

# Hooks
if [ -f "$dir/hooks/hooks.json" ]; then
  json_ok "$dir/hooks/hooks.json" || err "hooks/hooks.json is not valid JSON"
  for script in "$dir"/hooks/*.sh; do
    [ -f "$script" ] || continue
    [ -x "$script" ] || err "$script is not executable (chmod +x)"
  done
  grep -Eq '"command":[[:space:]]*"/' "$dir/hooks/hooks.json" \
    && warn "hooks.json uses an absolute path; use \${CLAUDE_PLUGIN_ROOT}"
fi

# MCP
[ -f "$dir/.mcp.json" ] && { json_ok "$dir/.mcp.json" || err ".mcp.json is not valid JSON"; }

# Marketplace registration (repo root = parent of plugin dir)
root=$(dirname "$dir")
mp="$root/.claude-plugin/marketplace.json"
if [ -f "$mp" ]; then
  if ! json_ok "$mp"; then
    err "$mp is not valid JSON"
  elif ! python3 -c 'import json,sys; sys.exit(0 if any(p.get("name")==sys.argv[2] for p in json.load(open(sys.argv[1])).get("plugins",[])) else 1)' "$mp" "$name"; then
    err "$name is not listed in $mp"
  fi
fi
codex="$root/.agents/plugins/marketplace.json"
if [ -f "$codex" ]; then
  json_ok "$codex" || err "$codex is not valid JSON"
  grep -q "\"$name\"" "$codex" || warn "$name is not listed in $codex"
fi

[ "$errors" -eq 0 ] && echo "OK: $dir" || exit 1
