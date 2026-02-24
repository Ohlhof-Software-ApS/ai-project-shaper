# Applied tasks report

- Applied tasks: 16
- Created files: 1
  - lib/modules/code_assistant_page/widgets/conversations_selector.dart

## Details by file
- lib/modules/code_assistant_page/models/conversation.dart
  - P1.1 Create a Conversation domain model: define ConversationTurn {DateTime ts, String role, String text, String? modelLabel}, and Conversation {String id, List<ConversationTurn> turns, bool projectSnapshotIncludedOnce}. Provide toJson/fromJson helpers and a method to produce a JSON array string sorted chronologically with labels exactly as required: roles 'user prompt' and 'ai {model_label} answer'.
- lib/modules/code_assistant_page/utils/conversation_manager.dart
  - P1.1 Implement ConversationManager (singleton ChangeNotifier): - Keep selected conversation references for next Ask Generic Assistant. - API: addOrLoad(String conversationId?), addFromJob(GenerationJob job, SimpleTextResult result) -> create id if missing, append user+ai turns and persist. - Persist: write files in _ai_planning_meta_files/conversation_{id}/ using 4-digit incremental indices (0001_user.md, 0002_ai.md …) and metadata.json with counts and projectSnapshotIncludedOnce. - Utilities: nextIndex(), savePrompt(), markSnapshotIncludedOnce(), removeSelected(String id), selectedSummaries().
- lib/modules/code_assistant_page/widgets/context_images_selector.dart
  - P1.2 Add a ConversationsSelector widget (new file) and integrate it in AiCodeAssistantPage under ContextImagesSelector. It should: - Render chips/cards per selected conversation: [ID short] • [prompts N] • [answers M] and a close icon to remove. - Show an unavailable banner when AiSourceFactory.effectiveProvider() == AiProvider.openai (disable adding new refs but keep removal).
- lib/modules/code_assistant_page/widgets/conversations_selector.dart
  - P1.3 Add a “Respond” button in JobResultViewer toolbar shown when job.type == JobType.generic and job.result is SimpleTextResult. On click: - ConversationManager.instance.addFromJob(currentJob, result) - Pop a SnackBar, and (optionally) auto-navigate back to the main page or just stay.
- lib/modules/code_assistant_page/widgets/job_result_viewer.dart
  - P1.4 Extend AiDataSource.genericPrompt signature with optional params: {String? conversationJson, String? projectSnapshot, String? conversationId, bool grantProjectAccess = false}. Update interface and all implementations accordingly (default no-op). - Update AiSourceFactory usage remains the same; call sites compile since params are optional.
- lib/modules/code_assistant_page/code_assistant_page.dart
  - P1.4 Update GeminiDataSource.genericPrompt to: - Prepend extra parts to payload: if conversationJson != null add a text part header like: "Previous conversation as JSON (chronological):\n{...}"; if projectSnapshot != null add a separate text part header like "Project snapshot:" followed by the snapshot. - Set the returned SimpleTextResult.fileName to "$kPlanningMetaDir/conversation_${conversationId ?? 'ad-hoc'}/answer_${conversationId ?? 'ad-hoc'}_${timestamp}.md" when a conversationId is provided. - Wrap the result with RawWrappedResult (see P2.2).
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart
  - P1.4 Move OpenAI snapshot handling into OpenAiDataSource.genericPrompt: - Add optional flag grantProjectAccess; when true, build the same snapshot+tests+assets previously built in the UI using ProjectSnapshotBuilder, and append them to the prompt text (legacy style). Keep behavior identical. - Ignore conversationJson for now (feature unavailable). - Wrap the result with RawWrappedResult (see P2.2).
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart
  - P1.4 Update Ask Generic Assistant onPressed in AiCodeAssistantPage: - Provider gating: If Gemini, do NOT append snapshot into the user prompt. Instead: 1) Build snapshot only if _grantProjectAccess is true and pass via projectSnapshot param; if selected conversation exists and already had snapshot once, pass only a short note, not the full snapshot. 2) Build conversationJson from ConversationManager for selected references (limit: 1 for V1 to reduce prompt size) and pass conversationId. - If OpenAI: pass grantProjectAccess flag only; do NOT build snapshot here anymore. - Show banner if provider == OpenAI and any conversation is selected.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart
  - P1.5 Before launching the Gemini genericPrompt job when conversationId is provided, call ConversationManager.savePrompt(conversationId, current user prompt) so the prompt is persisted as 000{n}_user.md in the same conversation folder. Ensure atomic increment for indices. Keep commit messages short.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/failed_job_result.dart
  - P2.1 Add class FailedJobResult extends PersistableResult (new file) that returns one file map: {'_raw.json': rawString}; commit message like 'AI request failed'.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart
  - P2.1 Update AiCodeJobManager._run catch block: - Create FailedJobResult from e.toString() (if you have an error body, prefer that); assign to job.result. - Then run the same saving branch as success (status remains JobStatus.error). Finally notifyListeners.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart
  - P2.1 Update JobList.canOpen logic: allow onOpenResults when job.result != null regardless of status so failed jobs with results open in the viewer.
- lib/modules/code_assistant_page/utils/job_manager.dart
  - P2.2 Add a RawWrappedResult wrapper around PersistableResult in persistable_result.dart (or a small new file) that: - Accepts inner: PersistableResult and rawJson: String. - filesToPersist() returns {...inner.filesToPersist(), '_raw.json': rawJson}. - saveToDisk delegates to super (works unchanged).
- lib/modules/code_assistant_page/widgets/job_list.dart
  - P2.2 Use RawWrappedResult in GeminiDataSource and OpenAiDataSource after HTTP calls: - Keep the raw Map<String,dynamic> response from their client methods, encode jsonEncode(resp) and wrap the parsed domain result in RawWrappedResult before returning.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart
  - Rename default SimpleTextResult output file only when conversationId is provided (keep legacy default otherwise): update SimpleTextResult.fromJson or adjust in DS before returning the result: if conversationId != null set fileName = "$kPlanningMetaDir/conversation_${conversationId}/answer_${conversationId}_${timestamp}.md".
- lib/main.dart
  - Minor: export/import wires - Add imports for ConversationManager and new widget where needed. - Keep constants: use kPlanningMetaDir and currentGlobalEditorRootPath. - Keep provider toggling intact and present an unobtrusive banner for OpenAI lacking the conversation-context feature.
