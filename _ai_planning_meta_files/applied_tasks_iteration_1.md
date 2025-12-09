# Applied tasks report

- Applied tasks: 6
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/ai_assistant/ai_source_factory.dart
  - In lib/modules/code_assistant_page/ai_assistant/ai_source_factory.dart: Introduce enum AiProvider { gemini, openai }. Add static private field to hold current provider (default null) and expose: (a) AiProvider get currentProvider; (b) void setPreferred(AiProvider p); (c) bool isAvailable(AiProvider p). Update preferred() to honor the current provider if set: return GeminiDataSource when provider is gemini and key present; otherwise fallback to OpenAI if available; otherwise return the originally requested provider instance (will likely error at runtime). If no provider has been set yet (first call), pick initial provider as: Gemini if kGeminiApiKey != kUnknown; else OpenAI if kOpenAiApiKey != kUnknown; else Gemini. Keep existing imports and remove the rigid OpenAI-first preference.
- lib/modules/code_assistant_page/code_assistant_page.dart
  - In lib/modules/code_assistant_page/code_assistant_page.dart: Add UI state to _AiCodeAssistantPageState to hold the selected AiProvider (initialized from AiSourceFactory.currentProvider). In the AppBar actions list, insert a DropdownButton<AiProvider> (or a PopupMenu) labeled with the current provider (e.g., 'AI: Gemini' / 'AI: OpenAI'). On selection, if AiSourceFactory.isAvailable(newProvider) is false, show a SnackBar explaining the missing API key and do not change selection; otherwise call AiSourceFactory.setPreferred(newProvider) and setState. Include minimal padding so it fits alongside existing actions.
- lib/main.dart
  - In lib/modules/code_assistant_page/code_assistant_page.dart: Make the update flow honor selection. Replace the direct new GeminiDataSource(apiKey: kGeminiApiKey) in _updateCodeGenerator with AiSourceFactory.preferred() so the dropdown choice applies to this path as well.
  - Audit explicit BlackForest flows (createImage, finetune, etc.) to ensure they remain explicitly using BlackForestDatasourceImpl and are not switched to AiSourceFactory. No code changes if they already call BlackForestDatasourceImpl directly (they do).
  - Light refactor/utility: In AiSourceFactory add small helpers like String providerLabel(AiProvider p) for UI display (optional). Document behavior with comments near preferred() to clarify fallback logic and default Gemini behavior.
  - Manual test: Run app with both keys set and ensure default shows Gemini; switch to OpenAI and verify code actions route to OpenAI; remove one key and verify selection prevents unavailable provider; ensure image generation still goes through BlackForest and is unaffected.
