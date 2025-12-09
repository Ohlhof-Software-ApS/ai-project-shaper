Overall assessment
I reviewed the provided codebase with a focus on the provider selection (Gemini vs OpenAI) and how it propagates through all generic AI calls, as well as ensuring BlackForest image flows stay untouched. The implementation largely meets the acceptance criteria with one small gap in the UX regarding selection of an unavailable provider (the menu items are disabled so the SnackBar warning is never shown).

Detailed review by acceptance criterion
1) Provider dropdown in AiCodeAssistantPage AppBar, compact, shows active provider
- Implemented in lib/modules/code_assistant_page/code_assistant_page.dart.
- In the AppBar actions, a ValueListenableBuilder<AiProvider> listens to AiSourceFactory.providerNotifier and renders a PopupMenuButton with a compact icon+label child (Gemini/OpenAI) and a small icon.
- The currently active provider is shown using AiSourceFactory.providerLabel(provider) and an icon per provider. Layout is compact and desktop-friendly.
- Status: Fully met.

2) Default provider selection on app start (Gemini preferred), fallback rules, and behavior when keys are missing
- Implemented in lib/modules/code_assistant_page/ai_assistant/ai_source_factory.dart.
- AiSourceFactory._computeEffective() logic:
  - If user has no preference, prefer Gemini if its key is available, else OpenAI if available, else default to Gemini when neither key exists.
  - providerNotifier is initialized with _computeEffective() ensuring the initial selection.
- When both keys exist, default is Gemini. When only one exists, that provider is selected. When none exists, UI shows Gemini.
- Attempts to select another unavailable provider: current UI disables unavailable menu items (enabled: AiSourceFactory.isAvailable(p)), and onSelected shows a SnackBar when a selection is made. Because disabled items cannot be selected, the SnackBar condition is only reached when selection is enabled.
- Acceptance states a SnackBar should warn when the user selects an unavailable provider. The current implementation prevents the selection by disabling the item, so in practice the SnackBar never shows in the “both unavailable” or “one missing” scenarios.
- Status: Partially met (logic and defaults correct; SnackBar not shown because selection is disabled). See task below to enable selection but block applying and warn with a SnackBar.

3) Switching the dropdown updates a global selection in AiSourceFactory and all generic AI calls honor it without restart
- All relevant generators in AiCodeAssistantPage use AiSourceFactory.preferred() at call time:
  - _uiGenerator, _functionalityGenerator, _refactoringGenerator, _updateCodeGenerator, _allInOneCodeGenerator, _allInOneGameCodeGenerator, _allInOneWebCodeGenerator, _codeEvaluationGenerator, _rateImageGenerator all call AiSourceFactory.preferred().
- Plan / review/update flows also use preferred at call time:
  - Plan button flow (inside EditorFilePickerButton -> overrideGenerator) uses AiSourceFactory.preferred().
  - In JobResultViewer, _onRunUpdateFromTodos and _onRunReview use AiSourceFactory.preferred().
  - GlobalJobStarter.runPlanWorkflowAuto and watchAndMaybeResume both construct the WorkflowOrchestrator with AiSourceFactory.preferred() so new jobs use the current selection.
- Status: Fully met.

4) Continue Implementation update flow (EditorFilePickerButton -> JobType.update) is not hardcoded to Gemini
- In AiCodeAssistantPage, widget.onGenerateUpdatedCode is wired to static _updateCodeGenerator, which uses AiSourceFactory.preferred().
- The EditorFilePickerButton path starting a JobType.update now routes to the preferred provider.
- Status: Fully met.

5) BlackForestDatasourceImpl usages (createImage, createImageFromImage, updateImage, finetune) are unaffected
- Explicit uses remain:
  - _createImageGenerator in AiCodeAssistantPage uses BlackForestDatasourceImpl().
  - GlobalJobStarter.startImageFinetuneJob uses BlackForestDatasourceImpl for both create-from-image and update flows.
- No changes route these through AiSourceFactory; they continue to call BlackForest endpoints irrespective of selection.
- Status: Fully met.

6) Selecting an unavailable provider does not apply; SnackBar warning; previous valid selection remains
- The onSelected handler in AiCodeAssistantPage checks AiSourceFactory.isAvailable(choice), and if false shows a SnackBar and returns without calling setPreferredProvider.
- However, due to PopupMenuItem(enabled: false) for unavailable providers, onSelected is never invoked for those items, resulting in no SnackBar. The UI silently prevents selection but does not warn.
- Status: Partially met (prevented but no SnackBar). See task below to allow selection attempts and show the SnackBar while refusing to switch.

7) No compile errors; other features continue to function
- The new AiSourceFactory includes providerLabel and clear documentation of fallback logic; it compiles cleanly.
- Existing modules (project picker, job management, cleanup menu, assets viewer, plan workflow) are unaffected in code paths and keep working with the updated provider routing.
- Status: Appears met.

8) No persistence of selection; initial default recomputed on reload
- AiSourceFactory stores preference in-memory via a static variable and a ValueNotifier; no persistence used.
- On app reload, providerNotifier initializes with _computeEffective() again, satisfying the requirement.
- Status: Fully met.

Summary
- All core routing and defaulting requirements are implemented correctly.
- The only gap is the SnackBar behavior for unavailable providers due to disabled PopupMenu items. Enabling selection for those items and using the existing onSelected guard will meet the criterion exactly.

Suggested minimal change
- In AiCodeAssistantPage AppBar provider menu, remove the enabled: AiSourceFactory.isAvailable(p) flag from PopupMenuItem so users can attempt to select an unavailable provider. Keep the lock icon as a visual cue. The onSelected guard already shows a SnackBar and refuses to apply the selection.

