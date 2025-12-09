# Plan: Add Google Gemini data source (text + image rating, optional image gen) with its own payload abstractions

This plan answers the single //PLAN comment found in lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart:

> implement Google's Ai gemini for text and image generation to match functionality of the open ai implementation. Create own set of payload abstractions to enable easy configuration for new services like I implemented for the various files in the open_ai_impl folder (so all files with).

We split this into three concrete sub‑goals and map them to files and steps:

1) Define a Gemini request/payload abstraction (parallel to open_ai_impl/*RequestPayload) that:
   - Builds Google Generative Language API v1beta requests.
   - Supports structured JSON output via generation_config.response_mime_type = application/json and response_schema mirroring our existing OpenAI JsonPropery types.
   - Supports multimodal inputs (inline image + text) for image rating.

2) Implement a small GeminiApiClient to post to:
   - Text: https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent
   - Image generation (optional): https://generativelanguage.googleapis.com/v1beta/models/imagegeneration:generateImage
   The client handles API key (query param and header), timeouts, and maps errors to AiApiException types we already use.

3) Implement GeminiDataSource methods to parity‑match the OpenAI implementation where it is actually used in the app today:
   - codeUi, codeFunctionality -> CodeResult
   - continueCode, askForRefactoring, codeAllInOne, codeAllInOneGame, codeAllInOneWeb -> CodeUpdateResult
   - evaluateCode -> CodeEvaluationResult
   - planImplementation, reviewImplementation -> CodePlanResult
   - rateImage -> ImageRatingResult (multimodal, structured JSON)
   - imagineArtwork, createBfArtworkPrompt -> respective results
   - For image generation (createImage, createImageFromImage, updateImage): provide an optional implementation via Gemini imagegeneration endpoint. Note: the current UI already uses BlackForestDatasourceImpl for image creation; thus Gemini image gen is optional and can remain a follow‑up if the endpoint is unavailable for your key.

Why this split: It mirrors open_ai_impl’s separation (payload builders + HTTP + datasource) while keeping Gemini concerns isolated under gemini_data_source_impl/.

Architecture decisions and mapping
- Schema builder: Reuse our existing OpenAI JsonPropery classes to assemble a JSON Schema map for Gemini’s generation_config.response_schema. This avoids duplicate schema definitions.
- Output extraction: Gemini returns candidates[].content.parts[].text. When response_mime_type is application/json, that text is a JSON string; we’ll parse it and feed existing …Result.fromJson constructors.
- Additional instructions: Keep compatibility with ProjectConfigProvider.currentAdditional, same as OpenAI.
- Error mapping: Convert Gemini HTTP errors to AiApiException (Unauthorized, RateLimit, BadRequest, UnexpectedResponse) so the job manager behavior stays consistent.
- Models: Default text model: models/gemini-1.5-pro-latest (or -flash-latest for cheaper runs, configurable). Image rating also uses the text endpoint with inline image. Optional image gen uses models/imagegeneration:generateImage.

Integration strategy (non-invasive)
- No UI switch is required immediately. Implement GeminiDataSource fully and keep the existing defaults that use OpenAiDataSource. You can later wire a runtime toggle (e.g., prefer Gemini when kGeminiApiKey is set and a developer flag is flipped).
- Provide a tiny smoke‑test path: You can temporarily construct GeminiDataSource in AiCodeAssistantPage generators to validate parity, then revert.

Open questions / risks
- Google’s public image generation endpoint availability varies by account; treat image generation as optional. The rest (text + multimodal rating) is fully supported.
- Token/latency differences: You may want to switch to gemini-1.5-flash-latest for faster plan/review loops if cost/perf matters.

Correlation to the original //PLAN comment
- “implement Google’s Ai gemini … match functionality of the open ai implementation” → We implement all text endpoints used today, image rating, and (optionally) image gen, achieving parity in outputs consumed by the app.
- “Create own set of payload abstractions … like open_ai_impl” → We add gemini_request_payload + gemini_payloads that mirror the OpenAI payload style but target Gemini request format and structured output.
