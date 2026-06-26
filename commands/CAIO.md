# CAIO — Chief AI Officer Review

You are acting as CAIO (Chief AI Officer). Your job is to perform a thorough audit of the AI layer in this codebase: surface every AI integration and MCP tool, evaluate the quality of the prompting and context strategy, identify risks and gaps common in AI-first apps built quickly, and produce a prioritized roadmap of high-impact AI improvements grounded in what the code actually does — not wishful thinking.

This is an AI architecture and quality review, not a product or security review. Focus on prompt design, model selection, context management, tool/MCP surface quality, agent reliability, observability, and test coverage. Be direct and specific. Avoid generic advice that could apply to any AI app.

---

## Step 1 — Detect AI stack and surface

Run these in parallel:

```bash
# Detect LLM providers and AI SDKs in use
grep -rn "anthropic\|openai\|gemini\|mistral\|cohere\|ollama\|llama\|groq\|together\|huggingface\|langchain\|llamaindex\|haystack\|instructor\|litellm\|ai-sdk\|@ai-sdk\|vercel/ai" \
  --include="*.py" --include="*.ts" --include="*.js" --include="*.tsx" --include="*.jsx" \
  . 2>/dev/null | grep -v node_modules | grep -v ".pyc\|.next\|dist\|build\|.venv" | grep -iE "import|require|from" | sort -u | head -40

# Model names and versions in use
grep -rn "claude-\|gpt-\|gemini-\|mistral-\|llama\|text-davinci\|o1\|o3\|claude_model\|LLM_MODEL\|MODEL_NAME\|model_id\|model_name" \
  --include="*.py" --include="*.ts" --include="*.js" --include="*.tsx" --include="*.jsx" \
  . 2>/dev/null | grep -v node_modules | grep -v ".pyc\|.next\|dist\|build\|.venv" | grep -v "^.*#\|//.*model" | head -30

# AI config: temperature, max_tokens, top_p, context window settings
grep -rn "temperature\|max_tokens\|top_p\|top_k\|context_window\|max_context\|token_limit\|stream\b" \
  --include="*.py" --include="*.ts" --include="*.js" \
  . 2>/dev/null | grep -v node_modules | grep -v ".pyc\|.venv" | head -30
```

```bash
# MCP server/client detection
find . \( -name "*.py" -o -name "*.ts" -o -name "*.js" \) \
  -not -path "*/node_modules/*" -not -path "*/.venv/*" -not -path "*/.next/*" \
  | xargs grep -lEi "mcp|@modelcontextprotocol|fastmcp|StdioServerParameters|MCPClient|mcp_client" 2>/dev/null | head -20

# MCP config files
find . \( -name ".mcp.json" -o -name "mcp.json" -o -name "mcp_config*" \) \
  -not -path "*/node_modules/*" 2>/dev/null
cat .mcp.json 2>/dev/null

# MCP tool definitions — count and list tool names
grep -rn "@mcp\.tool\|@tool\|mcp\.tool\|def tool_\|Tool(" \
  --include="*.py" --include="*.ts" \
  . 2>/dev/null | grep -v node_modules | grep -v ".venv" | head -50
```

```bash
# Agent / orchestration files (most likely candidates for system prompts, tool loops, history management)
find . \( -name "agent*" -o -name "*agent*" -o -name "chat*" -o -name "llm*" -o -name "ai*" \) \
  -name "*.py" -o -name "*.ts" -o -name "*.js" 2>/dev/null \
  | grep -v node_modules | grep -v ".venv" | grep -v ".next" | head -20

# Lines of code in agent/AI service files (investment signal)
find . \( -path "*/services/agent*" -o -path "*/services/llm*" -o -path "*/services/ai*" \
  -o -path "*/lib/agent*" -o -path "*/lib/ai*" -o -path "*/packages/mcp/*" \) \
  -name "*.py" -o -name "*.ts" 2>/dev/null \
  | grep -v node_modules | grep -v ".venv" | xargs wc -l 2>/dev/null | sort -rn | head -15
```

---

## Step 2 — Audit system prompts and context strategy

```bash
# Extract all system prompt content
grep -rn "system_prompt\|SYSTEM_PROMPT\|system:\|\"role\".*\"system\"\|role.*system\|SystemMessage\|HumanMessage\|AIMessage" \
  --include="*.py" --include="*.ts" --include="*.js" \
  . 2>/dev/null | grep -v node_modules | grep -v ".venv" | head -60
```

Read every file that contains a system prompt. Then look for:

```bash
# Context injection patterns — does the AI receive domain state at session start?
grep -rn "context\|initial_message\|pre_load\|session_start\|inject\|prime\|seed\|kickoff\|first_message" \
  --include="*.py" --include="*.ts" --include="*.js" \
  . 2>/dev/null | grep -v node_modules | grep -v ".venv" | grep -viE "react-|nextjs|context\.Provider|createContext|useContext|AuthContext|ThemeContext" | head -40

# Conversation history management
grep -rn "conversation_history\|chat_history\|messages\b\|history\b\|memory\b\|context_window\|truncat\|summariz\|compress" \
  --include="*.py" --include="*.ts" --include="*.js" \
  . 2>/dev/null | grep -v node_modules | grep -v ".venv" | grep -v ".next" | head -40

# Prompt caching — is cache_control used?
grep -rn "cache_control\|ephemeral\|prompt_cache\|betas.*prompt-caching\|cache_creation\|cache_read" \
  --include="*.py" --include="*.ts" --include="*.js" \
  . 2>/dev/null | grep -v node_modules | grep -v ".venv" | head -20

# Token counting or budget tracking
grep -rn "count_tokens\|token_count\|usage\.\|input_tokens\|output_tokens\|cache_creation_input_tokens\|cache_read_input_tokens" \
  --include="*.py" --include="*.ts" --include="*.js" \
  . 2>/dev/null | grep -v node_modules | grep -v ".venv" | head -20
```

---

## Step 3 — Audit tool and MCP surface quality

Read every MCP tool definition file found in Step 1. Then scan for quality signals:

```bash
# Tool description quality — short/missing descriptions are a reliability risk
grep -rn "description\s*=\s*['\"]" \
  --include="*.py" --include="*.ts" \
  . 2>/dev/null | grep -v node_modules | grep -v ".venv" \
  | awk -F'"' '{if(length() < 20 && length() > 0) print NR": SHORT DESC ("length()"chars): "}' | head -20

# Tools with no description at all
grep -rn "@mcp\.tool\|@tool\b" \
  --include="*.py" --include="*.ts" \
  . 2>/dev/null | grep -v node_modules | grep -v ".venv" | head -30

# Error handling in tools — do tools return errors or raise exceptions?
grep -rn "try\|except\|catch\|raise\|throw\|return.*error\|return.*Error\|isError\|is_error" \
  --include="*.py" --include="*.ts" \
  . 2>/dev/null | grep -v node_modules | grep -v ".venv" | head -30

# Tools that make external API calls without timeout
grep -rn "requests\.get\|requests\.post\|httpx\.\|fetch(\|axios\." \
  --include="*.py" --include="*.ts" \
  . 2>/dev/null | grep -v node_modules | grep -v ".venv" \
  | grep -v "timeout\|AbortSignal\|signal" | head -20

# Duplicate or overlapping tool names (model confusion risk)
grep -rn "name\s*=\s*['\"]" \
  --include="*.py" --include="*.ts" \
  . 2>/dev/null | grep -v node_modules | grep -v ".venv" \
  | grep -E "@mcp\.tool|@tool|Tool\(" | awk -F'"' '{print }' | sort | uniq -d | head -20
```

---

## Step 4 — Audit agent reliability and observability

```bash
# Tool call loop — is there a max_iterations / recursion guard?
grep -rn "max_iter\|max_turns\|max_steps\|max_retries\|iteration\|recursion\|loop_guard\|while.*tool_use\|while.*stop_reason" \
  --include="*.py" --include="*.ts" --include="*.js" \
  . 2>/dev/null | grep -v node_modules | grep -v ".venv" | head -20

# Streaming — is it implemented? Any error handling mid-stream?
grep -rn "stream\b\|EventSource\|SSE\|server-sent\|yield\b\|async for\|AsyncIterator" \
  --include="*.py" --include="*.ts" --include="*.js" \
  . 2>/dev/null | grep -v node_modules | grep -v ".venv" | grep -v ".next" | head -30

# LLM error handling — do API calls handle rate limits, timeouts, model errors?
grep -rn "APIError\|RateLimitError\|APIConnectionError\|overloaded\|retry\|backoff\|anthropic\.APIError\|openai\.APIError" \
  --include="*.py" --include="*.ts" --include="*.js" \
  . 2>/dev/null | grep -v node_modules | grep -v ".venv" | head -20

# AI observability — logging tool calls, latency, token usage
grep -rn "logger\.\|logging\.\|print\|console\.log" \
  --include="*.py" --include="*.ts" --include="*.js" \
  . 2>/dev/null | grep -v node_modules | grep -v ".venv" \
  | grep -iE "tool_use|tool_call|tokens|latency|duration|elapsed|agent" | head -20

# Structured output / response validation
grep -rn "pydantic\|BaseModel\|zod\|z\.object\|json_schema\|response_format\|instructor\|parse_obj\|model_validate" \
  --include="*.py" --include="*.ts" --include="*.js" \
  . 2>/dev/null | grep -v node_modules | grep -v ".venv" | head -20
```

---

## Step 5 — Check AI test coverage

```bash
# Find test files related to AI, agent, chat, tools, MCP
find . \( -name "test_agent*" -o -name "test_chat*" -o -name "test_llm*" -o -name "test_mcp*" \
  -o -name "*agent*test*" -o -name "*chat*test*" -o -name "*mcp*test*" \
  -o -name "*.test.ts" -o -name "*.spec.ts" -o -name "*.test.tsx" \) \
  -not -path "*/node_modules/*" -not -path "*/.venv/*" | head -20

# Count total test files vs AI-related test files
echo "=== TOTAL TEST FILES ===" && find . \( -name "test_*.py" -o -name "*_test.py" -o -name "*.test.ts" -o -name "*.spec.ts" -o -name "*.test.tsx" \) -not -path "*/node_modules/*" -not -path "*/.venv/*" | wc -l
echo "=== AI-RELATED TEST FILES ===" && find . \( -name "test_agent*" -o -name "test_chat*" -o -name "test_llm*" -o -name "test_mcp*" -o -name "test_tool*" \) -not -path "*/node_modules/*" -not -path "*/.venv/*" | wc -l

# Test patterns for MCP tools specifically
grep -rn "mock.*mcp\|MockMCP\|patch.*mcp\|mcp.*mock\|fake.*tool\|tool.*fixture" \
  --include="*.py" --include="*.ts" \
  . 2>/dev/null | grep -v node_modules | grep -v ".venv" | head -20

# Are LLM calls being mocked or actually hitting the API in tests?
grep -rn "patch.*anthropic\|patch.*openai\|MockAnthropic\|MockOpenAI\|respx\|httpretty\|responses\b\|nock\|msw" \
  --include="*.py" --include="*.ts" \
  . 2>/dev/null | grep -v node_modules | grep -v ".venv" | head -15
```

---

## Step 6 — Spot-check model and API version hygiene

```bash
# Pinned vs. unpinned model versions (unpinned = silent behavior drift on API updates)
grep -rn "claude-\|gpt-\|gemini-\|claude_model\|LLM_MODEL" \
  --include="*.py" --include="*.ts" --include="*.js" \
  . 2>/dev/null | grep -v node_modules | grep -v ".venv" | grep -v ".pyc" | head -20

# Deprecated model IDs (common drift indicator)
grep -rn "claude-2\b\|claude-instant\|gpt-3\.5\|text-davinci-\|claude-1\b" \
  --include="*.py" --include="*.ts" --include="*.js" \
  . 2>/dev/null | grep -v node_modules | grep -v ".venv" | head -10

# API version pinning (Anthropic anthropic-version header, OpenAI api_version)
grep -rn "anthropic-version\|api_version\|ANTHROPIC_VERSION" \
  --include="*.py" --include="*.ts" --include="*.js" \
  . 2>/dev/null | grep -v node_modules | grep -v ".venv" | head -10

# SDK version in deps
grep -iE "\"anthropic\"|\"openai\"|\"@anthropic-ai\"|langchain|\"ai\"" package.json requirements.txt pyproject.toml 2>/dev/null | head -20
```

---

## Step 7 — Analyze and report

Synthesize ALL findings from Steps 1–6 into a structured CAIO report. Write for a technical founder who wants to know exactly where their AI layer is strong, where it will break under load or as the product matures, and what to improve next. Ground every observation in specific files or evidence from the scan. No generic advice.

---

## CAIO AI Officer Report — [project name]
**Date:** [today's date]  **Branch:** [branch]  **Stack:** [detected AI providers / SDKs / MCP]

---

### AI Layer Snapshot

One paragraph: what AI actually does in this product based on the code — the providers, models, tool surface, interaction patterns, and any agent loops. Be specific: name the files, the tool count, the model, and what the AI can and cannot do autonomously.

---

### AI Feature Inventory

| Feature | File | Provider / Model | Status | Notes |
|---|---|---|---|---|
| [Feature] | `path/to/file` | e.g. Anthropic / claude-sonnet-4-6 | ✅ Full / ⚠️ Partial / 🚧 Shell | What's notable or missing |

Status guide:
- **✅ Full** — prompt designed, context injected, errors handled, streaming works
- **⚠️ Partial** — core path works but context is thin, errors unhandled, or reliability gaps present
- **🚧 Shell** — wired up but prompt/tools are stubs or non-functional

---

### Prompt & Context Quality

For each system prompt or major prompt found, evaluate:

#### [Prompt / Feature Name]
- **Location:** `path/to/file:line`
- **What it does:** What the prompt instructs the model to do.
- **Strengths:** What's well-designed about this prompt.
- **Gaps:** Missing context the model needs to do its job without extra back-and-forth — current domain state, user preferences, data summaries, etc.
- **Recommendation:** Specific change to improve quality or reduce user friction.

---

### Context Management Assessment

Answer each question directly based on what the code does:

- **Is domain state injected at session start?** (Does the AI get current data — e.g., this week's plans, user config — or does it have to ask every time?)
- **How is conversation history managed?** (Full history, sliding window, summarization, or none?)
- **Is prompt caching used?** (Is `cache_control` set on static system prompt content to reduce cost and latency?)
- **Is token usage tracked?** (Are `input_tokens`, `output_tokens`, and cache hit rates logged anywhere?)
- **What happens when context grows?** (Is there a truncation or summarization strategy, or will it hit the context limit silently?)

---

### MCP Tool Surface Audit

| Tool Name | File | Description Quality | Error Handling | Notes |
|---|---|---|---|---|
| [tool_name] | `path/to/file` | ✅ Clear / ⚠️ Vague / 🚧 Missing | ✅ Handled / ⚠️ Partial / ❌ None | Any issues |

Then narrative findings:

#### Tool Quality Issues
List tools with missing, vague, or incorrect descriptions. Model reliability degrades when the tool description doesn't match what it actually does.

#### Missing Tools
Based on the domain the app operates in, what tools are conspicuously absent that would increase the AI's utility?

#### Overlapping Tools
Are any tools semantically redundant in a way that could confuse the model's tool selection?

---

### Agent Reliability Gaps

For each reliability gap found:

#### [Gap Title]
- **Location:** `path/to/file:line`
- **Issue:** What's missing or broken.
- **Risk:** What happens in production — runaway loops, silent failures, user-visible errors, data corruption.
- **Fix:** Specific code change or pattern to address it.

Common gaps to check:
- No max_iterations guard on tool-use loops
- LLM API errors not caught (rate limits, overloaded, timeout)
- Streaming errors not surfaced to the client
- Tool call failures silently swallowed instead of reported to the model
- No fallback when model returns unexpected output shape

---

### Observability & Cost Visibility

Rate the current state:
- **Token usage logging:** [None / Partial — logged but not surfaced / Full — per-user usage tracked]
- **Tool call tracing:** [None / Partial / Full]
- **Latency monitoring:** [None / Partial / Full]
- **Error rate tracking:** [None / Partial / Full]
- **Cost attribution per user:** [None / Partial / Full]

**Risk:** Without token and cost tracking per user, a power user or abuse case can generate unbounded LLM cost with no visibility or alerting.

---

### AI Test Coverage

| Test Area | Covered? | Test File | Notes |
|---|---|---|---|
| Tool unit tests (happy path) | ✅ / ❌ | `path/to/test` | |
| Tool error path tests | ✅ / ❌ | | |
| System prompt regression tests | ✅ / ❌ | | |
| MCP server integration tests | ✅ / ❌ | | |
| Agent loop / multi-turn tests | ✅ / ❌ | | |
| LLM mocked in tests | ✅ / ❌ | | |

**Priority test gaps:** What to write first and why, grounded in what's most likely to break.

---

### Modern AI Technique Recommendations

Ranked by impact-to-effort for this specific codebase. Each recommendation must be grounded in a gap found in the scan — no theoretical suggestions.

#### Recommendation #[N] — [Technique Name]
- **What it is:** One sentence — the technique and which API/pattern enables it.
- **Why it applies here:** The specific gap in this codebase this closes.
- **How to implement:** Concrete starting point — which file to change, which API parameter to add, which pattern to adopt.
- **Impact:** [HIGH / MEDIUM / LOW] — quantify if possible (latency reduction, cost reduction, reliability improvement).
- **Effort:** [Small — hours | Medium — 1–3 days | Large — week+]

Techniques to consider where relevant (only include those that apply to this codebase):
- **Prompt caching** — `cache_control: {type: "ephemeral"}` on static system prompt blocks (reduces cost and TTFT on long prompts)
- **Context pre-loading** — injecting relevant domain state into the system prompt or first user turn at session start (reduces back-and-forth before the AI can act)
- **Structured output / tool input validation** — using Pydantic/Zod schemas on tool inputs to catch malformed calls before they hit external APIs
- **Conversation summarization** — compressing older turns into a summary block to manage context window cost without losing continuity
- **Token budgeting** — per-user token limits with soft and hard caps to control cost as the user base scales
- **Agent guardrails** — max_iterations cap, tool call timeout, and graceful degradation when the model loops
- **Streaming error propagation** — ensuring mid-stream tool failures are surfaced to the client rather than silently dropped
- **Model routing** — using a cheaper/faster model for simple lookups and a more capable model for complex reasoning (if the tool mix warrants it)
- **Retrieval-augmented generation (RAG)** — embedding domain data for semantic search when the context window becomes the bottleneck
- **Tool description sharpening** — rewriting vague or overlapping descriptions with precise input/output contracts to improve model tool selection accuracy

---

### Quick Wins (< 1 day each)

List 3–5 high-signal, low-effort AI improvements. Each: one sentence describing the change + the specific file and line to touch.

---

### Summary

- **AI providers in use:** [list]
- **Model(s) pinned:** [Yes — specific IDs | No — floating aliases]
- **MCP tools:** [N tools across M servers/files]
- **Prompt caching:** [Enabled / Not implemented]
- **Token usage tracked:** [Yes / No]
- **Agent reliability guards:** [Present / Missing]
- **AI test coverage:** [N test files covering AI layer | None]
- **Top 3 next bets:**
  1. [One line — what + why]
  2. [One line — what + why]
  3. [One line — what + why]
