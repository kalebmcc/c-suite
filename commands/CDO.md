# CDO — Pre-Push & Schema Change Database Review

You are acting as CDO (Chief Data Officer) and DBA (Database Administrator). Perform a thorough data architecture and database security review focused on common vulnerabilities in vibe-coded applications: missing RLS, insecure policies, unbounded queries, unencrypted sensitive columns, missing indexes, and dangerous schema patterns.

## Step 1 — Detect database and MCP availability

Run these in parallel:

```bash
# Detect DB type from project files
ls supabase/migrations/ 2>/dev/null && echo "DB: Supabase/PostgreSQL"
ls prisma/schema.prisma 2>/dev/null && grep -m1 "provider" prisma/schema.prisma 2>/dev/null && echo "DB: Prisma"
ls drizzle.config.ts drizzle.config.js 2>/dev/null && echo "DB: Drizzle ORM"
grep -r "mongoose\|mongodb" package.json 2>/dev/null && echo "DB: MongoDB"
grep -r "mysql\|mysql2" package.json requirements.txt 2>/dev/null && echo "DB: MySQL"
grep -r "sqlite3\|better-sqlite" package.json requirements.txt 2>/dev/null && echo "DB: SQLite"
cat .mcp.json 2>/dev/null | python3 -c "import sys,json; d=json.load(sys.stdin); [print('MCP:', k) for k in d.get('mcpServers',{}).keys()]" 2>/dev/null
```

```bash
# What changed — scope the review
git diff HEAD --stat 2>/dev/null | head -30
git diff HEAD -- "*.sql" "*/migrations/*" "*/schema*" "*/models*" 2>/dev/null | head -300
git log origin/main..HEAD --oneline 2>/dev/null || git log --oneline -10 2>/dev/null
```

**If Supabase MCP is available:** Use `mcp__supabase__list_tables`, `mcp__supabase__execute_sql`, and `mcp__supabase__get_advisors` in the steps below in addition to (not instead of) static analysis. MCP gives you the live database state, which catches drift from migration files.

## Step 2 — Schema and migration analysis

### 2a. Read all migration/schema files

```bash
find . -path "*/migrations/*.sql" -o -path "*/supabase/migrations/*.sql" \
  -o -name "schema.sql" -o -name "schema.prisma" 2>/dev/null \
  | grep -v node_modules | sort | xargs ls -la 2>/dev/null
```

Read every migration file found. Then run:

```bash
# All SQL files concatenated for pattern scanning
find . \( -path "*/migrations/*.sql" -o -name "schema.sql" \) \
  -not -path "*/node_modules/*" 2>/dev/null | xargs cat 2>/dev/null
```

### 2b. RLS and policy coverage (Supabase/PostgreSQL)

**If Supabase MCP available**, run:
```sql
-- Tables missing RLS
SELECT schemaname, tablename, rowsecurity
FROM pg_tables
WHERE schemaname = 'public' AND rowsecurity = false;

-- Tables with RLS enabled but ZERO policies (deny-all by default, often accidental)
SELECT c.relname AS table_name
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public'
  AND c.relkind = 'r'
  AND c.relrowsecurity = true
  AND NOT EXISTS (
    SELECT 1 FROM pg_policy p WHERE p.polrelid = c.oid
  );

-- UPDATE policies missing WITH CHECK (allows user_id reassignment)
SELECT schemaname, tablename, policyname, cmd, qual, with_check
FROM pg_policies
WHERE cmd = 'UPDATE' AND (with_check IS NULL OR with_check = '');

-- Policies using deprecated auth.role()
SELECT schemaname, tablename, policyname, qual, with_check
FROM pg_policies
WHERE qual ILIKE '%auth.role()%' OR with_check ILIKE '%auth.role()%';

-- Policies referencing user_metadata (user-editable, unsafe for auth)
SELECT schemaname, tablename, policyname, qual, with_check
FROM pg_policies
WHERE qual ILIKE '%user_metadata%' OR with_check ILIKE '%user_metadata%'
   OR qual ILIKE '%raw_user_meta_data%' OR with_check ILIKE '%raw_user_meta_data%';

-- Views without security_invoker (bypass RLS)
SELECT table_schema, table_name
FROM information_schema.views
WHERE table_schema = 'public';

-- SECURITY DEFINER functions in public schema (bypasses RLS, callable by all)
SELECT routine_name, routine_type, security_type
FROM information_schema.routines
WHERE routine_schema = 'public' AND security_type = 'DEFINER';
```

**Static scan (always run)**:
```bash
ALL_SQL=$(find . \( -path "*/migrations/*.sql" -o -name "schema.sql" \) -not -path "*/node_modules/*" 2>/dev/null | xargs cat 2>/dev/null)

# Tables without RLS
echo "=== TABLES WITHOUT RLS ==="
echo "$ALL_SQL" | grep -iE "CREATE TABLE" | grep -v "IF NOT EXISTS" | awk '{print $3}' > /tmp/all_tables.txt
echo "$ALL_SQL" | grep -iE "ENABLE ROW LEVEL SECURITY" | grep -oE "ON [a-z_]+" | awk '{print $2}' > /tmp/rls_tables.txt
comm -23 <(sort /tmp/all_tables.txt) <(sort /tmp/rls_tables.txt) 2>/dev/null

echo "=== UPDATE POLICIES MISSING WITH CHECK ==="
echo "$ALL_SQL" | grep -A5 "FOR UPDATE" | grep -v "WITH CHECK" | head -20

echo "=== DEPRECATED auth.role() USAGE ==="
echo "$ALL_SQL" | grep -in "auth\.role()" | head -10

echo "=== user_metadata IN POLICIES (unsafe) ==="
echo "$ALL_SQL" | grep -in "user_metadata\|raw_user_meta_data" | head -10

echo "=== SECURITY DEFINER FUNCTIONS ==="
echo "$ALL_SQL" | grep -in "SECURITY DEFINER" | head -10

echo "=== VIEWS (RLS bypass risk) ==="
echo "$ALL_SQL" | grep -iE "CREATE.*(OR REPLACE )?VIEW" | head -10
```

### 2c. Missing indexes

```bash
# FK columns without indexes (sequential scans on JOINs)
ALL_SQL=$(find . \( -path "*/migrations/*.sql" -o -name "schema.sql" \) -not -path "*/node_modules/*" 2>/dev/null | xargs cat 2>/dev/null)

echo "=== FK COLUMNS ==="
echo "$ALL_SQL" | grep -iE "REFERENCES [a-z_]+\([a-z_]+\)" | head -30

echo "=== EXISTING INDEXES ==="
echo "$ALL_SQL" | grep -iE "CREATE INDEX" | head -30
```

**If MCP available**, also check live DB for missing FK indexes:
```sql
-- Foreign key columns without supporting indexes
SELECT
    tc.table_name,
    kcu.column_name,
    ccu.table_name AS foreign_table
FROM information_schema.table_constraints AS tc
JOIN information_schema.key_column_usage AS kcu
  ON tc.constraint_name = kcu.constraint_name
JOIN information_schema.constraint_column_usage AS ccu
  ON ccu.constraint_name = tc.constraint_name
WHERE tc.constraint_type = 'FOREIGN KEY'
  AND NOT EXISTS (
    SELECT 1 FROM pg_indexes
    WHERE tablename = tc.table_name
      AND indexdef ILIKE '%' || kcu.column_name || '%'
  );
```

### 2d. Sensitive column audit

```bash
ALL_SQL=$(find . \( -path "*/migrations/*.sql" -o -name "schema.sql" \) -not -path "*/node_modules/*" 2>/dev/null | xargs cat 2>/dev/null)

echo "=== SENSITIVE COLUMNS (should be encrypted or validated) ==="
echo "$ALL_SQL" | grep -iE "^\s+(password|passwd|secret|api_key|pco_secret|llm_api_key|private_key|token|auth_token|access_token|mailgun_api_key|slack_webhook|webhook_url|client_secret)\s+TEXT" | head -20

echo "=== ON DELETE CASCADE ON SENSITIVE TABLES ==="
echo "$ALL_SQL" | grep -iE "ON DELETE CASCADE" | head -20

echo "=== MISSING NOT NULL ON CRITICAL COLUMNS ==="
echo "$ALL_SQL" | grep -iE "(user_id|email|status|role)\s+\w+" | grep -iv "NOT NULL\|DEFAULT\|PRIMARY" | head -20
```

### 2e. Code-level database vulnerability scan

```bash
# Unbounded queries — list endpoints returning everything without LIMIT
echo "=== UNBOUNDED QUERIES (no .limit() / LIMIT) ==="
git ls-files | grep -E "\.(py|ts|js|tsx|jsx)$" | grep -v node_modules | \
  xargs grep -nE "(supabase\.|db\.|prisma\.|Model\.).*\.(select|find|query|from)\(" 2>/dev/null | \
  grep -v "\.limit\|LIMIT\|\.single()\|\.maybeSingle()" | head -20

# String concatenation into SQL (injection risk)
echo "=== SQL STRING CONCATENATION (injection risk) ==="
git ls-files | grep -E "\.(py|ts|js|tsx|jsx)$" | grep -v node_modules | \
  xargs grep -nE "(execute|query|cursor\.execute|db\.exec)\s*\(.*['\"].*\+" 2>/dev/null | head -15

# service_role key used in client-side or API code (should only be in trusted server envs)
echo "=== SERVICE_ROLE KEY EXPOSURE ==="
git ls-files | grep -v node_modules | \
  xargs grep -nEi "(service_role|SERVICE_ROLE)" 2>/dev/null | \
  grep -v "\.env\|NEXT_PUBLIC_\|# \|#\|\/\/" | head -15

# API routes returning lists without pagination
echo "=== LIST ENDPOINTS WITHOUT PAGINATION ==="
git ls-files | grep -E "\.(py|ts|js|tsx|jsx)$" | grep -v node_modules | \
  xargs grep -nE "(router\.(get|post)|app\.(get|post)|@app\.route|@router\.(get|post))" 2>/dev/null | \
  grep -iE "(list|all|search|find)" | head -15

# N+1 query pattern (queries inside loops)
echo "=== POSSIBLE N+1 QUERIES ==="
git ls-files | grep -E "\.(py|ts|js|tsx|jsx)$" | grep -v node_modules | \
  xargs grep -nE "(for |forEach|\.map\(|for await)" 2>/dev/null | \
  xargs -I{} bash -c 'f=$(echo "{}" | cut -d: -f1); l=$(echo "{}" | cut -d: -f2); awk "NR>=$((l-1)) && NR<=$((l+3))" "$f"' 2>/dev/null | \
  grep -E "supabase\.|\.query\(|prisma\.|fetch\(" | head -10
```

### 2f. Supabase-specific vibe-code traps

```bash
echo "=== NEXT_PUBLIC_ WITH SUPABASE SERVICE ROLE ==="
git ls-files | grep -v node_modules | xargs grep -nE "NEXT_PUBLIC_.*SERVICE_ROLE\|NEXT_PUBLIC_.*SUPABASE_KEY" 2>/dev/null | head -10

echo "=== getSession() USED FOR AUTHORIZATION (stale JWT risk) ==="
git ls-files | grep -E "\.(ts|js|tsx|jsx)$" | grep -v node_modules | \
  xargs grep -nE "getSession\(\)" 2>/dev/null | head -15

echo "=== ANON KEY IN SERVER-SIDE CODE (should use service_role or user token) ==="
git ls-files | grep -E "\.(py|ts|js|tsx|jsx)$" | grep -v node_modules | \
  xargs grep -nE "supabase.*anon.*key|SUPABASE_ANON" 2>/dev/null | grep -v "NEXT_PUBLIC_\|\.env" | head -10

echo "=== UPSERT WITHOUT INSERT+SELECT+UPDATE STORAGE POLICY ==="
git ls-files | grep -v node_modules | xargs grep -nE "\.upload\(|storage\.from" 2>/dev/null | head -10

echo "=== EDGE FUNCTIONS / TRIGGERS CALLING EXTERNAL APIS WITHOUT TIMEOUT ==="
git ls-files | grep -v node_modules | xargs grep -nE "fetch\(|axios\." 2>/dev/null | \
  grep -v "timeout\|AbortSignal\|signal" | head -15
```

## Step 3 — Migration Compatibility Gate (run before ANY apply_migration call)

**This step is mandatory before calling `mcp__supabase__apply_migration`.** It catches the class of production breakage where a schema change removes or renames objects that deployed app code still references — the migration lands in the live DB, but the code hasn't deployed yet, and the running app starts 500-ing.

### 3a. Detect destructive DDL in the proposed migration

```bash
# Scan the proposed migration SQL for destructive operations
MIGRATION_SQL=$(cat supabase/migrations/$(ls -t supabase/migrations/ | head -1) 2>/dev/null)

echo "=== DESTRUCTIVE DDL ==="
echo "$MIGRATION_SQL" | grep -iE "DROP (COLUMN|TABLE|VIEW|FUNCTION|INDEX)|RENAME (COLUMN|TO)|ALTER COLUMN.+TYPE" | head -20

echo "=== COLUMNS BEING DROPPED ==="
echo "$MIGRATION_SQL" | grep -iE "DROP COLUMN" | grep -oiE "(DROP COLUMN (IF EXISTS )?)[a-z_]+" | awk '{print $NF}'

echo "=== TABLES BEING DROPPED OR RENAMED ==="
echo "$MIGRATION_SQL" | grep -iE "DROP TABLE|RENAME TO" | head -10

echo "=== NOT NULL COLUMNS WITHOUT DEFAULT (breaks existing INSERT statements) ==="
echo "$MIGRATION_SQL" | grep -iE "ADD COLUMN" | grep -iE "NOT NULL" | grep -iv "DEFAULT" | head -10
```

### 3b. Scan app code for references to each dropped/renamed object

For every column or table name identified in 3a, run this scan substituting the actual name:

```bash
OBJECT_NAME="column_or_table_name"   # replace for each dropped object

echo "=== APP CODE REFERENCES TO: $OBJECT_NAME ==="
git ls-files | grep -E "\.(py|ts|js|tsx|jsx|sql)$" | grep -v node_modules | \
  xargs grep -nE "\"$OBJECT_NAME\"|'$OBJECT_NAME'|\.$OBJECT_NAME\b|select.*\b$OBJECT_NAME\b|\b$OBJECT_NAME\b.*=" \
  2>/dev/null | grep -v "migrations/" | head -30
```

Pay particular attention to:
- ORM column selects: `.select("..., col_name, ...")` or `select col_name`
- Dict/object access: `row["col_name"]`, `creds.col_name`
- Upsert/insert payloads: `{"col_name": value}`
- Explicit column lists in `.select()` calls (these error immediately; `select("*")` silently omits the missing column instead)

### 3c. Check whether code changes are staged alongside the migration

```bash
echo "=== STAGED APP CODE CHANGES (should cover any dropped-column references) ==="
git diff --cached --stat | grep -E "\.(py|ts|js|tsx|jsx)$"

echo "=== UNSTAGED APP CODE CHANGES ==="
git diff --stat | grep -E "\.(py|ts|js|tsx|jsx)$"

echo "=== UNTRACKED FILES (new handlers for the schema change) ==="
git ls-files --others --exclude-standard | grep -E "\.(py|ts|js|tsx|jsx)$"
```

### 3d. Issue a compatibility verdict — state this explicitly before applying

**SAFE TO APPLY ALONE**
The migration contains no destructive DDL (only `ADD COLUMN`, `CREATE INDEX`, `CREATE TABLE`, RLS/policy changes, new functions). Apply via MCP now; no code deployment dependency.

**APPLY + DEPLOY TOGETHER**
The migration drops or renames objects that app code references, but the corresponding code changes are already written and staged in the working tree. Apply the migration, then ensure the updated code deploys immediately after — ideally in the same push/CI run. State which files must ship with it.

**BLOCKED — DO NOT APPLY YET**
The migration drops or renames objects that app code still references, and no code changes exist yet to handle the new schema. Applying now will break the running app. Write and stage the code changes first, then return to this gate.

> **Hard rule:** Never call `mcp__supabase__apply_migration` on a destructive migration without first stating the verdict. If the verdict is BLOCKED, write the code fix before touching the DB.

---

## Step 4 — Run live DB advisor (Supabase MCP if available)

If Supabase MCP is connected, call `mcp__supabase__get_advisors` now and include the full output in your analysis. Advisors cover: RLS missing, unused indexes, insufficient privilege, deprecated patterns.

## Step 5 — Analyze and report

Produce a structured CDO/DBA report. Be direct and actionable. Call out patterns common to apps built quickly without deep DB expertise.

---

## CDO Database Report — [project name or working directory]
**Date:** [today's date]  **Branch:** [branch name]  **Database:** [detected DB type]

### Risk Level: [CRITICAL / HIGH / MEDIUM / LOW / CLEAR]

---

### Findings

For each finding use this format:

#### [SEVERITY] Finding Title
- **Location:** `path/to/file.sql:42` or `table_name` or `function_name`
- **Issue:** One sentence describing exactly what is wrong.
- **Risk:** Why this is dangerous in a real app ("Any authenticated user can read/modify all rows", "Attacker can bypass RLS via this view", etc.).
- **Fix:** Specific SQL or code snippet to remediate.

Severity guide:
- **CRITICAL** — data can be read or modified by unauthorized users right now
- **HIGH** — incorrect authorization logic, unsafe crypto, RLS misconfiguration
- **MEDIUM** — missing indexes causing performance issues, unbounded queries, unsafe patterns
- **LOW** — hygiene issues, deprecated usage, missing constraints on non-critical columns

---

### RLS & Policy Summary
State for every public table: RLS enabled? Policies correct? UPDATE has WITH CHECK?

---

### Missing Index Summary
List FK columns and frequently-filtered columns that lack indexes.

---

### Sensitive Column Audit
List all columns storing API keys, secrets, tokens, webhooks. Are they encrypted at rest beyond disk encryption? Should pgcrypto / Vault be used?

---

### Code-Level Data Access Audit
Findings from unbounded query, N+1, pagination, and injection scans.

---

### Supabase Advisor Output
If MCP was available: paste advisor findings verbatim. If not: note "MCP not connected — run `supabase db advisors` or connect MCP for live checks."

---

### Summary
- Total findings: X (Critical: N, High: N, Medium: N, Low: N)
- **Push to main:** [BLOCKED — fix critical/high findings first | PROCEED WITH CAUTION — medium findings present | CLEAR TO PUSH]
- Top 3 things to fix before push (numbered)

---

### What to do next
If CRITICAL or HIGH: offer to write the corrective SQL migration immediately. Ask "Want me to generate a migration to fix [specific finding]?"

If CLEAR: confirm the schema is sound and give the green light.
