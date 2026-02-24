# Plan for `//PLAN implement a new feature called 'respond to result'`

## 1) Conversation model + persistence (new core concept)
**Goal:** Add a conversation entity for “Ask Generic Assistant” runs so the app can re-ask with full chronological history. Each conversation has a stable ID, stores the original prompt, and stores every user/AI message as JSON objects with timestamps and labels.

**Approach:**
- Introduce a conversation model (`Conversation`, `ConversationEntry`) with:
  - `id` (unique string, use timestamp or UUID-like value).
  - `createdAt`.
  - `originalPrompt`.
  - `entries` list (each entry has `timestamp`, `label`, `content`).
  - A `rawJson` string field (the raw server response for each entry). See PLAN #2 for raw JSON rule.
- Persist conversations under `_ai_planning_meta_files/conversation_{conversation_id}/`:
  - Each prompt/answer stored as JSON (and optionally a markdown summary), e.g. `user_{ts}.json`, `ai_{ts}.json`.
  - Include the original prompt as the first user entry.
- Add a `ConversationManager` to:
  - Create a new conversation ID on first generic prompt.
  - Append new entries.
  - Read conversation metadata for the UI (prompt/answer counts).

## 2) “Respond to result” UI and flow
**Goal:** User can click “Respond to result” from a generic assistant job result and bring that conversation into the context list (like contextual images). Then the next “Ask Generic Assistant” call includes conversation history JSON list in the Gemini payload.

**Approach:**
- Add a small “Respond to result” button in `JobResultViewer` **only** when the job is a successful **Generic Assistant** response.
- Clicking it should:
  - Retrieve the conversation ID attached to that result.
  - Add a conversation reference to the main page (similar to context images list).
  - Show a small pill with: ID (shortened), prompt count + answer count, and an “X” to remove.
- Add a `ConversationsSelector` widget near `ContextImagesSelector` in `AiCodeAssistantPage`.
- Pass selected conversation IDs into the generic prompt pipeline.

## 3) Gemini-only support + OpenAI unavailable banner
**Goal:** This feature is Gemini-only for now. If OpenAI is selected, show an “Unavailable” banner for conversation context and don’t include it in the request.

**Approach:**
- Update `AiDataSource.genericPrompt()` signature to accept optional `conversationContext` (list of entries or a JSON string) **only used by Gemini**.
- For OpenAI, show a small UI banner near the conversation selector: “Conversation context only supported for Gemini.”

## 4) Project snapshot handling (Grant access)
**Goal:** When “Grant project access” is selected, the project snapshot should be a **distinct context object** in Gemini, not appended directly to prompt text. Also: conversation history should not carry the full snapshot each time—include it only once, then insert a “snapshot removed” placeholder on subsequent replies.

**Approach:**
- Refactor snapshot building into:
  - **Gemini:** add as a separate content part (e.g., `extraParts` text part) rather than prepending to prompt.
  - **OpenAI:** keep current behavior (prompt + snapshot string), but move this logic into `OpenAiDataSource` so it’s not shared.
- In conversation persistence, mark when a snapshot was included so subsequent “Respond to result” entries contain a note: “Full snapshot was included earlier; omitted here for brevity.”

## 5) Output naming updates
**Goal:** The default answer file name for generic assistant should include conversation ID + answer ID.

**Approach:**
- Update `SimpleTextResult` creation for generic responses to name files like:
  - `conversation_{conversationId}/answer_{answerId}.md` or `answer_{conversationId}_{answerId}.md`.
- Store these under `_ai_planning_meta_files/conversation_{id}/` as described above.

---

# Plan for `//PLAN 2 add the '_raw json' String to every persistable object`

## 1) Add `_rawJson` to all persistable results
**Goal:** Persist the raw server response for all AI calls (success or failure) and surface it in the job result view.

**Approach:**
- Extend `PersistableResult` with a `rawJson` string field (nullable) and helper to persist `_raw.json` file when present.
- Update each data source method to capture the raw response map and encode it with `jsonEncode` before building the result object.

## 2) Failed job result object
**Goal:** Unsuccessful jobs should have a minimal result that still appears in the JobResultViewer and includes `_raw.json`.

**Approach:**
- Introduce `FailedJobResult` (extends `PersistableResult`) that writes just `_raw.json` plus a short error file if desired.
- In `AiCodeJobManager._run`, when a generator throws, create a `FailedJobResult` and set the job’s status to error but **still allow opening results**.

## 3) JobResultViewer file list
**Goal:** Show `_raw.json` in the left file list when present.

**Approach:**
- Since `filesToPersist()` will include `_raw.json`, the JobResultViewer already lists files; just ensure `_raw.json` is included by `PersistableResult` and not filtered out.

---

## Notes on splitting
- The first PLAN was split into 5 sub-plans: conversation model, UI, Gemini-only, snapshot refactor, output naming. This maps directly to the large single PLAN request.
- PLAN 2 was split into raw JSON persistence + failed jobs + JobResultViewer support, matching the second comment.
