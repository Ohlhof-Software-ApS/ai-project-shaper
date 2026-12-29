# ai_project_shaper — Gen 1 ("Mega Shaper") & Gen 1.5 ("Micro Shaper")

> **Historical Archive (`git init`: September 27, 2025 – October 7, 2026 · 666 commits · ~47k LOC Flutter/Dart · 16 test files)**
>
> Built months before mainstream agentic coding harnesses stabilized, this repository holds **both** Generation 1 (**Mega Shaper**, the daily production workhorse) and Generation 1.5 (**Micro Shaper** in `lib/v2/`, an experimental unattended multi-project engine that served as the direct Dart blueprint for `ohlhof_software_ai_core` and `ohlhof_software_gantry`).

---

## Gen 1 — Mega Shaper (Sept 2025 – Autumn 2026 · Daily Workhorse)

In September 2025, standard LLM chat interfaces required manual copy-pasting across files and had no visual verification loop. Mega Shaper solved everyday development inside a Flutter desktop workspace:

- **Plan → Implement → Screenshot Vision-QA → Git:** Generates structured work plans and acceptance criteria, applies scoped edits across multi-project configs (`.ai_shaper.json` / `.example.ai_shaper.txt` supporting read-only `@project` and opt-in `@rw:project` scopes), runs local git workflows (`lib/modules/git/*`), captures UI screenshots for vision rating, and routes across OpenAI, Gemini, Claude, and Black Forest Labs (Flux).
- **Still occasionally used today:** Whenever a task needs clean, explicit, non-agentic API sparring requests without spinning up a full tool-calling coding harness, Mega Shaper remains fast and predictable.

---

## Gen 1.5 — Micro Shaper (`lib/v2/`, ~19k LOC · Sept 12 – Oct 7, 2026 · Bridge Experiment)

In mid-September 2026, **Micro Shaper** (`lib/v2/`, 14 commits, 16 test files) tested an ambitious leap: **building entire multi-project systems unattended in a single run** using cheap Flash/open-weight models.

- **What it actually pulled off in experiments:** Combining deterministic `ProjectRecipe` scaffolds (`lib/v2/workspace/project_recipes.dart`), `MicroPlanService` (`craft → checkpoint → plan → WP loop → review`), `StageRouter`, `OpenAiCompatibleDataSource` (**Lyceum** added Sept 14, 2026), and `BlockerRunner`, Micro Shaper generated complete working PoCs — **a Flutter app, a web backoffice, and a shared API in one go** — for just a few EUR/DKK in Flash-model token cost.
- **Why it stayed an experiment (honest postmortem):**
  1. **UI & state complexity:** Wiring a 1,000+ LOC unattended multi-stage orchestrator (`MicroPlanService`) directly into v1's Flutter desktop stores and 9 modal/sheet views made runs hard to inspect and govern.
  2. **Alibi-like gates:** `VerifyCommandRunner` only checked raw `/bin/sh -c` exit codes and a 120-line output tail (no process-tree cleanup, no baseline red-vs-green separation, no citation verification on reviews). Because real production safety wasn't trustworthy enough yet, daily client work stayed on Mega Shaper.
- **Why Gen 1.5 was pivotal anyway:** Almost every core abstraction of **Gantry v1.0** (work-package contracts, stage routing, EU open-weight Lyceum provider, blocker/escalation pauses, workspace recipes) was already proven in Dart inside `lib/v2/`. That is both why **`ohlhof_software_ai_core`** and **`ohlhof_software_gantry`** materialized the very next day (**October 8, 2026**) — and **why Gantry was written in Dart** rather than starting from scratch.

---

## From Gen 1 & 1.5 → Gen 2 & Gen 3

1. **Extracted Core → [`ohlhof_software_ai_core`](https://github.com/Ohlhof-Software-ApS/ohlhof_software_ai_core):** Ported proven provider wire formats (Claude, Gemini, OpenAI, Lyceum), strict schema dialects, `ScopedPathGuard`, `ShellRunner` (`killProcessTree`), and O(n) KMP `StreamWatchdog` into a dependency-free pure-Dart library (123 passing tests).
2. **Real Production Gates → Gen 2 ([`ohlhof_software_gantry`](https://github.com/Ohlhof-Software-ApS/ohlhof_software_gantry) + [`ohlhof_software_gantry_web`](https://github.com/Ohlhof-Software-ApS/ohlhof_software_gantry_web)):** Replaced desktop UI coupling and basic shell checks with JSON-Schema run contracts (`*.run.yaml`), baseline-aware gates, `CitationValidator`, `StopRules`, `RoomRedactor`, and a React 19 / TypeScript Command Room (887 Dart + 285 Vitest tests).
3. **System-Layer Orchestration → Gen 3 (Hardened Linux Sandbox & [`visual-ux-qa-tool`](https://github.com/Ohlhof-Software-ApS/visual-ux-qa-tool)):** Wrapped interchangeable SOTA coding harnesses inside a root-isolated Linux sandbox with zero raw credentials exposed to agent processes and deterministic `<30 ms` Playwright UX-QA gates.

MIT License · Frank Ole Ohlhof / Ohlhof Software ApS
