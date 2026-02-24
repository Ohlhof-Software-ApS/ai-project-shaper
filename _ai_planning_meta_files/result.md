# Implementation Plan for //PLAN comments

Below are the two original `//PLAN` comments from `lib/modules/code_assistant_page/code_assistant_page.dart` and how I split them into actionable plan parts. Each split section is labeled so you can correlate it back to the original comment.

---

## PLAN 1 — “Respond to result” + Conversation persistence + Gemini-only support
**Original comment:**
> `//PLAN implement a new feature called 'respond to result'...` (long block)

### Split parts and answers
#### 1A. Conversation model + persistence structure (new feature foundation)
**What to implement**
- Introduce a **Conversation** domain model and a **ConversationManager** that tracks prompts/answers with timestamps and labels.
- Persist each conversation to `_ai_planning_meta_files/conversation_{conversationId}/...` and store **every prompt and answer** as separate files, plus a conversation index JSON.
- Each persisted item must include a `_raw_json` (see PLAN 2 synergy) and store the **original prompt** used to start the conversation.

**Implementation direction**
- Add a `Conversation` class (in `models/conversation.dart`) with ID, createdAt, items list, and metadata (grantProjectAccess, projectSnapshotIncludedOnce flag).
- Add a `ConversationItem` with fields: `id`, `timestamp`, `type` (user prompt vs ai answer), `label` (e.g., `user prompt` or `ai {model} answer`), `content`, and `_raw_json`.
- Implement a `ConversationManager` (in `utils/conversation_manager.dart`) that:
  - Creates new conversations when Ask Generic Assistant is used.
  - Appends prompt/answer entries to the conversation.
  - Provides summary metrics (prompt count, answer count).
  - Saves all items to disk in conversation folder.

#### 1B. Respond-to-result action and UI placement
**What to implement**
- Add a **Respond** button in `JobResultViewer` **only** for Generic Assistant results.
- On click: store the conversation ID (local internal ID) and display it near the Context Images list on the main page with overview: ID + counts (prompt/answer length) + removable “x”.

**Implementation direction**
- Add a new widget similar to `ContextImagesSelector` (e.g., `ConversationsSelector`) with removable pills/cards.
- In `AiCodeAssistantPage`, maintain a `_contextConversations` list that mirrors selected conversations (like `_contextImages`).
- When Respond is pressed, register the conversation ID into this list.

#### 1C. Prompt building with conversation history for Gemini only
**What to implement**
- When Ask Generic Assistant is executed again, include the **entire conversation history** as JSON list of objects in Gemini input.
- The history list must contain objects with `timestamp` and `label` fields in chronological order.

**Implementation direction**
- Extend `AiDataSource.genericPrompt(...)` to accept an optional **conversation history object list** (Gemini only). OpenAI should show an “unavailable” banner.
- Build a structured context part for Gemini with a dedicated JSON segment like:
  ```json
  [
    {"timestamp":"...","label":"user prompt","content":"..."},
    {"timestamp":"...","label":"ai gemini answer","content":"..."}
  ]
  ```

#### 1D. Snapshot inclusion refactor + one-time snapshot note
**What to implement**
- Refactor project snapshot injection so:
  - OpenAI keeps the existing “prompt + snapshot string” path, **but inside OpenAI data source**.
  - Gemini receives the project snapshot as a **separate context object** (not concatenated into prompt text).
  - When grant project access is enabled, the snapshot should be included **only once per conversation**, and future prompts should insert a readable note: “Project snapshot already supplied earlier (omitted for token reduction).”

**Implementation direction**
- Add snapshot context building in `GeminiDataSource.genericPrompt` as an extra part, not merged into input text.
- Track `projectSnapshotIncludedOnce` in `Conversation` so further responses don’t re-send it.
- Move current `prompt = '... snapshot ...'` logic into `OpenAiDataSource.genericPrompt` so shared code doesn’t do this.

#### 1E. Output file naming changes for generic assistant answers
**What to implement**
- Change `answer.md` to `answer_{conversationId}_{answerId}.md` (or equivalent) for generic assistant output persistence.
- Store all answer files inside the conversation folder (in `_ai_planning_meta_files`).

**Implementation direction**
- Modify `SimpleTextResult` (or add a new subclass for conversation responses) to allow naming based on conversation + answer IDs.
- Ensure `saveToDisk` writes into `kPlanningMetaDir/conversation_{conversationId}/`.

#### 1F. Gemini-only limitation with OpenAI banner
**What to implement**
- If the provider is OpenAI and a user tries to “Respond to result”, show an “Unavailable for OpenAI” banner instead of adding the conversation.

---

## PLAN 2 — Persist raw JSON for all API responses + show raw JSON in viewer + failed jobs
**Original comment:**
> `//PLAN 2 add the '_raw json' String to every persistable object...`

### Split parts and answers
#### 2A. Add `_raw_json` to every persistable result
**What to implement**
- Every `PersistableResult` should have an optional raw JSON payload string (full server response re-encoded).
- Persist a `_raw.json` file next to normal output in the job result folder.

**Implementation direction**
- Add a field to `PersistableResult` (e.g., `rawJson`) and override `filesToPersist()` in each result type to include `'_raw.json': rawJson` when present.
- When API response is already a Dart Map (Gemini), `jsonEncode(resp)` to capture a JSON string.

#### 2B. Persist raw JSON for failed requests and allow opening failed jobs
**What to implement**
- If an AI call fails, create a **FailedJobResult** with just `_raw.json` (or error payload) so the job becomes clickable.
- Job manager should store this result even when status is error.

**Implementation direction**
- Add `FailedJobResult` class in `ai_output_results/failed_job_result.dart` extending `PersistableResult`.
- Update Gemini/OpenAI data sources to catch exceptions, wrap partial response or error payload in FailedJobResult, and allow job saving.
- Adjust JobList + JobResultViewer to permit opening results for failed jobs (`JobStatus.error` with `PersistableResult`).

#### 2C. Show `_raw.json` in JobResultViewer file list
**What to implement**
- When a job has `_raw.json`, add it to file list (left pane) and allow viewing.

**Implementation direction**
- Ensure `_raw.json` appears in `filesToPersist()` so existing viewer picks it up.
- If raw json is available only on failed jobs, make sure viewer still opens.

---

# Recommended implementation order
1. Introduce Conversation models + manager + persistence path logic.
2. Adjust Generic Assistant flow to start conversations and log prompt/answer.
3. Add Respond UI and conversation selector near Context Images.
4. Gemini-specific conversation context injection + snapshot refactor.
5. Add raw JSON fields across PersistableResult + add FailedJobResult for errors.
6. Update JobResultViewer/JobList to show `_raw.json` and allow failed job opening.

---

# Open Questions / Clarifications (if needed)
- Do you want one global conversation list, or only those created via “Ask Generic Assistant”? (Assuming only Generic Assistant as per comment.)
- Should the conversation ID be time-based or UUID? (Assuming microseconds timestamp as elsewhere.)
