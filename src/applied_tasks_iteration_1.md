# Applied tasks report

- Applied tasks: 8
- Created files: 2
  - lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/artwork_prompt_result.dart
  - lib/modules/code_assistant_page/ai_assistant/open_ai_impl/bf_artwork_prompt_request_payload.dart

## Details by file
- lib/modules/code_assistant_page/data/artwork_presets.dart
  - Replace existing presets with two entries only. Keep the neutral preset and add a new “HD cel‑shaded somber fantasy” preset. Include a strong description: hand‑painted, painterly cel‑shade, somber tone, readable silhouettes, muted palette; explicitly mention inspiration from Zelda BOTW and Hollow Knight in description. Remove all other presets. Ensure ImageContextSettings.isNeutral still works with id=='none'.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/artwork_prompt_result.dart
  - Create a new PersistableResult model ArtworkPromptResult with fields: name (String) and bfPrompt (String). Implement filesToPersist() to write: 'artwork_prompt.md' (markdown including the name and prompt) and 'prompt.txt' (raw bfPrompt). Provide a fromJson/toJson and a static payloadProperties() if needed, or keep schema in payload file and simple fromJson here.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/bf_artwork_prompt_request_payload.dart
  - Create CreateBfArtworkPromptRequestPayload extends OpenAiRequestPayload. Instructions should: a) tell the model to imagine a character and/or scene based on the user input, adding more randomness/creativity the more vague the input is; b) generate a concise artwork name; c) produce a single prompt text optimized for Black Forest/Flux to match the given style preset; d) constrain the format to JSON schema with properties: name (string, <=200), bfPrompt (string, <=4000). Inject the artworkPresetInstructions string into instructions (similar to how Review request embeds acceptanceCriteria).
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart
  - Add method to AiDataSource: Future<ArtworkPromptResult> createBfArtworkPrompt({required String input, required String artworkPresetInstructions}); Update imports if needed so this compiles without introducing UI dependencies into the core layer.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart
  - Implement OpenAiDataSource.createBfArtworkPrompt: POST CreateBfArtworkPromptRequestPayload to Responses API, extract the first output JSON, parse to ArtworkPromptResult. Add necessary import for the new payload/result. Keep error handling consistent with existing methods.
- lib/modules/code_assistant_page/utils/job_models.dart
  - Add new JobTypes: artworkPipeline and artworkPrompt. Update JobTypeX.label and .icon mappings so lists and UI tiles render correctly. No other changes needed in job manager.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart
  - Extend ImageResult with optional baseFileName. In saveToDisk(): when baseFileName is provided, sanitize to a snake slug and use file name pattern '<slug>_<reverseTimestamp>[optional _i].png'. Keep current folder strategy (assets/generated/YYYYMMDD/<like_style_slug>/). Implement reverseTimestamp = timestampYYYYMMddHHmmsss(now).split('').reversed.join().
- lib/modules/code_assistant_page/code_assistant_page.dart
  - Add the new UI controls and orchestrator in AiCodeAssistantPage: a) two DropdownButton<int> for images per scene (1..5, default 3) and total scenes (1..100, default 20); b) a new ElevatedButton “Run Artwork Pipeline”. On press: start a parent job of type artworkPipeline (generator returns a SimpleTextResult summary). Then for each scene i=1..M: call OpenAiDataSource.createBfArtworkPrompt with the text input and a constructed artworkPresetInstructions string from the selected preset. Persist that prompt as a child job of type artworkPrompt by returning the already-created ArtworkPromptResult from a trivial generator. Immediately spawn N imageCreate child jobs using BlackForestDatasourceImpl.createImage(prompt: bfPrompt) via overrideGenerator; set res.styleFolderName based on the preset and res.baseFileName from the ArtworkPromptResult.name slug; set parentId/groupId/iteration for proper grouping. Leave the existing Create Image button behavior unchanged.
