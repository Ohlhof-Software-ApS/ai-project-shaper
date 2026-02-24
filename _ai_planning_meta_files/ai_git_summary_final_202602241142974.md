# Git Summary

- Base branch: ai/20260224104435
- Base commit: eaebfc75750120513f17f61962a31f3e5a694de9
- Current branch: ai/20260224113717

## Commits since base
2


## Commit log (oneline)
11927f9 applied task iteration 1
61bfd05 feat(generic-assistant): add Respond-to-result conversation flow (Gemini), persist conversation files, refactor snapshot handling; also persist _raw.json for all jobs and create clickable failed job results

## Changed files (name-status)
M	_ai_planning_meta_files/acceptanceCriteria.md
M	_ai_planning_meta_files/ai_git_summary_final_202602241108117.md
M	_ai_planning_meta_files/applied_tasks_iteration_1.md
M	_ai_planning_meta_files/fileNameToAddTheTaskTo.md
M	_ai_planning_meta_files/result.md
M	_ai_planning_meta_files/tasks.md
M	lib/main.dart
M	lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart
M	lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_exceptions.dart
M	lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart
M	lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/failed_job_result.dart
M	lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart
M	lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart
M	lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart
M	lib/modules/code_assistant_page/ai_assistant/black_forest_impl/black_forest_ds_impl.dart
M	lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart
M	lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_request_payload.dart
M	lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart
M	lib/modules/code_assistant_page/code_assistant_page.dart
M	lib/modules/code_assistant_page/models/conversation.dart
M	lib/modules/code_assistant_page/utils/conversation_manager.dart
M	lib/modules/code_assistant_page/utils/job_manager.dart
M	lib/modules/code_assistant_page/widgets/context_images_selector.dart
A	lib/modules/code_assistant_page/widgets/conversations_selector.dart
M	lib/modules/code_assistant_page/widgets/job_list.dart
M	lib/modules/code_assistant_page/widgets/job_result_viewer.dart

## Diffs per file
### lib/main.dart
```diff
diff --git a/lib/main.dart b/lib/main.dart
index eee2319..7210709 100644
--- a/lib/main.dart
+++ b/lib/main.dart
@@ -26,3 +26,4 @@ class MyApp extends StatelessWidget {
     );
   }
 }
+//TODO Minor: export/import wires - Add imports for ConversationManager and new widget where needed. - Keep constants: use kPlanningMetaDir and currentGlobalEditorRootPath. - Keep provider toggling intact and present an unobtrusive banner for OpenAI lacking the conversation-context feature.
```

### lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart
```diff
diff --git a/lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart b/lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart
index c1251ac..ae42cc8 100644
--- a/lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart
+++ b/lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart
@@ -80,5 +80,4 @@ abstract class AiDataSource {
   Future<CodePlanResult> planQaUpdates(String input, String qaInstructions, {List<ContextImage>? contextImages});
   Future<CodePlanResult> reviewTestImplementation(String input, String acceptanceCriteria, {List<ContextImage>? contextImages});
 }
-//TODO Update the `AiDataSource` interface in `ai_data_source.dart`. Change `genericPrompt` to accept two new optional parameters: `Conversation? conversation` and `String? projectSnapshot`. Update all implementations of `AiDataSource` to match this new signature.
-//TODO Update AiDataSource.genericPrompt signature to include `{Conversation? conversation, String? projectSnapshot}`.
+//TODO P1.4 Move OpenAI snapshot handling into OpenAiDataSource.genericPrompt: - Add optional flag grantProjectAccess; when true, build the same snapshot+tests+assets previously built in the UI using ProjectSnapshotBuilder, and append them to the prompt text (legacy style). Keep behavior identical. - Ignore conversationJson for now (feature unavailable). - Wrap the result with RawWrappedResult (see P2.2).
```

### lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_exceptions.dart
```diff
diff --git a/lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_exceptions.dart b/lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_exceptions.dart
index 77fad5f..5b96026 100644
--- a/lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_exceptions.dart
+++ b/lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_exceptions.dart
@@ -23,4 +23,3 @@ class UnexpectedResponseException extends AiApiException {
   UnexpectedResponseException(int statusCode, String message)
       : super(statusCode, message);
 }
-//TODO Update AiApiException to include a `final String? rawResponse;` field. Update GeminiApiClient and OpenAiDataSource to pass `res.body` to the exception constructor.
```

### lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart
```diff
diff --git a/lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart b/lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart
index fd1764d..2f8df40 100644
--- a/lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart
+++ b/lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart
@@ -139,4 +139,3 @@ class CodeUpdateResult extends PersistableResult {
     return persistedFiles;
   }
 }
-//TODO Update all PersistableResult subclasses (CodeUpdateResult, CodePlanResult, etc.) to accept `String? rawJson` in their constructors and `fromJson` factories, passing it to `super`.
```

### lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/failed_job_result.dart
```diff
diff --git a/lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/failed_job_result.dart b/lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/failed_job_result.dart
index 34c2324..1b30887 100644
--- a/lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/failed_job_result.dart
+++ b/lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/failed_job_result.dart
@@ -1,2 +1,2 @@
 
-//TODO Create FailedJobResult extending PersistableResult that takes `errorText` and `rawJson`. Its `filesToPersist` should return `{'error.md': errorText}`.
+//TODO P2.1 Add class FailedJobResult extends PersistableResult (new file) that returns one file map: {'_raw.json': rawString}; commit message like 'AI request failed'.
```

### lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart
```diff
diff --git a/lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart b/lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart
index 21b6504..8a22fe7 100644
--- a/lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart
+++ b/lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart
@@ -59,5 +59,4 @@ abstract class PersistableResult {
     return outDir.path;
   }
 }
-//TODO Update the `PersistableResult` base class. Add a `final String? rawJson;` property and update the constructor to accept it. Add a concrete method `Map<String, String> getFilesToPersistWithRaw()` that calls the abstract `filesToPersist()`. If `rawJson` is not null, add `'_raw.json': rawJson!` to the map and return it. Update `saveToDisk` in `PersistableResult` to use `getFilesToPersistWithRaw()` instead of `filesToPersist()`. Update all subclass constructors (CodeUpdateResult, CodePlanResult, etc.) and their `fromJson` factories to accept and pass `String? rawJson` to `super`.
-//TODO Add `final String? rawJson;` to PersistableResult. Create `Map<String, String> getFilesToPersistWithRaw()` that includes `_raw.json` if present. Use it in `saveToDisk`.
+//TODO P2.1 Update AiCodeJobManager._run catch block: - Create FailedJobResult from e.toString() (if you have an error body, prefer that); assign to job.result. - Then run the same saving branch as success (status remains JobStatus.error). Finally notifyListeners.
```

### lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart
```diff
diff --git a/lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart b/lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart
index 17b1d61..91876e1 100644
--- a/lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart
+++ b/lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart
@@ -515,3 +515,4 @@ class PersistantFileHelper {
 }
 
 enum _ProjectKind { flutterDart, webReactLike, generic }
+//TODO P2.1 Update JobList.canOpen logic: allow onOpenResults when job.result != null regardless of status so failed jobs with results open in the viewer.
```

### lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart
```diff
diff --git a/lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart b/lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart
index df747ec..5ab156d 100644
--- a/lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart
+++ b/lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart
@@ -35,5 +35,4 @@ class SimpleTextResult extends PersistableResult {
     };
   }
 }
-//TODO Update `SimpleTextResult` to support conversation output paths. Add `String? conversationId` and `String? answerId` properties. In its `filesToPersist()` method, if `conversationId` is provided, return `{ '$kPlanningMetaDir/conversation_$conversationId/answer_${answerId ?? DateTime.now().millisecondsSinceEpoch}.md': content }`. Otherwise, return the default fileName.
-//TODO Update SimpleTextResult to include `String? conversationId` and `String? answerId`. If `conversationId` is present, override `filesToPersist()` to return `_ai_planning_meta_files/conversation_$conversationId/answer_$answerId.md`.
+//TODO Rename default SimpleTextResult output file only when conversationId is provided (keep legacy default otherwise): update SimpleTextResult.fromJson or adjust in DS before returning the result: if conversationId != null set fileName = "$kPlanningMetaDir/conversation_${conversationId}/answer_${conversationId}_${timestamp}.md".
```

### lib/modules/code_assistant_page/ai_assistant/black_forest_impl/black_forest_ds_impl.dart
```diff
diff --git a/lib/modules/code_assistant_page/ai_assistant/black_forest_impl/black_forest_ds_impl.dart b/lib/modules/code_assistant_page/ai_assistant/black_forest_impl/black_forest_ds_impl.dart
index 7d5af2f..2b2f13f 100644
--- a/lib/modules/code_assistant_page/ai_assistant/black_forest_impl/black_forest_ds_impl.dart
+++ b/lib/modules/code_assistant_page/ai_assistant/black_forest_impl/black_forest_ds_impl.dart
@@ -167,4 +167,3 @@ class BlackForestDatasourceImpl extends AiDataSource {
   @override
   Future<CodePlanResult> reviewTestImplementation(String input, String acceptanceCriteria, {List<ContextImage>? contextImages}) => throw UnimplementedError();
 }
-//TODO Update BlackForestDatasourceImpl to match the new `genericPrompt` signature (throwing UnimplementedError).
```

### lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart
```diff
diff --git a/lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart b/lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart
index 388f9c2..29f7865 100644
--- a/lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart
+++ b/lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart
@@ -641,6 +641,4 @@ class GeminiDataSource extends AiDataSource {
         commitMessage: baseResult.commitMessage);
   }
 }
-//TODO Update `GeminiDataSource.genericPrompt` to handle the new parameters. If `conversation` is provided, map its messages into the Gemini `contents` payload list using the appropriate roles ('user' or 'model'). Append the new `prompt` as a 'user' message at the end of the `contents` list. If `projectSnapshot` is provided, add it as a separate text part inside the final user message (before the actual prompt text).
-//TODO Update `GeminiDataSource` to capture raw JSON. In all methods returning a result (e.g., `continueCode`, `genericPrompt`, `planImplementation`), capture the full `resp` map returned by `_client.generateContent`. Encode it back to a string using `jsonEncode(resp)`. Pass this string to the `.fromJson` factories of the respective result classes.
-//TODO Update GeminiDataSource.genericPrompt to map `conversation.messages` to the new `history` parameter, inject `projectSnapshot` as a text part if provided, and pass `jsonEncode(resp)` as `rawJson` to SimpleTextResult.fromJson.
+//TODO P1.4 Update Ask Generic Assistant onPressed in AiCodeAssistantPage: - Provider gating: If Gemini, do NOT append snapshot into the user prompt. Instead: 1) Build snapshot only if _grantProjectAccess is true and pass via projectSnapshot param; if selected conversation exists and already had snapshot once, pass only a short note, not the full snapshot. 2) Build conversationJson from ConversationManager for selected references (limit: 1 for V1 to reduce prompt size) and pass conversationId. - If OpenAI: pass grantProjectAccess flag only; do NOT build snapshot here anymore. - Show banner if provider == OpenAI and any conversation is selected.
```

### lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_request_payload.dart
```diff
diff --git a/lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_request_payload.dart b/lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_request_payload.dart
index e9b8276..16d8f65 100644
--- a/lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_request_payload.dart
+++ b/lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_request_payload.dart
@@ -107,4 +107,3 @@ class GeminiRequestPayload implements BaseRequestPayload {
     return {'text': text};
   }
 }
-//TODO Update GeminiRequestPayload to accept `List<Map<String, dynamic>>? history`. In toJson(), prepend `history` to the `contents` list before adding the current user prompt.
```

### lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart
```diff
diff --git a/lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart b/lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart
index e90a8dc..f1b50ae 100644
--- a/lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart
+++ b/lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart
@@ -542,6 +542,4 @@ class OpenAiDataSource implements AiDataSource {
     }
   }
 }
-//TODO Update `OpenAiDataSource.genericPrompt` to handle the new parameters. If `conversation` is provided (not null), immediately return a `SimpleTextResult` containing a Markdown error message explaining that conversation history is only supported for Gemini and the user should switch providers. If `projectSnapshot` is provided, concatenate it to the end of the `prompt` string (with proper spacing) before creating the payload, effectively moving the snapshot concatenation logic out of the UI.
-//TODO Update `OpenAiDataSource` to capture raw JSON. In `_executePayload`, `rateImage`, `genericPrompt`, and other methods returning a result, capture the full decoded `resp` map. Encode it back to a string using `jsonEncode(resp)`. Pass this raw string into the `fromJson` factories of the respective result classes (e.g., `CodePlanResult.fromJson(jsonOut, rawJson: rawString)`).
-//TODO Update OpenAiDataSource.genericPrompt to return an error SimpleTextResult if `conversation` is provided. If `projectSnapshot` is provided, concatenate it to the prompt. Update all execution methods to capture and pass `rawJson`.
+//TODO P1.5 Before launching the Gemini genericPrompt job when conversationId is provided, call ConversationManager.savePrompt(conversationId, current user prompt) so the prompt is persisted as 000{n}_user.md in the same conversation folder. Ensure atomic increment for indices. Keep commit messages short.
```

### lib/modules/code_assistant_page/code_assistant_page.dart
```diff
diff --git a/lib/modules/code_assistant_page/code_assistant_page.dart b/lib/modules/code_assistant_page/code_assistant_page.dart
index e31acbf..0fb1568 100644
--- a/lib/modules/code_assistant_page/code_assistant_page.dart
+++ b/lib/modules/code_assistant_page/code_assistant_page.dart
@@ -1729,5 +1729,4 @@ class _PlanStatusBanner extends StatelessWidget {
     }
   }
 }
-//TODO Update `AiCodeAssistantPage` UI and logic. Add a `Conversation? _activeConversation` state variable. Add a small UI widget near the `ContextImagesSelector` that displays the active conversation ID and message count, along with an 'X' icon button to clear it. In the 'Ask Generic Assistant' button onPressed: - Stop prepending the snapshot to the prompt string. - Instead, generate the snapshot if `_grantProjectAccess` is true AND `_activeConversation?.hasProvidedProjectSnapshot` is not true. - If `_activeConversation` is null, create a new `Conversation` with a generated ID. - Pass `conversation: _activeConversation` and `projectSnapshot: snapshot` to the generator. - On success, add the prompt and answer to the conversation, update `hasProvidedProjectSnapshot` if a snapshot was sent, and save it via `ConversationManager`.
-//TODO Add `_activeConversation` to AiCodeAssistantPage state. Render a dismissible badge near ContextImagesSelector showing ID and message count. Update Ask Generic Assistant to conditionally create/update the conversation and fetch snapshots.
+//TODO P1.4 Update GeminiDataSource.genericPrompt to: - Prepend extra parts to payload: if conversationJson != null add a text part header like: "Previous conversation as JSON (chronological):\n{...}"; if projectSnapshot != null add a separate text part header like "Project snapshot:" followed by the snapshot. - Set the returned SimpleTextResult.fileName to "$kPlanningMetaDir/conversation_${conversationId ?? 'ad-hoc'}/answer_${conversationId ?? 'ad-hoc'}_${timestamp}.md" when a conversationId is provided. - Wrap the result with RawWrappedResult (see P2.2).
```

### lib/modules/code_assistant_page/models/conversation.dart
```diff
diff --git a/lib/modules/code_assistant_page/models/conversation.dart b/lib/modules/code_assistant_page/models/conversation.dart
index ce57ff3..193e45a 100644
--- a/lib/modules/code_assistant_page/models/conversation.dart
+++ b/lib/modules/code_assistant_page/models/conversation.dart
@@ -1,3 +1,2 @@
 
-//TODO Create a new file `conversation.dart` with two models: `ConversationMessage` and `Conversation`. `ConversationMessage` should have properties: `DateTime timestamp`, `String role` (either 'user' or 'model'), and `String text`. `Conversation` should have properties: `String id`, `List<ConversationMessage> messages`, and `bool hasProvidedProjectSnapshot`. Implement `toJson()` and `fromJson()` for both classes.
-//TODO Create ConversationMessage (timestamp, role, text) and Conversation (id, messages, hasProvidedProjectSnapshot) models with toJson and fromJson.
+//TODO P1.1 Create a Conversation domain model: define ConversationTurn {DateTime ts, String role, String text, String? modelLabel}, and Conversation {String id, List<ConversationTurn> turns, bool projectSnapshotIncludedOnce}. Provide toJson/fromJson helpers and a method to produce a JSON array string sorted chronologically with labels exactly as required: roles 'user prompt' and 'ai {model_label} answer'.
```

### lib/modules/code_assistant_page/utils/conversation_manager.dart
```diff
diff --git a/lib/modules/code_assistant_page/utils/conversation_manager.dart b/lib/modules/code_assistant_page/utils/conversation_manager.dart
index 9d53c10..0b499ce 100644
--- a/lib/modules/code_assistant_page/utils/conversation_manager.dart
+++ b/lib/modules/code_assistant_page/utils/conversation_manager.dart
@@ -1,3 +1,2 @@
 
-//TODO Create a new file `conversation_manager.dart` with a `ConversationManager` class. Implement methods to save and load `Conversation` objects to/from the disk. The storage path must be `{currentGlobalEditorRootPath}/$kPlanningMetaDir/conversation_{conversation.id}/conversation.json`. Ensure directories are created if they do not exist.
-//TODO Implement ConversationManager with save(Conversation) and load(String id) methods targeting `{currentGlobalEditorRootPath}/_ai_planning_meta_files/conversation_{id}/conversation.json`.
+//TODO P1.1 Implement ConversationManager (singleton ChangeNotifier): - Keep selected conversation references for next Ask Generic Assistant. - API: addOrLoad(String conversationId?), addFromJob(GenerationJob job, SimpleTextResult result) -> create id if missing, append user+ai turns and persist. - Persist: write files in _ai_planning_meta_files/conversation_{id}/ using 4-digit incremental indices (0001_user.md, 0002_ai.md …) and metadata.json with counts and projectSnapshotIncludedOnce. - Utilities: nextIndex(), savePrompt(), markSnapshotIncludedOnce(), removeSelected(String id), selectedSummaries().
```

### lib/modules/code_assistant_page/utils/job_manager.dart
```diff
diff --git a/lib/modules/code_assistant_page/utils/job_manager.dart b/lib/modules/code_assistant_page/utils/job_manager.dart
index bc2cd0c..708271e 100644
--- a/lib/modules/code_assistant_page/utils/job_manager.dart
+++ b/lib/modules/code_assistant_page/utils/job_manager.dart
@@ -206,4 +206,4 @@ class AiCodeJobManager extends ChangeNotifier {
     notifyListeners();
   }
 }
-//TODO Update AiCodeJobManager._run catch block: If the caught error is AiApiException and `rawResponse` is not null, assign a new FailedJobResult to `job.result` and call `saveToDisk`, while keeping `job.status = JobStatus.error`.
+//TODO P2.2 Add a RawWrappedResult wrapper around PersistableResult in persistable_result.dart (or a small new file) that: - Accepts inner: PersistableResult and rawJson: String. - filesToPersist() returns {...inner.filesToPersist(), '_raw.json': rawJson}. - saveToDisk delegates to super (works unchanged).
```

### lib/modules/code_assistant_page/widgets/context_images_selector.dart
```diff
diff --git a/lib/modules/code_assistant_page/widgets/context_images_selector.dart b/lib/modules/code_assistant_page/widgets/context_images_selector.dart
index ea5f2a6..be1ef45 100644
--- a/lib/modules/code_assistant_page/widgets/context_images_selector.dart
+++ b/lib/modules/code_assistant_page/widgets/context_images_selector.dart
@@ -203,3 +203,4 @@ class _ContextImageTileState extends State<_ContextImageTile> {
     );
   }
 }
+//TODO P1.2 Add a ConversationsSelector widget (new file) and integrate it in AiCodeAssistantPage under ContextImagesSelector. It should: - Render chips/cards per selected conversation: [ID short] • [prompts N] • [answers M] and a close icon to remove. - Show an unavailable banner when AiSourceFactory.effectiveProvider() == AiProvider.openai (disable adding new refs but keep removal).
```

### lib/modules/code_assistant_page/widgets/conversations_selector.dart
```diff
diff --git a/lib/modules/code_assistant_page/widgets/conversations_selector.dart b/lib/modules/code_assistant_page/widgets/conversations_selector.dart
new file mode 100644
index 0000000..1155fb0
--- /dev/null
+++ b/lib/modules/code_assistant_page/widgets/conversations_selector.dart
@@ -0,0 +1,2 @@
+
+//TODO P1.3 Add a “Respond” button in JobResultViewer toolbar shown when job.type == JobType.generic and job.result is SimpleTextResult. On click: - ConversationManager.instance.addFromJob(currentJob, result) - Pop a SnackBar, and (optionally) auto-navigate back to the main page or just stay.
```

### lib/modules/code_assistant_page/widgets/job_list.dart
```diff
diff --git a/lib/modules/code_assistant_page/widgets/job_list.dart b/lib/modules/code_assistant_page/widgets/job_list.dart
index 6607bb4..f00730a 100644
--- a/lib/modules/code_assistant_page/widgets/job_list.dart
+++ b/lib/modules/code_assistant_page/widgets/job_list.dart
@@ -94,4 +94,4 @@ class JobList extends StatelessWidget {
     );
   }
 }
-//TODO Update JobList to allow `canOpen` to be true if `job.status == JobStatus.error && job.result != null`. Make sure tapping opens JobResultViewer.
+//TODO P2.2 Use RawWrappedResult in GeminiDataSource and OpenAiDataSource after HTTP calls: - Keep the raw Map<String,dynamic> response from their client methods, encode jsonEncode(resp) and wrap the parsed domain result in RawWrappedResult before returning.
```

### lib/modules/code_assistant_page/widgets/job_result_viewer.dart
```diff
diff --git a/lib/modules/code_assistant_page/widgets/job_result_viewer.dart b/lib/modules/code_assistant_page/widgets/job_result_viewer.dart
index f55c6a5..27bbcbb 100644
--- a/lib/modules/code_assistant_page/widgets/job_result_viewer.dart
+++ b/lib/modules/code_assistant_page/widgets/job_result_viewer.dart
@@ -1451,5 +1451,4 @@ class _NotFoundResult {
 }
 
 enum _NotFoundAction { createNew, pickExisting }
-//TODO Update `JobResultViewer` to allow responding to results. Update the `open()` method and constructor to accept an optional callback `void Function(String conversationId)? onRespondToConversation`. In `_buildViewer`, if the current file is Markdown and the job result is a `SimpleTextResult` that has a `conversationId`, render an `ElevatedButton.icon` with the label 'Respond to this result' at the top or bottom of the view. When clicked, invoke the callback with the `conversationId` and close the viewer using `Navigator.of(context).pop()`. In `AiCodeAssistantPage`, pass this callback to `JobResultViewer.open`. The callback should load the conversation using `ConversationManager` and set it as `_activeConversation`.
-//TODO Update JobResultViewer: Accept an `onRespondToConversation(String)` callback. If viewing a SimpleTextResult with a `conversationId`, render a 'Respond to this result' button that invokes the callback and pops the dialog.
+//TODO P1.4 Extend AiDataSource.genericPrompt signature with optional params: {String? conversationJson, String? projectSnapshot, String? conversationId, bool grantProjectAccess = false}. Update interface and all implementations accordingly (default no-op). - Update AiSourceFactory usage remains the same; call sites compile since params are optional.
```
