#!/usr/bin/env bash
set -euo pipefail

CLAUDE_DIR="$HOME/.claude"
COMMANDS_DIR="$CLAUDE_DIR/commands"

echo "Installing c-suite Claude tools..."

# ── Create dirs ──────────────────────────────────────────────
mkdir -p "$COMMANDS_DIR"

# ── Copy skills ──────────────────────────────────────────────
cp "$(dirname "$0")/commands/CISO.md" "$COMMANDS_DIR/CISO.md"
echo "  ✓ /CISO skill installed → $COMMANDS_DIR/CISO.md"

cp "$(dirname "$0")/commands/CDO.md" "$COMMANDS_DIR/CDO.md"
echo "  ✓ /CDO skill installed → $COMMANDS_DIR/CDO.md"

cp "$(dirname "$0")/commands/CPO.md" "$COMMANDS_DIR/CPO.md"
echo "  ✓ /CPO skill installed → $COMMANDS_DIR/CPO.md"

echo ""
echo "Done! Restart Claude Code to activate."
echo ""
echo "Usage:"
echo "  /CISO   — full security audit (secrets, injection, auth gaps, crypto, deps)"
echo "  /CDO    — full DB audit (RLS, policies, indexes, vault, unbounded queries)"
echo "  /CPO    — product audit (feature inventory, value drivers, prioritized roadmap)"
