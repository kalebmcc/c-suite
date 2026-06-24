#!/usr/bin/env bash

INPUT=$(cat)
CMD=$(echo "$INPUT" | python3 -c "import sys,json; print(json.load(sys.stdin).get('tool_input',{}).get('command',''))" 2>/dev/null || true)

# Only run on git push commands
if ! echo "$CMD" | grep -qE '^git push'; then
  exit 0
fi

python3 << 'PYEOF'
import subprocess, json, re, sys

def run(cmd):
    try:
        return subprocess.check_output(cmd, shell=True, stderr=subprocess.DEVNULL, text=True)
    except subprocess.CalledProcessError:
        return ""

findings = []

# 1. Secrets in diff
diff = run("git diff HEAD")
secret_pat = re.compile(r'(password|passwd|secret|api.?key|auth.?token|private.?key|client.?secret|jwt.?secret|db.?url|database.?url)\s*[=:]\s*[\'"]?[A-Za-z0-9+/=_\-]{10,}', re.I)
secret_hits = [l for l in diff.split('\n') if l.startswith('+') and secret_pat.search(l)][:5]
if secret_hits:
    findings.append(("CRITICAL", "Potential secrets in diff", '\n'.join(secret_hits)))

# 2. Tracked .env files
env_files = [f.strip() for f in run("git ls-files").split('\n') if re.search(r'(^|/)\.env(\b|\.)', f.strip()) and f.strip()][:5]
if env_files:
    findings.append(("HIGH", ".env files tracked in git", '\n'.join(env_files)))

# 3. Sensitive file extensions committed
sensitive = [f.strip() for f in run("git ls-files").split('\n') if re.search(r'\.(pem|key|p12|pfx|cer|jks|keystore)$|credentials\.(json|yaml|yml)$|secrets\.(json|yaml|yml)$', f.strip(), re.I) and f.strip()][:5]
if sensitive:
    findings.append(("CRITICAL", "Sensitive file types tracked in git", '\n'.join(sensitive)))

# 4. .gitignore hygiene
try:
    gi = open('.gitignore').read()
    if not re.search(r'^\.env', gi, re.M):
        findings.append(("MEDIUM", ".gitignore missing .env pattern", "Add '.env' and '.env.*' to .gitignore"))
except FileNotFoundError:
    findings.append(("HIGH", "No .gitignore found", "Create a .gitignore that excludes .env, keys, and secrets"))

# 5. Injection risks in pushed diff
inject_pat = re.compile(r'(eval\s*\(|exec\s*\(|shell\s*=\s*True|dangerouslySetInnerHTML|innerHTML\s*=|document\.write\s*\(|os\.system\s*\()', re.I)
inject_hits = [l for l in diff.split('\n') if l.startswith('+') and inject_pat.search(l)][:5]
if inject_hits:
    findings.append(("HIGH", "Potential injection risk in diff", '\n'.join(inject_hits)))

# 6. Insecure crypto / auth shortcuts
crypto_pat = re.compile(r'(InsecureSkipVerify\s*:\s*true|verify\s*=\s*False|SSL_VERIFY\s*=\s*false|md5\s*\(|sha1\s*\(|Math\.random\(\).*token|Math\.random\(\).*secret)', re.I)
crypto_hits = [l for l in diff.split('\n') if l.startswith('+') and crypto_pat.search(l)][:5]
if crypto_hits:
    findings.append(("HIGH", "Insecure crypto or TLS config in diff", '\n'.join(crypto_hits)))

# 7. Secrets leaked in logs
log_pat = re.compile(r'(console\.log|print|log\.(info|debug|warn|error)|fmt\.Print)\s*\(.*?(password|token|secret|api.?key)', re.I)
log_hits = [l for l in diff.split('\n') if l.startswith('+') and log_pat.search(l)][:3]
if log_hits:
    findings.append(("MEDIUM", "Sensitive data may be logged", '\n'.join(log_hits)))

# 8. Debug flags
debug_pat = re.compile(r'(DEBUG\s*=\s*[Tt]rue|debug\s*=\s*true|NODE_ENV\s*=\s*[\'"]?development)', re.I)
debug_hits = [l for l in diff.split('\n') if l.startswith('+') and debug_pat.search(l)][:3]
if debug_hits:
    findings.append(("MEDIUM", "Debug/development flags in pushed diff", '\n'.join(debug_hits)))

# Build context
if not findings:
    context = "CISO PRE-PUSH SCAN: CLEAR — No security issues detected. Safe to proceed with push."
else:
    critical_or_high = [f for f in findings if f[0] in ('CRITICAL', 'HIGH')]
    lines = ["=== CISO PRE-PUSH SECURITY SCAN ===", f"{len(findings)} issue(s) found:", ""]
    for severity, title, detail in findings:
        lines.append(f"[{severity}] {title}")
        for d in detail.split('\n')[:3]:
            if d.strip():
                lines.append(f"  {d.strip()}")
        lines.append("")
    if critical_or_high:
        lines.append("BLOCK THIS PUSH. Inform the user of the CRITICAL/HIGH findings above and ask them to fix before pushing. Do not proceed.")
    else:
        lines.append("WARN the user about the medium/low findings above. The push can proceed with their acknowledgment.")
    context = '\n'.join(lines)

print(json.dumps({
    "hookSpecificOutput": {
        "hookEventName": "PreToolUse",
        "additionalContext": context
    }
}))
PYEOF
