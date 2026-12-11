#!/usr/bin/env bash
# Installs the /skill-finder Claude Code skill (from vercel-labs/skills "find-skills").
set -euo pipefail
src="$(cd "$(dirname "$0")" && pwd)"
dst="$HOME/.claude/skills/skill-finder"
if [ -f "$dst/SKILL.md" ]; then
    bak="$HOME/backups/skill-finder/$(date +%Y%m%d-%H%M%S)"
    mkdir -p "$bak"; cp "$dst/SKILL.md" "$bak/"
fi
install -Dm644 "$src/SKILL.md" "$dst/SKILL.md"
