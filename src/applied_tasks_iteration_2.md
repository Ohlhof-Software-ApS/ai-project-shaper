# Applied tasks report

- Applied tasks: 11
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart
  - Implement imagineArtwork in the OpenAI datasource the UI actually imports. Add: import of imagine_artwork_request_payload.dart and artwork_description_result.dart; method override Future<ArtworkDescriptionResult> imagineArtwork({required String input, String? context}) { final merged = context?.trim()?.isNotEmpty == true ? 'User input:\n$input\n\nContext/preset (optional):\n${context!.trim()}' : input.trim(); final payload = ImagineArtworkRequestPayload(input: merged); final resp = await _post(payload); final jsonOut = _extractFirstJson(resp) ?? (throw UnexpectedResponseException(200, 'Structured JSON not found in response.')); return ArtworkDescriptionResult.fromJson(jsonOut); }. Ensure the method signature exactly matches the interface you’ll add below.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart
  - Add imagineArtwork() to the AiDataSource interface used across the app (the modules/ path). Import ArtworkDescriptionResult. Signature: Future<ArtworkDescriptionResult> imagineArtwork({required String input, String? context}); This aligns the contract with the planned pipeline and keeps implementers consistent.
- lib/modules/code_assistant_page/ai_assistant/black_forest_impl/black_forest_ds_impl.dart
  - Implement the (now required) imagineArtwork method in BlackForestDatasourceImpl to satisfy the interface. Since BF does not support imagination, implement Future<ArtworkDescriptionResult> imagineArtwork({required String input, String? context}) => throw UnimplementedError(); or forward to OpenAI if you prefer. The acceptance criteria only require using OpenAI for this step.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/rate_image_request_payload.dart
  - Populate lib/modules/.../open_ai_impl/rate_image_request_payload.dart with the full implementation currently living under lib/project_planning/open_ai/rate_image_request_payload.dart. This file is currently empty but is being imported by OpenAiDataSource. Copy the entire class (RateImageRequestPayload implements BaseRequestPayload) including the _asDataUrl() helper, payload schema and instructions, so OpenAiDataSource compiles.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/base_request_payload.dart
  - Ensure BaseRequestPayload is available under modules open_ai_impl as imported by OpenAiRequestPayload. Copy the implementation from lib/project_planning/open_ai/base_request_payload.dart into lib/modules/code_assistant_page/ai_assistant/open_ai_impl/base_request_payload.dart (or re-export it there). OpenAiRequestPayload depends on this type.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_image_payload.dart
  - Ensure ImageRequestPayload is available under modules open_ai_impl. If lib/modules/.../open_ai_impl/open_ai_image_payload.dart already contains the implementation (it does in this code drop), keep it; otherwise copy from lib/project_planning/open_ai/open_ai_image_payload.dart. Verify OpenAiDataSource import points to this modules file.
- lib/project_planning/generated/openai_data_source.dart
  - Remove the duplicate OpenAiDataSource file at lib/project_planning/generated/openai_data_source.dart to prevent duplicate class definitions and broken relative imports. The UI imports the modules/ file; keeping one source avoids analyzer errors. If any code imports the generated version, update it to import the modules version instead before deletion.
- lib/project_planning/generated/ai_data_source.dart
  - Remove the duplicate AiDataSource file at lib/project_planning/generated/ai_data_source.dart to prevent conflicting interface declarations. The project already imports the modules version; keep the modules interface as the single source of truth.
- ib/modules/code_assistant_page/ai_assistant/open_ai_impl/rate_image_request_payload.dart
  - Remove the now-redundant project_planning OpenAI payload duplicates you have copied into modules (rate_image_request_payload.dart). This avoids accidental mismatched imports. Delete lib/project_planning/open_ai/rate_image_request_payload.dart.
- ib/modules/code_assistant_page/ai_assistant/open_ai_impl/base_request_payload.dart
  - Remove the now-redundant project_planning base_request_payload.dart after copying to modules. Delete lib/project_planning/open_ai/base_request_payload.dart.
- ib/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_image_payload.dart
  - Remove the now-redundant project_planning open_ai_image_payload.dart after confirming modules version compiles and is imported by OpenAiDataSource. Delete lib/project_planning/open_ai/open_ai_image_payload.dart.
