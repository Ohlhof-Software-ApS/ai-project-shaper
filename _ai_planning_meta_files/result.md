## Review Report – Acceptance Criteria Verification

Scope reviewed: all `.dart` files under `lib/` in the provided snapshot.

### Criterion-by-criterion verdicts

1. **EditorFilePickerModalPage.show + constructor expose optional restriction params with legacy defaults**  
   ✅ **Met**  
   **Evidence:** `lib/modules/editor_browser/presentation/pages/editor_file_picker_modal_page.dart`  
   - Constructor has `maxSelectableFiles`, `onlyFromAllowedFileExtensions = false`, `allowedFileExtensions`.  
   - `show(...)` exposes same params with default values preserving legacy behavior.

2. **show(...) throws if extension-restricted mode is enabled with empty allowed list**  
   ✅ **Met**  
   **Evidence:** same file, `EditorFilePickerModalPage.show(...)`  
   - Explicit throw when `onlyFromAllowedFileExtensions && normalizedAllowed.isEmpty`.

3. **Picker UI enforces extension filtering + single-file semantics (`maxSelectableFiles == 1`)**  
   ✅ **Met**  
   **Evidence:** same file  
   - File checkbox disabled when extension is disallowed (`onChanged: null`).  
   - `_onFileSelectionRequested` returns early for disallowed files.  
   - In single-file mode, selecting a file uses `_bloc.setSelectedFilePaths({filePath})` (deterministic replacement).  
   - Directory bulk-select is disabled in single mode (`onChanged: null`) and guarded in handler (`if (_isSingleFileMode) return`).

4. **EditorBrowserBloc has direct selection replacement API**  
   ✅ **Met**  
   **Evidence:** `lib/modules/editor_browser/presentation/bloc/editor_browser_bloc.dart`  
   - Added `setSelectedFilePaths(Set<String> filePaths)` for atomic replacement.

5. **EditorFilePickerButton forwards new picker options with old defaults preserved**  
   ✅ **Met**  
   **Evidence:** `lib/modules/editor_browser/presentation/widgets/editor_file_picker_button.dart`  
   - New optional fields added and forwarded to `EditorFilePickerModalPage.show(...)`.  
   - Defaults maintain prior behavior when unset.

6. **AiCodeAssistantPage Save Plan builds single-line `//PLAN ...`, opens restricted picker, prepends comment**  
   ✅ **Met**  
   **Evidence:** `lib/modules/code_assistant_page/code_assistant_page.dart`, `_savePlan()`  
   - Collapses whitespace/newlines: `replaceAll(RegExp(r'\s+'), ' ').trim()`.  
   - Uses restricted picker with `maxSelectableFiles: 1`, extension filtering enabled.  
   - Prepends PLAN comment to file content before write.

7. **Save Plan handles picker/config errors with red snackbar; re-validates extension before write**  
   ✅ **Met**  
   **Evidence:** same file, `_savePlan()` + `_showErrorSnackBar(...)`  
   - Config load and picker opening both wrapped in `try/catch` with red snackbar + early return.  
   - Extension is re-validated after selection; mismatch aborts with red snackbar.

8. **After Save Plan write: reopen file, count exact inserted comment occurrences, show snackbar with count**  
   ✅ **Met**  
   **Evidence:** same file, `_savePlan()`  
   - Re-reads written file and counts with `RegExp(RegExp.escape(singleLinePlanComment)).allMatches(...)`.  
   - Snackbar message includes wording `contains $occurrences ...`.

9. **Second plan-start entry point (comments mode) scans project via PlanDetector and fails with snackbar if none**  
   ✅ **Met**  
   **Evidence:** same file, `_planFromComments()` + `_projectContainsPlanComments(...)`  
   - Uses `PlanDetector.isPlanLine(line)` while scanning files.  
   - Shows error snackbar when no PLAN comments found.

10. **Both plan-start buttons share kickoff abstraction; comments mode uses empty prompt and operation-style branch naming**  
   ✅ **Met**  
   **Evidence:** same file  
   - `_planFromPrompt()` and `_planFromComments()` both call `_startPlanWorkflow(...)`.  
   - Comments mode passes `planDataSourceInput: ''` and `branchIntent: 'plan-impl-from-code'`.

11. **UI layout: Ask Generic Assistant half-row + three smaller actions in remaining half**  
   ✅ **Met**  
   **Evidence:** same file, main action row in `build(...)`  
   - Left `Expanded` hosts “Ask Generic Assistant”.  
   - Right `Expanded` hosts 3 compact buttons: Plan Prompt / Plan Comments / Save Plan.

12. **plan_host_scope_guard switched to config-derived scope policy (core folder + allowed extensions)**  
   ✅ **Met**  
   **Evidence:** `lib/modules/editor_browser/data/utils/plan_host_scope_guard.dart`  
   - Policy resolution from project config/provider.  
   - Decisions block outside-core targets and disallowed extensions.

13. **Guard reasons/report text reflect new scoped policy and remove obsolete wording**  
   ✅ **Met**  
   **Evidence:** same file  
   - `blockedAsMarkdown(...)` and decision reasons consistently describe core-folder/allowed-extension constraints.  
   - No obsolete “protect test surfaces” language present.

14. **WorkflowOrchestrator uses guard in auto-loop and resume; only allowed items passed to TaskApplicator**  
   ✅ **Met**  
   **Evidence:** `lib/modules/code_assistant_page/utils/workflow_orchestrator.dart`  
   - Auto-loop: guarded filtering before apply; passes `guarded.allowedTasks` / `guarded.allowedFileNames`.  
   - Resume flow: same guard usage before apply and allowed-only forwarding.

15. **JobResultViewer guard checks in bulk apply + single-task add (including create-new and final resolved path checks) before TODO write for plan tasks**  
   ✅ **Met**  
   **Evidence:** `lib/modules/code_assistant_page/widgets/job_result_viewer.dart`  
   - Bulk flow `_onApplyAllTasks()` filters via `PlanHostScopeGuard.filterPlanTasks(...)` before `TaskApplicator.apply`.  
   - Single-task flow `_handleAddTask(...)` runs initial guard check, create-new path guard check, and final resolved-path guard check before `_appendTodoToFile(...)` for plan-sourced tasks.

---

## Impossible-to-verify criteria

None. All listed acceptance criteria were verifiable in the provided `lib/**/*.dart` snapshot.

---

## Overall verdict

✅ **All acceptance criteria are met.**