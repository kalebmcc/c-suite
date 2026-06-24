# c-suite

Security and database tools for Claude Code. One command installs `/CISO` and `/CDO` skills — run them on demand in any project.

## What's included

### `/CISO` — security audit

Run `/CISO` in any Claude Code session for a full security report:
- Hardcoded secrets and API keys
- `.env` files tracked in git
- Injection risks (XSS, SQL, command injection)
- Insecure crypto (MD5, SHA1, `InsecureSkipVerify`, `verify=False`)
- Auth gaps — routes missing middleware
- CORS misconfigurations and debug flags left on
- Secrets leaked in logs
- Dependency vulnerabilities (`npm audit`, `pip-audit`, `govulncheck`)

### `/CDO` — database audit

Run `/CDO` in any Claude Code session for a full database security and architecture report:
- Tables missing RLS in Supabase/PostgreSQL
- UPDATE policies missing `WITH CHECK` (row ownership reassignment risk)
- Deprecated `auth.role()` usage and `user_metadata` in RLS policies
- `SECURITY DEFINER` functions and views without `security_invoker`
- Sensitive columns stored as plain TEXT (API keys, secrets, webhooks)
- Unbounded queries with no `.limit()` / `LIMIT`
- `getSession()` used for authorization (stale JWT risk)
- Missing indexes on FK columns
- **Migration compatibility gate** — before applying any migration via MCP, scans app code for references to dropped/renamed columns and issues a SAFE / APPLY+DEPLOY / BLOCKED verdict
- Live DB checks via Supabase MCP if connected (`get_advisors`, RLS gaps, policy audit)

Output is a structured report with severity levels (CRITICAL / HIGH / MEDIUM / LOW) and specific file:line citations.

## Requirements

- [Claude Code](https://claude.ai/code) installed
- `python3` on your PATH (comes with macOS)

## Install

```bash
git clone https://github.com/YOUR_USERNAME/c-suite.git
cd c-suite
./install.sh
```

Then restart Claude Code.

## Uninstall

```bash
rm ~/.claude/commands/CISO.md
rm ~/.claude/commands/CDO.md
```

## Structure

```
c-suite/
├── commands/
│   ├── CISO.md   # /CISO skill
│   └── CDO.md    # /CDO skill
├── install.sh    # one-command installer
└── README.md
```
