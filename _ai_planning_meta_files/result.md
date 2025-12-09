# Plan: Add a global data‑source selector (OpenAI vs Gemini) with Gemini as default

This addresses the original //PLAN in lib/main.dart:

> add dropdown for general data source selection to choose between open ai and gemini. This should not affect explicit BlackForestAi data source usages. Set gemini as default.

We split this into three concrete parts:

1) Runtime provider override in AiSourceFactory (maps to: “choose between open ai and gemini, set gemini as default”)
   - Add an enum AiProvider { gemini, openai } and a runtime selection in AiSourceFactory.
   - Default the selection to Gemini when both keys are present; if Gemini key is missing, auto‑fallback to whichever provider is available.
   - Provide getters/setters and a small utility to check provider availability. preferred() must honor the selection and gracefully fallback if the selected provider is not available.

2) UI dropdown in the main assistant screen AppBar (maps to: “add dropdown ... selection”)
   - Insert a compact dropdown in AiCodeAssistantPage AppBar actions to switch between Gemini and OpenAI at runtime.
   - On change: validate that an API key for the chosen provider exists. If it doesn’t, show a SnackBar and keep the previous selection.
   - The dropdown reflects the current provider from AiSourceFactory and updates it via setPreferred.

3) Make all generic AI calls honor the selection (maps to: “general data source selection should apply”) 
   - Replace the hardcoded GeminiDataSource in _updateCodeGenerator with AiSourceFactory.preferred(). 
   - All other flows already go through AiSourceFactory.preferred(), so no further changes are needed.

What remains explicitly unaffected (per plan requirement):
- Any explicit BlackForestDatasourceImpl usages (image generation/finetune) continue to use BlackForest APIs regardless of the dropdown.

Notes on defaults and edge cases:
- Default is Gemini when both keys are available. If Gemini key is absent but OpenAI is present, we default to OpenAI. If neither key is provided, selection will still show Gemini by default, but UI prevents switching to an unavailable provider and API calls will likely surface Unauthorized.
- We keep persistence out of scope for now (no shared_preferences). The selection is in‑memory only for this session.
