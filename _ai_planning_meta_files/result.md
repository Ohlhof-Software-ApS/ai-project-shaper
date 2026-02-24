# Plan: “Respond to result” for Ask Generic Assistant + Persist raw API JSON (incl. failed jobs)

This plan answers two PLAN comments found in code:
- PLAN 1: implement “respond to result” conversation context for Ask Generic Assistant (Gemini only for now), including persistent storage and UI integration.
- PLAN 2: persist the full raw API response JSON for all AI jobs and create a clickable failed job result when an API call fails.

I split the original plan into the following parts to make implementation incremental and verifiable:
- P1.1 Conversation Model and Manager (persisted to _ai_planning_meta_files)
- P1.2 UI: Add Conversation selector in the main page near Context Images
- P1.3 UI: Add “Respond” button in Job Result Viewer for Generic Assistant results
- P1.4 Wire the Ask Generic Assistant action to include conversation context (Gemini only), with provider gating/banner
- P1.5 Persist all conversation elements on disk and name answer files with conversationId + answerId
- P1.6 Snapshot handling refactor: treat snapshot as its own context piece for Gemini; for OpenAI keep legacy prompt-append but move it inside OpenAI data source, not the shared UI
- P2.1 Add a failed job persistable result with _raw.json and make failed jobs clickable
- P2.2 Wrap successful results to also persist _raw.json alongside normal files

Below are the details per part, including how they map to your repo structure and current flow.

---

## P1.1 Conversation Model and Manager

- Create a simple Conversation domain:
  - Conversation has id (string), a list of turns, and a flag projectSnapshotIncludedOnce.
  - A turn is {timestamp, role: "user prompt" | "ai {model_name} answer", text}.
- Provide ConversationManager (singleton ChangeNotifier) to:
  - Keep a list of selected conversation references for the next Ask Generic Assistant run.
  - Create/derive conversation ids, compute next turn indices, and persist to disk:
    - Folder: _ai_planning_meta_files/conversation_{conversationId}/
    - Files: 0001_user.md, 0002_ai.md, ... and a metadata.json (optional) with counts and flags.
  - Build a JSON array of conversation turns suitable for feeding to Gemini as a text “context” part in chronological order.

Reasoning: keeping this self-contained prevents UI and data source churn and provides a single place to save/load.

---

## P1.2 UI: Conversation Selector near Context Images

- Add a small selector list to AiCodeAssistantPage below ContextImagesSelector:
  - Shows zero or more “ConversationRef chips” with: id (shortened), prompts count, answers count, and an X to remove.
  - If current provider is OpenAI, show a small unavailable banner: “Respond to result conversation context is available on Gemini only.” and disable adding new references (but still allow removing existing chips).

Why here: The plan calls for a place “somewhere near the contextual images” and this is exactly where global visual context is staged before starting a job.

---

## P1.3 UI: “Respond” button in Job Result Viewer (Generic Assistant only)

- In JobResultViewer, when the current job is JobType.generic and the result is a SimpleTextResult, show a “Respond” button in the toolbar.
- On click:
  - Create or open a conversation using ConversationManager.
  - Append two turns: user prompt (job.prompt) and AI answer (current SimpleTextResult.content), and persist them.
  - Register the conversation reference in ConversationManager’s “selected” list so it appears back on the main page chips automatically.
  - Show a small snackbar “Conversation added. You can now ask again with this context.”

This action makes it one-click to continue a discussion using the latest visible answer.

---

## P1.4 Ask Generic Assistant: include conversation context (Gemini only)

- Extend AiDataSource.genericPrompt with optional params for conversation context and project snapshot. Implementation sketch:
  - AiDataSource.genericPrompt(String prompt, {List<ContextImage>? contextImages, bool useGoogleSearch = false, String? conversationJson, String? projectSnapshot, String? conversationId})
- In AiCodeAssistantPage, on Ask Generic Assistant:
  - Gather selected conversations from ConversationManager.
  - Build a single merged JSON array string of all selected conversations’ turns (chronologically) – or just the single reference if you limit to one for V1.
  - Provider gating:
    - If provider == Gemini: pass conversationJson and (optionally) projectSnapshot.
    - If provider == OpenAI: do not pass conversation context; show the “unavailable” banner in the main page (P1.2). Continue without conversation.

- For project access (grant project access checkbox):
  - Gemini: pass projectSnapshot text in projectSnapshot param (instead of appending to the user prompt).
  - NOTE for token stewardship: if conversation.projectSnapshotIncludedOnce is true, pass only a short text note like: “Note: A full project snapshot was provided earlier in this conversation and is omitted here for token/clarity.”

This keeps the Ask Generic Assistant button the single entry point while honoring conversation and provider differences.

---

## P1.5 Persist conversation elements and answer file naming

- For the AI answer returned by genericPrompt:
  - Name the answer file Answer_{conversationId}_{yyyyMMddHHmmss}.md and write it to _ai_planning_meta_files/conversation_{conversationId}/ (instead of bare answer.md).
  - Continue saving the normal content file for the job result viewer as usual (this can be the same file; JobResultViewer displays relative file lists already).
- For the user prompt that triggered this run:
  - Before starting the job, persist prompt into the same conversation folder as nn_user.md (computed next index).
  - Store a tiny metadata.json with simple counters and a snapshotIncluded flag.

This fulfills the persistence rules and gives stable storage for revisiting/teeing future runs.

---

## P1.6 Refactor snapshot handling

- Gemini path:
  - Do not append the project snapshot string to prompt. Provide it as a dedicated projectSnapshot text part to GeminiDataSource so it becomes a separate content part in the payload.
- OpenAI path:
  - Keep the existing “append snapshot into the prompt” behavior, but move the snapshot building out of AiCodeAssistantPage and into OpenAiDataSource.genericPrompt when a new optional flag grantProjectAccess == true is set.
- Edge rule for conversation runs: only include the full project snapshot once per conversation. On subsequent calls, pass a short note text part instead.

Outcome: cleaner, less brittle prompting, and smaller token footprints for multi-turn runs.

---

## P2.1 Failed job: persist _raw.json and make clickable

- Add a new PersistableResult subclass FailedJobResult that writes only one file: “_raw.json” with the raw body (or a JSON-encoded error envelope if no body available).
- Adjust AiCodeJobManager._run catch block:
  - Build a FailedJobResult from the caught exception text/body.
  - Save it to disk just like a normal result (commit message can be “API request failed”).
  - Keep job.status = JobStatus.error.
- Adjust JobList.canOpen condition to allow opening results even when job.status == error as long as job.result != null.

This change makes failed jobs inspectable in JobResultViewer, satisfying “introduce a simple failed job result which just has the raw json file”.

---

## P2.2 Store raw JSON for successful jobs as “_raw.json”

- Introduce a RawWrappedResult wrapper that decorates any PersistableResult, merges inner files with an extra “_raw.json” file.
- In GeminiDataSource and OpenAiDataSource, after receiving the raw response Map, encode it via jsonEncode and wrap the parsed domain result in RawWrappedResult.

Now every persisted result (success) has a clickable _raw.json sibling displayed in the JobResultViewer.

---

## Notes on compatibility, scope, and risk

- The genericPrompt signature change in AiDataSource is additive via optional params; all existing call sites continue to compile, and we update only the Ask Generic Assistant call.
- Provider gating keeps OpenAI flows unaffected feature-wise while moving its snapshot handling into the DS as requested.
- Conversation context is text-only for V1 (Gemini JSON part). We avoid adding new model-side tools; in the future you can evolve this into a structured tool part.
- JobResultViewer needs only minimal additions (a toolbar button and opening logic for error jobs), keeping its UX stable.

Mapping to original PLAN comments:
- Original PLAN item “respond to result…” -> P1.1–P1.6
- Original PLAN 2 “…_raw json…” and failed job -> P2.1–P2.2
