Refactor `GlobalJobStarter` to manage a registry of `ProjectConfigSnapshot` per group instead of a string list of paths.
1. Replace `final Map<String, List<String>> _groupScopesById` with `final Map<String, ProjectConfigSnapshot> _groupSnapshotsById = {};`.
2. Add `registerGroupSnapshot(String groupId, ProjectConfigSnapshot snapshot)`, `ProjectConfigSnapshot? getGroupSnapshot(String? groupId)`, and `clearGroupSnapshot(String? groupId)`. Remove the old `...GroupScopes` string list methods.
3. In `markGroupCancelled`, remove the group's snapshot via `_groupSnapshotsById.remove(g)`.
4. Update `runPlanWorkflowAuto` and `watchAndMaybeResume` to use these new snapshot methods instead of scope string lists.
5. In `AiCodeJobManager._run()` (`lib/modules/code_assistant_page/utils/job_manager.dart`), replace `GlobalJobStarter.instance.getGroupScopes` with `GlobalJobStarter.instance.getGroupSnapshot(groupKey)?.activeFolderAbsPaths`.

Update `AiDataSource` and its implementations (`OpenAiDataSource` and `GeminiDataSource`) to use `ProjectConfigSnapshot` for scope resolution.
1. In `AiDataSource`, change the parameter `List<String>? scopeFolderPaths` to `ProjectConfigSnapshot? configSnapshot` in the methods `continueCode`, `planImplementation`, and `reviewImplementation`.
2. Apply these signature changes to `OpenAiDataSource` and `GeminiDataSource`.
3. In both implementations, rewrite `_resolvePromptScopes` to accept a `ProjectConfigSnapshot`. Construct the `_ResolvedPromptScope` list directly from `configSnapshot.folderPolicies`.
4. Throw a `ProjectConfigException` if `configSnapshot` is null or its folder policies are empty (do not fall back to `scopeFolderPath: null` or fetching the core project folders).

Align orchestrators with the new `ProjectConfigSnapshot` group registry and `AiDataSource` signatures.
1. In `WorkflowOrchestrator.runAutoPlanCycle`, call `GlobalJobStarter.instance.registerGroupSnapshot(groupId, snapshot)` instead of `registerGroupScopes`.
2. Pass `configSnapshot: snapshot` to `ds.continueCode` and `ds.reviewImplementation` instead of `scopeFolderPaths`. (Do the same in `AssistantWorkflowService.startPlanWorkflow` for `ds.planImplementation`).
3. In `WorkflowOrchestrator.resumeFromJob`, retrieve the snapshot using `GlobalJobStarter.instance.getGroupSnapshot(lastJob.groupId)` and pass it into the data source calls.
4. Remove local methods like `_resolveWorkflowScopes` in `WorkflowOrchestrator` since scope paths are now encapsulated in the snapshot.