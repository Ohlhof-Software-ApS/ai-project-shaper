## Planned Changes

### 1. Update Git Branching Logic for 'dev'

**Goal:** Ensure the 'dev' branch is always fresh or reused appropriately without creating numbered variants (e.g., `dev_1`, `dev_2`).

**Logic:**
- If the current branch is **not** `dev`:
  - Force delete the existing `dev` branch (`git branch -D dev`).
  - Create a new `dev` branch from the current HEAD.
  - Set `dev` as the integration branch.
- If the current branch **is** `dev`:
  - Keep it as is.
  - Set `dev` as the integration branch.

This fulfills the plan: "instead of adding new numbers to the dev branch name if already present, delete the current one and always start with fresh dev".

**File to modify:** `lib/modules/code_assistant_page/code_assistant_page.dart`

**(Note: The PLAN comment will be removed during this update.)**