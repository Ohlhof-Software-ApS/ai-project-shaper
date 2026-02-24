# Plan for //PLAN “respond to result” (Ask Generic Assistant)

> **Original comment scope:** “implement respond to result for generic assistant, with conversation history JSON, Gemini-only, UI to add/remove conversations, new conversation model/IDs, persist conversations under `_ai_planning_meta_files`, unique answer file names, move project snapshot handling into OpenAI DS, and handle project snapshot only once in conversation.”

## 1) Conversation model + persistent storage
- Create a dedicated **Conversation** model (ID, original prompt, timestamps, entries with labels like `user prompt` / `ai <model> answer`, and metadata like `snapshotIncluded` and `snapshotOmittedNote`).
- Build a **ConversationManager** (singleton) to:
  - start a conversation and generate IDs for conversation + answer
  - append user/AI entries
  - persist each entry to `_ai_planning_meta_files/conversation_{id}/...`
  - return a JSON list of entries for Gemini context (with timestamp + label + content)

This satisfies the “conversation history in JSON list” requirement and ensures persistent storage.

## 2) “Respond to result” UX
- **JobResultViewer** for Generic Assistant results: show a **“Respond to result”** button.
- Clicking it should register the **conversation ID** with ConversationManager and **notify AiCodeAssistantPage**.
- Add a **Conversations Selector UI** near Context Images in the assistant page:
  - shows conversation ID + counts (prompts/answers)
  - allows removing a conversation reference via “X”

Gemini-only restriction: when OpenAI is selected and a conversation is attached, show an **unavailable banner** and do not allow the respond flow.

## 3) Ask Generic Assistant uses conversation history
- When the user clicks **Ask Generic Assistant**:
  - If no conversation is attached: create a new conversation and store the prompt as the first entry.
  - If a conversation is attached: load its JSON history and feed it as a dedicated context part.
- **Gemini only:** the conversation JSON list becomes an **extra context part** (like images). The prompt remains just the text field content.

## 4) Project snapshot refactor (OpenAI vs Gemini)
- **OpenAI path:** keep the existing “prompt + snapshot concatenation,” but move that logic into the **OpenAiDataSource** so the shared UI doesn’t inject it.
- **Gemini path:** snapshot should be a **distinct context object** (extra part) rather than appended to the prompt.
- When project access is granted **and the conversation already contains a snapshot**, include a **short note** in the conversation history entry to tell the AI that the snapshot was previously included but is now omitted for token reduction.

## 5) Unique answer files per conversation
- Replace `answer.md` with **conversation-aware filenames**, e.g.
  - `_ai_planning_meta_files/conversation_{conversationId}/answer_{answerId}.md`
- Persist conversation prompt/answer elements in the same folder.

---

# Plan for //PLAN 2 “raw json + failed jobs”

> **Original comment scope:** “add `_raw json` to every persistable object and show `_raw.json` in result viewer; failed AI requests should still produce a clickable result with raw response.”

## 1) PersistableResult gets rawJson
- Add an optional **rawJson** field to `PersistableResult`.
- Update `saveToDisk` to **always write `_raw.json`** when rawJson exists.

## 2) Capture raw JSON on success
- In Gemini/OpenAI data sources, after `generateContent` / `_post`, **jsonEncode** the raw response map and attach to the result object (`rawJson`).

## 3) Capture raw JSON on failure
- Extend `AiApiException` to include **rawResponseBody**.
- When API calls fail, throw the exception with the raw body.
- Introduce **FailedJobResult** that stores:
  - error summary
  - raw JSON body in `_raw.json`
- Update `AiCodeJobManager` to create a FailedJobResult on API failure, **save it**, and mark the job as error but **viewable**.

## 4) Viewer changes
- Job list should allow opening **error jobs with results**.
- Job result viewer should list `_raw.json` alongside other files (already handled via persistable files list once saved).

---

# Mapping note
- The sections above are **directly mapped** to the two //PLAN comments. No scope was dropped; the large plan comment was split into 5 sub-areas for clarity, and PLAN 2 into 4 sub-areas for raw JSON + failure behavior.