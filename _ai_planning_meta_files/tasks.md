Extend host-scope path inspection to block any `read_only` folder target (case-insensitive segment match), while preserving existing root `test/` and `integration_test/` checks. Update guard reason strings and blocked markdown wording to reflect full protected scope.

Integrate guard validation into `PersistableResult.saveToDisk` so every AI-returned file path is inspected before write. Blocked targets must be skipped safely (no overwrite, no crash), with clear diagnostics for blocked path + reason.

Integrate the same guard into `TaskApplicator.apply` for both existing-file append and create-new fallback paths. Blocked targets must not be created/modified and must appear in `TaskApplyReport.failures` with actionable reason text.

Harden manual add-task flow in `JobResultViewer` so single-task writes are guard-validated for all task sources before append/create/pick-write operations. Keep user-facing feedback when a target is blocked.

Adjust workflow apply/reporting usage in `WorkflowOrchestrator` so blocked-task markdown/log output remains consistent with the expanded host guard (including `read_only`), not only test-surface wording.