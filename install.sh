#!/usr/bin/env bash
set -euo pipefail

CLAUDE_DIR="$HOME/.claude"
COMMANDS_DIR="$CLAUDE_DIR/commands"
HOOKS_DIR="$CLAUDE_DIR/hooks"
SETTINGS="$CLAUDE_DIR/settings.json"

echo "Installing c-suite Claude tools..."

# ── Create dirs ──────────────────────────────────────────────
mkdir -p "$COMMANDS_DIR" "$HOOKS_DIR"

# ── Copy skill ───────────────────────────────────────────────
cp "$(dirname "$0")/commands/CISO.md" "$COMMANDS_DIR/CISO.md"
echo "  ✓ /CISO skill installed → $COMMANDS_DIR/CISO.md"

# ── Copy hook ────────────────────────────────────────────────
cp "$(dirname "$0")/hooks/ciso-prepush.sh" "$HOOKS_DIR/ciso-prepush.sh"
chmod +x "$HOOKS_DIR/ciso-prepush.sh"
echo "  ✓ pre-push hook installed → $HOOKS_DIR/ciso-prepush.sh"

# ── Merge hook into settings.json ────────────────────────────
# Creates settings.json if missing, otherwise merges without clobbering existing keys.
if [ ! -f "$SETTINGS" ]; then
  echo '{}' > "$SETTINGS"
fi

python3 - "$SETTINGS" <<'PYEOF'
import json, sys

path = sys.argv[1]
with open(path) as f:
    cfg = json.load(f)

hook_entry = {
    "matcher": "Bash",
    "hooks": [{
        "type": "command",
        "command": "bash ~/.claude/hooks/ciso-prepush.sh",
        "timeout": 30,
        "statusMessage": "CISO security scan running..."
    }]
}

hooks = cfg.setdefault("hooks", {})
pre = hooks.setdefault("PreToolUse", [])

# Avoid duplicate — check if ciso-prepush is already wired
already = any(
    any("ciso-prepush" in h.get("command", "") for h in entry.get("hooks", []))
    for entry in pre
)
if not already:
    pre.append(hook_entry)

with open(path, "w") as f:
    json.dump(cfg, f, indent=2)
    f.write("\n")
PYEOF

echo "  ✓ pre-push hook wired into $SETTINGS"
echo ""
echo "Done! Restart Claude Code (or open /hooks once) to activate."
echo ""
echo "Usage:"
echo "  /CISO          — run a full security scan on any project"
echo "  git push ...   — CISO scan runs automatically before every push"
