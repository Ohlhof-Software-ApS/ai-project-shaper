# ai_project_shaper ("Mega Shaper") — Gen 1 AI Coding Harness (`v1` + `v2`)

> **Historical Archive (`git init`: September 27, 2025 – October 7, 2026 · 666 commits · ~47k LOC Flutter/Dart · 16 test files)**
>
> Built months before mainstream agentic coding harnesses stabilized, `ai_project_shaper` was Generation 1 of Ohlhof Software's AI development tooling — evolving across a full year (from v1 single-project loops to the `lib/v2/` multi-project `MicroPlanService` + Lyceum/Claude stage router) right up to October 7, 2026, the exact day before **`ohlhof_software_ai_core`** and **`ohlhof_software_gantry`** spun out on October 8, 2026.

---

## What It Built (Sept 2025 – Oct 2026)

In September 2025, standard LLM chat interfaces required manual copy-pasting across files and had no structured verification loop. Over 12 months and 666 commits, `ai_project_shaper` grew through two internal milestones inside a Flutter desktop workspace:

- **`v1` (Sept 2025 – Summer 2026) — End-to-End Plan → Code → Vision-QA → Git:** Generates structured plans and acceptance criteria, applies scoped edits across project modules (`.ai_shaper.json` / `.example.ai_shaper.txt` multi-repo read-only `@project` vs. opt-in `@rw:project` scopes), runs local git workflows (`lib/modules/git/*`), captures rendered UI screenshots, rates visual output via multimodal APIs, and supports OpenAI, Gemini, Claude, and Black Forest Labs (Flux) pipelines.
- **`v2` (`lib/v2/`, ~19k LOC · Sept – Oct 2026) — Unattended Micro-Plans, Blockers & Open-Weight Routing:** Introduced `MicroPlanService` (`craft → checkpoint → plan → WP loop → review`), `StageRouter`, OpenAI-compatible provider support (**Lyceum** EU open-weight models), `BlockerRunner` / dependency reconciler, workspace recipes, and a 16-file unit test suite (`test/v2/*`).

---

## Why It's Still Occasionally Used Today

Even though daily autonomous coding has moved on to modern harnesses inside a hardened Linux sandbox, `ai_project_shaper` still earns its keep for **lightweight, direct non-agentic sparring** — situations where you want clean, explicit single-shot API requests and structured comparison without spinning up a full tool-calling coding agent.

---

## What Worked, What Broke & How It Evolved

Running 666 commits across real projects produced the exact architectural lessons behind Generations 2 and 3:

1. **What worked → extracted into [`ohlhof_software_ai_core`](https://github.com/Ohlhof-Software-ApS/ohlhof_software_ai_core) (`2026-10-08`):** The battle-tested wire formats for Claude/Gemini/OpenAI/Lyceum structured output, strict schema dialect handling, and retry/usage accounting were ported directly from Shaper into a clean, dependency-free pure-Dart library (123 passing tests).
2. **What broke → solved in Gen 2 ([`ohlhof_software_gantry`](https://github.com/Ohlhof-Software-ApS/ohlhof_software_gantry) + [`ohlhof_software_gantry_web`](https://github.com/Ohlhof-Software-ApS/ohlhof_software_gantry_web)):** Embedding prompts, desktop UI state, and execution loops inside a single Flutter app made multi-repo contracts, baseline-aware test gates, isolated git worktrees, and reproducible open-weight benchmarks hard to govern. Gen 2 cleanly separated JSON-Schema run contracts (`*.run.yaml`), explicit escalations, `CitationValidator`, and a TypeScript/React 19 Command Room.
3. **Gen 3 (Q4 2026 — Hardened Linux Agent Sandbox):** Pragmatically stopped fighting the pace of frontier coding harnesses and instead wrapped interchangeable SOTA harnesses inside a root-isolated Linux sandbox layer (proxy-isolated API key vaults, fail-closed policy enforcement, deterministic `<30 ms` Playwright Visual UX-QA in [`visual-ux-qa-tool`](https://github.com/Ohlhof-Software-ApS/visual-ux-qa-tool)).

MIT License · Frank Ole Ohlhof / Ohlhof Software ApS
