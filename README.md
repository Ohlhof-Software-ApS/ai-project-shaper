# ai_project_shaper ("Mega Shaper") — Gen 1 AI Coding Harness Archive

> **Historical Archive (`git init`: September 27, 2025 – February 20, 2026 · 405 commits · ~17.5k LOC Flutter/Dart)**
>
> Built months before mainstream agentic coding harnesses stabilized, `ai_project_shaper` was Generation 1 of Ohlhof Software's AI development tooling — and the direct ancestor of `ohlhof_software_ai_core` and `ohlhof_software_gantry`.

---

## What It Built (Autumn 2025 – Early 2026)

In September 2025, standard LLM chat interfaces still required tedious manual copy-pasting across files and had no structured verification loop. `ai_project_shaper` explored end-to-end automated software delivery inside a Flutter desktop workspace:

- **Plan → Implement → Verify → Screenshot Vision-QA → Squash-Merge:** Generates structured plans and acceptance criteria, writes code across project modules, runs local git workflows (`lib/modules/git/*`), captures UI screenshots, rates/reviews visual output via multimodal APIs, and summarizes iterations into clean git commits.
- **Multi-Provider Routing & Image Pipelines:** Supports runtime switching and fallback across OpenAI and Gemini structured APIs (`AiSourceFactory`) plus Black Forest Labs (Flux) image generation/rating flows (`lib/modules/code_assistant_page/data/*`).
- **Workspace & Module Browser (`lib/modules/editor_browser/*`):** Visual tree navigation, per-project configuration, and batch job runner (`GlobalJobStarter`) across local codebases.

---

## Why It's Still Occasionally Used Today

Even though daily autonomous coding has moved on to modern harnesses inside a hardened Linux sandbox, `ai_project_shaper` still earns its keep for **lightweight, direct non-agentic sparring** — situations where you want clean, explicit single-shot API requests and structured comparison without spinning up a full tool-calling coding agent.

---

## What Worked, What Broke & How It Evolved

Building and running 405 commits of Gen 1 taught the exact architectural lessons that shaped Generations 2 and 3:

1. **What worked → extracted into [`ohlhof_software_ai_core`](https://github.com/Ohlhof-Software-ApS/ohlhof_software_ai_core):** The battle-tested wire formats for Claude/Gemini/OpenAI structured output, strict schema dialect handling, and retry/usage accounting were ported directly from Shaper into a clean, dependency-free pure-Dart library (110 tests).
2. **What broke → solved in Gen 2 ([`ohlhof_software_gantry`](https://github.com/Ohlhof-Software-ApS/ohlhof_software_gantry) + [`ohlhof_software_gantry_web`](https://github.com/Ohlhof-Software-ApS/ohlhof_software_gantry_web)):** Embedding prompts, UI state, and execution loops tightly inside one desktop app made multi-repo contracts, baseline-aware test gates, isolated git worktrees, and open-weight model benchmarking hard to reason about. Gen 2 separated everything into JSON-Schema-governed run contracts (`*.run.yaml`), explicit escalations, `CitationValidator`, and a TypeScript/React 19 Command Room.
3. **Gen 3 (Q4 2026 — Hardened Linux Agent Sandbox):** Pragmatically stopped fighting the pace of frontier coding harnesses and instead wrapped state-of-the-art harnesses inside a root-isolated Linux sandbox layer (proxy-isolated API key vaults, fail-closed policy enforcement, deterministic `<30 ms` Playwright Visual UX-QA).

> **Note on Archive Contents:** Root planning artifacts and `_ai_planning_meta_files/` iteration summaries are kept intact as authentic Gen-1 engineering history (scanned to confirm zero credentials or private client secrets).

MIT License · Frank Ole Ohlhof / Ohlhof Software ApS
