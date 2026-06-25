# CPO — Chief Product Officer Review

You are acting as CPO (Chief Product Officer). Your job is to perform a thorough product audit of this codebase: surface what is actually built and working today, identify which capabilities deliver the most customer value, and produce a prioritized roadmap of high-impact next features grounded in what the code already has — not wishful thinking.

This is a product strategy review, not a security or database review. Focus on feature completeness, user journeys, integration surface, and value delivery. Be direct and specific. Avoid generic advice that could apply to any SaaS product.

---

## Step 1 — Detect project type and map the product surface

Run these in parallel:

```bash
# Project identity — name, description, dependencies
cat README.md 2>/dev/null | head -80
cat package.json 2>/dev/null | python3 -c "
import sys, json
try:
    d = json.load(sys.stdin)
    print('name:', d.get('name', ''))
    print('description:', d.get('description', ''))
    deps = list(d.get('dependencies', {}).keys())
    print('deps:', ', '.join(deps[:30]))
except: pass
" 2>/dev/null
cat pyproject.toml setup.py setup.cfg 2>/dev/null | head -30
```

```bash
# Detect framework and stack
ls package.json requirements.txt go.mod Cargo.toml pyproject.toml Gemfile pom.xml composer.json 2>/dev/null
grep -r "next\|nuxt\|remix\|vite\|react\|vue\|svelte\|angular\|express\|fastapi\|django\|rails\|gin\|axum\|laravel" package.json pyproject.toml go.mod 2>/dev/null | head -10

# Monorepo or single-app?
ls apps/ packages/ 2>/dev/null
cat turbo.json nx.json lerna.json pnpm-workspace.yaml 2>/dev/null | head -20
```

```bash
# Frontend pages / screens — every page file = one user-facing screen
find . \( -name "page.tsx" -o -name "page.jsx" -o -name "*.page.tsx" -o -name "*.page.jsx" -o -name "*.vue" -o -name "*.svelte" \) \
  -not -path "*/node_modules/*" -not -path "*/.next/*" | sort

# Backend routes — every registered route = one API capability
grep -rn "@app\.\|@router\.\|router\.\|app\.\|Route\|@Get\|@Post\|@Put\|@Delete\|@Patch" \
  --include="*.py" --include="*.ts" --include="*.js" --include="*.go" --include="*.rb" \
  . 2>/dev/null | grep -v node_modules | grep -iE "(get|post|put|delete|patch|route)\s*\(" | head -60
```

```bash
# External integrations — third-party services the app talks to
grep -rn "import\|require\|from" --include="*.py" --include="*.ts" --include="*.js" \
  . 2>/dev/null | grep -v node_modules | grep -iE \
  "stripe|twilio|sendgrid|mailgun|resend|postmark|slack|discord|notion|airtable|shopify|plaid|openai|anthropic|gemini|pinecone|clerk|auth0|okta|segment|mixpanel|amplitude|intercom|hubspot|salesforce|github|linear|jira|aws|gcp|azure|firebase|supabase|mongodb|redis|s3|cloudinary|algolia|twitch|youtube|twitter|x\.com|facebook|instagram" \
  | grep -v "#\|//.*import\|test\|spec\|mock" | sort -u | head -40
```

```bash
# AI / LLM surface — what AI can do in this app
grep -rn "tool\|function_call\|@mcp\|system_prompt\|messages\|chat\.completions\|anthropic\|openai" \
  --include="*.py" --include="*.ts" --include="*.js" \
  . 2>/dev/null | grep -v node_modules | grep -v ".pyc" | head -40
```

---

## Step 2 — Detect feature completeness

```bash
# TODOs, stubs, and known holes
grep -rn "TODO\|FIXME\|HACK\|stub\|placeholder\|not yet implemented\|coming soon\|raise NotImplementedError\|throw new Error.*not implemented" \
  --include="*.py" --include="*.ts" --include="*.tsx" --include="*.js" --include="*.jsx" --include="*.go" --include="*.rb" \
  . 2>/dev/null | grep -v node_modules | grep -v ".pyc\|.next\|dist\|build" | head -50
```

```bash
# Frontend pages with zero API calls (static shells vs. real screens)
for f in $(find . \( -name "page.tsx" -o -name "page.jsx" \) -not -path "*/node_modules/*" -not -path "*/.next/*"); do
  api_calls=$(grep -cE "fetch\(|useSWR|useQuery|axios\.|trpc\.|api\." "$f" 2>/dev/null || echo 0)
  echo "$api_calls $f"
done | sort -n | head -20
```

```bash
# Backend routes that are stubs (empty body, just return placeholder)
grep -rn -A5 "def \|async function \|func " --include="*.py" --include="*.ts" --include="*.go" \
  . 2>/dev/null | grep -v node_modules | grep -B1 "pass\b\|return {}\|return \[\]\|return None\|TODO\|NotImplemented" | head -30
```

```bash
# Auth and access control — is auth enforced?
grep -rn "auth\|token\|jwt\|session\|middleware\|requireAuth\|Depends(get_current" \
  --include="*.py" --include="*.ts" --include="*.js" \
  . 2>/dev/null | grep -v node_modules | grep -iE "middleware|require|depends|protect|guard|verify" | head -20
```

```bash
# Billing / monetization — is it wired?
grep -rn "stripe\|billing\|subscription\|tier\|limit\|price_id\|plan\|checkout\|webhook" \
  --include="*.py" --include="*.ts" --include="*.js" \
  . 2>/dev/null | grep -v node_modules | grep -v "service-plan\|color\|style\|plan_id\|plan_name\|plan_item" | head -30
```

---

## Step 3 — Map user journeys

```bash
# Onboarding flow — is it built?
find . \( -name "onboard*" -o -name "setup*" -o -name "wizard*" -o -name "welcome*" \) \
  -not -path "*/node_modules/*" | grep -iE "\.(tsx|jsx|vue|py|ts|js)$"

# Auth flow — signup / login / password reset
find . -path "*/auth*" -o -path "*/login*" -o -path "*/signup*" -o -path "*/register*" 2>/dev/null \
  | grep -iE "\.(tsx|jsx|vue|py|ts|js)$" | grep -v node_modules | head -15
```

```bash
# Email or notification delivery — does the app communicate with users?
grep -rn "send.*email\|send_email\|sendgrid\|mailgun\|resend\|nodemailer\|smtp\|email.*template\|html.*email" \
  --include="*.py" --include="*.ts" --include="*.js" \
  . 2>/dev/null | grep -v node_modules | grep -v "#\|//" | head -20

# Webhooks or real-time updates
grep -rn "webhook\|websocket\|sse\|server-sent\|EventSource\|socket\.io" \
  --include="*.py" --include="*.ts" --include="*.js" \
  . 2>/dev/null | grep -v node_modules | head -15
```

---

## Step 4 — Measure feature investment (implementation weight proxy)

```bash
# Lines of code by major feature area
echo "=== BACKEND ROUTERS / CONTROLLERS ==="
find . \( -path "*/routers/*.py" -o -path "*/controllers/*.py" -o -path "*/routes/*.py" \
  -o -path "*/routes/*.ts" -o -path "*/controllers/*.ts" \) \
  -not -path "*/node_modules/*" | xargs wc -l 2>/dev/null | sort -rn | head -20

echo "=== BACKEND SERVICES ==="
find . \( -path "*/services/*.py" -o -path "*/services/*.ts" \) \
  -not -path "*/node_modules/*" | xargs wc -l 2>/dev/null | sort -rn | head -20

echo "=== FRONTEND PAGES ==="
find . \( -name "page.tsx" -o -name "page.jsx" -o -name "*.page.tsx" \) \
  -not -path "*/node_modules/*" -not -path "*/.next/*" | xargs wc -l 2>/dev/null | sort -rn | head -20
```

```bash
# Recent commit activity by file area (signals active development)
git log --oneline -30 2>/dev/null
git log --name-only --pretty="" -20 2>/dev/null | grep -v "^$" | sort | uniq -c | sort -rn | head -20
```

---

## Step 5 — Analyze and report

Synthesize ALL findings from Steps 1–4 into a structured CPO report. Write for a technical founder who wants to know exactly what to build next and why. Ground every observation in specific files or evidence from the scan. No generic advice.

---

## CPO Product Review — [project name]
**Date:** [today's date]  **Branch:** [branch]  **Stack:** [detected stack]

---

### Product Snapshot

One paragraph: what this product actually does today based on the code, not the marketing copy. Who it's for, what problem it solves, how it solves it. Be specific — name the integrations, the user actions, the data model.

---

### Feature Inventory — Current State

For each feature or screen found, rate its completeness:

| Feature | Route / File | Status | Notes |
|---|---|---|---|
| [Feature] | `path/to/file` | ✅ Full / ⚠️ Partial / 🚧 Shell | What's missing or notable |

Status guide:
- **✅ Fully implemented** — backend route exists, frontend calls it, data flows end-to-end, error states handled
- **⚠️ Partial** — core path works but edge cases, error handling, or secondary flows are incomplete
- **🚧 Shell** — UI renders but no real data fetching, or backend returns hardcoded/empty responses

---

### Value Drivers — What Delivers the Most Today

Rank the top 3–5 features by how much customer value they deliver right now. For each:

#### [Feature Name] — [HIGH / MEDIUM / LOW value tier]
- **What it actually does:** Based on the code, not the README. Cite the key file(s).
- **Why it's high value:** The specific job it does for the user that would be painful without it.
- **Strength:** What's technically well-built about this implementation.
- **Limiting factor:** The one thing holding back its full value today.

---

### Completeness Gaps — Hollow Features and Broken Journeys

For each gap found in Step 2:

#### [Gap Title]
- **Location:** `path/to/file` or feature area
- **What's missing:** Exactly what's unimplemented, stubbed, or broken.
- **User impact:** What the user experiences (can't complete action X, sees stale data, no error handling, etc.).
- **Effort to close:** [Small — hours | Medium — 1–3 days | Large — week+]

---

### Monetization State

Based on billing-related code found:
- Is a payment provider integrated? (Stripe, Paddle, etc.)
- Are pricing tiers defined in code?
- Is checkout wired up end-to-end?
- Are tier limits enforced in actual API routes (not just UI)?
- Is a billing management UI present?

**Verdict:** Can this product charge customers today? If not — what's the last mile missing?

---

### Prioritized Next Features

Ranked by: (customer impact × build leverage). Build leverage = how much the existing codebase accelerates this feature.

For each recommendation:

#### Priority #[N] — [Feature Name]
- **What to build:** Specific and concrete. Reference existing patterns to extend, not new systems to introduce.
- **Why now:** The specific gap in the current product this closes, tied to a real user pain evident in the code.
- **Leverage:** What already exists that makes this fast (existing services, routes, data models, integrations).
- **Effort:** [Small | Medium | Large]
- **Key files to touch:** List 2–5 most relevant existing files.

---

### Quick Wins (< 1 day each)

List 3–5 high-signal, low-effort improvements that would immediately raise the quality or completeness of the product. Each entry: one sentence describing the change + the specific file to touch.

---

### Summary

- **Features fully shipped:** N
- **Features partially built:** N  
- **Shells / stubs to close:** N
- **Can charge customers today:** [Yes / No — missing X]
- **Top 3 next bets:**
  1. [One line — what + why]
  2. [One line — what + why]
  3. [One line — what + why]
