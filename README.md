# c-suite

Security tools for Claude Code. One command installs a `/CISO` skill and an automatic pre-push security hook that catches common vulnerabilities before they hit GitHub.

## What's included

### `/CISO` — on-demand security audit
Run `/CISO` in any Claude Code session to get a full security report:
- Hardcoded secrets and API keys
- `.env` files tracked in git
- Injection risks (XSS, SQL, command injection)
- Insecure crypto (MD5, SHA1, `InsecureSkipVerify`, `verify=False`)
- Auth gaps — routes missing middleware
- CORS misconfigurations and debug flags left on
- Secrets leaked in logs
- Dependency vulnerabilities (`npm audit`, `pip-audit`, `govulncheck`)

Output is a structured report with severity levels (CRITICAL / HIGH / MEDIUM / LOW) and specific file:line citations.

### Pre-push hook — automatic scan on `git push`
Every time Claude runs a `git push` command, the hook fires first and scans the diff for:
- Secrets being pushed
- Injection patterns in new code
- Insecure crypto additions
- Debug flags

If CRITICAL or HIGH issues are found, Claude blocks the push and asks you to fix them first.

## Requirements

- [Claude Code](https://claude.ai/code) installed
- `python3` on your PATH (comes with macOS)

## Install

```bash
git clone https://github.com/YOUR_USERNAME/c-suite.git
cd c-suite
./install.sh
```

Then restart Claude Code, or open `/hooks` once in the UI to reload config.

## Uninstall

Remove the files and settings entry manually:

```bash
rm ~/.claude/commands/CISO.md
rm ~/.claude/hooks/ciso-prepush.sh
```

Then remove the `hooks.PreToolUse` entry for `ciso-prepush` from `~/.claude/settings.json`.

## Structure

```
c-suite/
├── commands/
│   └── CISO.md              # /CISO skill — prompt instructions for Claude
├── hooks/
│   └── ciso-prepush.sh      # pre-push hook script (Python inside bash)
├── install.sh               # one-command installer
└── README.md
```
