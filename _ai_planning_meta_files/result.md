### Implementation Plan: Robust QA Driver with Metadata Tunneling

I will refactor the QA Workflow Orchestrator to solve the crash issue caused by passing arguments map in `integration_test` on certain platforms. Instead of relying on the native `args` parameter, we will tunnel metadata (like review instructions) through the screenshot name using a JSON suffix and a delimiter.

**Key Changes:**

1.  **Refactor Test Driver Generation:** Update `_generateDriverContent` in `QaWorkflowOrchestrator` to inject new driver logic. This logic will detect the `___META___` delimiter in the screenshot name, split it to recover the clean filename, and decode the JSON suffix back into the arguments map.
2.  **Generate Visual Helper:** Introduce a new helper generator `_generateVisualCheckContent`. This produces a Dart class `VisualCheck` to be used within the target project's integration tests. It handles the encoding of the metadata into the screenshot name before calling `binding.takeScreenshot`.
3.  **Update Orchestration Step:** Modify `_ensureTestDriverExists` (renamed conceptually to `_ensureQaInfrastructure` logic) to deploy *both* the new driver (`test_driver/ai_shaper_driver.dart`) and the helper (`integration_test/helper/visual_check.dart`) using a `CodeUpdateResult`.