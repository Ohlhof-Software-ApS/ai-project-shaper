# Applied tasks report

- Applied tasks: 7
- Created files: 2
  - lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/artwork_description_result.dart
  - lib/modules/code_assistant_page/ai_assistant/open_ai_impl/imagine_artwork_request_payload.dart

## Details by file
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/artwork_description_result.dart
  - Create result model ArtworkDescriptionResult with a single field `description` and JSON factory; implement PersistableResult.filesToPersist() to write `imagined_description.md` with the description text (for the job’s own output).
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/imagine_artwork_request_payload.dart
  - Add an OpenAI request payload ImagineArtworkRequestPayload that instructs the model to write a rich character/scene description: include background, lore, abilities/weapons for characters, and place/atmosphere/events for scenes. Use OpenAiRequestPayload with output schema { description: string } and set strong, concise instructions.
- ib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart
  - Extend the AiDataSource interface with: `Future<ArtworkDescriptionResult> imagineArtwork({required String input, String? context});` Import the new model type.
- ib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart
  - Implement OpenAiDataSource.imagineArtwork(...) to POST ImagineArtworkRequestPayload, parse JSON via _extractFirstJson, and return ArtworkDescriptionResult.fromJson(json).
- lib/modules/code_assistant_page/utils/job_models.dart
  - Add a new JobType.artworkImagine to the JobType enum with label “Imagine Artwork” and a fitting icon (e.g., Icons.auto_stories). Update JobTypeX.label and JobTypeX.icon mappings.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart
  - Augment ImageResult to support saving a paired markdown alongside each .png: add `String? pairedText` and, in saveToDisk(), after writing each image `${fileBase}.png`, also write `${fileBase}.md` when pairedText is not null, using the same base name. Preserve existing behavior and metadata (`styleFolderName`, `baseFileName`, batch fields).
- lib/modules/code_assistant_page/code_assistant_page.dart
  - Rework _runArtworkPipeline in code_assistant_page.dart: per scene, (a) call openAi.imagineArtwork(input: promptInput) and start a sub-job with type JobType.artworkImagine returning that result; (b) pass imagine.description to openAi.createBfArtworkPrompt instead of the original prompt, keep storing the prompt result as its own sub-job (JobType.artworkPrompt); (c) for each image job, set ImageResult.styleFolderName, baseFileName and batch metadata as today, and additionally set `pairedText` to the imagined description so each .png gets a sibling .md. Keep parent/child grouping and title suffixes consistent.
