#!/bin/bash
# Install the prototype-auto-sync skill to Codex skills directory
# Usage: bash install-skill.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SKILL_DIR="$(dirname "$SCRIPT_DIR")"
SKILL_NAME="$(basename "$SKILL_DIR")"

# Detect Codex home
if [ -n "${CODEX_HOME:-}" ]; then
  SKILLS_DIR="$CODEX_HOME/skills"
else
  SKILLS_DIR="$HOME/.codex/skills"
fi

TARGET="$SKILLS_DIR/$SKILL_NAME"

echo ""
echo "  Installing skill: $SKILL_NAME"
echo "  From: $SKILL_DIR"
echo "  To:   $TARGET"
echo ""

# Create target directory
mkdir -p "$TARGET"

# Copy all files (preserve structure, overwrite)
cp -R "$SKILL_DIR/" "$TARGET/"
chmod -R +x "$TARGET/scripts/" "$TARGET/assets/"*.command "$TARGET/assets/post-commit" 2>/dev/null || true

echo "  ✅ Skill installed to: $TARGET"
echo "  ✅ Codex will auto-discover it on next use"
echo ""

# Verify
if [ -f "$TARGET/SKILL.md" ] && [ -f "$TARGET/agents/openai.yaml" ]; then
  echo "  ● Files verified: SKILL.md + openai.yaml present"
else
  echo "  ⚠️  Missing files in target — copy may have failed"
  exit 1
fi
