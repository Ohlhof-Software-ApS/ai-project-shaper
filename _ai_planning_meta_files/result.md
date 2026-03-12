## Implementation Plan: Scoped Override Configs + Scope-Aware Editing System

### Scope consolidation and mapping
I merged the full PLAN prompt into one coherent change set and split it into implementation workstreams. There were no additional `//PLAN` comments in the provided files that extend this scope.

Mapped request areas:
1. **Hierarchical override configs** (`.ai_shaper_override.json`) with property-level booleans and upward resolution.
2. **Strict override semantics** (partial overrides, root-level override ignored, non-overridable root fields).
3. **Config editor upgrade** to be scope-aware, source-transparent, and multi-source editable.
4. **Scope-aware runtime behavior** across assistant flows (generic, plan, review, save-plan, plan-comment scanning, snapshotting, guarding).
5. **Consistency fixes** for leftover root-only file-context logic.

---

## Target end state
After implementation:
- Root `.ai_shaper.json` remains the mandatory base config.
- Optional `.ai_shaper_override.json` files can exist in folders below project root.
- Overrides are resolved per property from selected scope upward.
- Root-level override file (at project root) is explicitly ignored.
- Only `additionalAiInstructions` and `allowedFileExtensions` are overridable.
- `projectName`, `projectKind`, `coreProjectFolderName` always come from root config.
- Config editor can:
  - show applied merged values and source file per property,
  - switch editing source (root and contributing overrides),
  - default to found override source when present,
  - always allow editing root config,
  - persist valid full override JSON schema (all bools + values, no nulls).
- Scope-sensitive runtime paths use effective scoped config where relevant (especially allowed extensions and plan/comment scanning).

---

## Workstream breakdown

### A) Config model + resolver core
Add override config model and resolved-config model in `project_config.dart`, including hierarchy traversal and source metadata.

### B) Provider API and scope state
Make `ProjectConfigProvider` scope-aware (optional scope arg), including additional instruction resolution and extension checks.

### C) Config editor UI/behavior
Upgrade editor for scope context, merged preview, source selection, and per-source save behavior.

### D) Scope propagation from page flows
Update `AiCodeAssistantPage` so each flow passes the correct scope and uses scoped config resolution.

### E) Snapshot + guard + orchestration alignment
Ensure project snapshots, plan task scope guard, and orchestration loops use scope-aware config consistently.

### F) AI payload scope alignment
Ensure plan/review payload constraints use scoped effective core folder + scoped allowed extensions.

---

## Open questions
No blocking open questions remain from the provided discussion; implementation can proceed directly with the clarified decisions.
