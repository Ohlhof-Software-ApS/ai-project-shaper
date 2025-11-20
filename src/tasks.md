Introduce a new, framework‑aware path resolver in PersistantFileHelper to replace or supplement ensureCorrectRelative. Implement a function such as `ensureProjectRelative(String rawPath, {required String projectRoot})` that:
- Normalizes slashes and trims whitespace.
- If the path is absolute and inside `projectRoot`, strips the root prefix and returns the project‑relative portion.
- Detects Flutter/Dart vs web projects using the presence/content of `pubspec.yaml` and/or `package.json` and typical folder structures.
- For Flutter projects:
  - Returns known root files (e.g., pubspec.yaml, analysis_options.yaml, README.md, .gitignore) without any lib/src prefix.
  - Passes through paths starting with existing top‑level directories (lib, src, assets, test, web, android, ios, macos, linux, windows) unchanged.
  - If the path contains `lib/` anywhere and a lib directory exists, strips everything before lib/ and returns from that segment (e.g., `/foo/bar/lib/x.dart` → `lib/x.dart`).
  - If the path contains `src/` and a src directory exists but no lib, return from src/ onward.
  - For .dart files with no explicit root segment, default to `lib/` + relative path (e.g., `feature/foo.dart` → `lib/feature/foo.dart`).
  - For non‑Dart files not starting with an allowed root segment, leave them at project root or in their specified subfolders without forcing lib/src prefixes.
- For web projects:
  - Root‑level config files (package.json, tsconfig.json, tailwind.config.*, vite.config.*, next.config.*) stay at root.
  - Paths starting with src/, public/, assets/ are kept as‑is.
  - If a path contains src/ anywhere, strip everything before src/ and return from there.
  - For other .js/.ts/.jsx/.tsx files, default to `src/` + relative path.
- Always return a relative (project‑scoped) path, never an absolute one.
Add unit‑style helper methods inside the same file (private) to keep the detection and dispatch logic readable.

lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart

Add a general de‑duplication helper in PersistantFileHelper to avoid repeated leading lib/src segments, similar to existing _dedupeLibSrc implementations in other files. For example, implement `static String dedupeLeadingSegments(String input, List<String> allowedSegments)` that:
- Normalizes slashes to `/`.
- Collapses consecutive identical allowed segments at the beginning of the path, e.g., `lib/lib/foo.dart` → `lib/foo.dart`, `src/src/lib/src/foo.dart` → `src/lib/src/foo.dart`.
- Handles more complex patterns like `lib/src/lib/src` by removing redundant middle segments where appropriate.
- Is safe to call on any relative path and preserves other segments.
Integrate this helper into the new `ensureProjectRelative` so the returned path is already de‑duplicated before being sanitized, and ensure it is also reused by any callers that may manually craft paths.

lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart

Refactor PersistantFileHelper.writeFile so that it becomes project‑aware when writing into a concrete project root. Specifically:
- Add an optional `bool projectScoped = false` or `String? projectRoot` parameter. When `projectRoot` is non‑null (or projectScoped true), use the new `ensureProjectRelative` (plus `sanitizeRelativePath`) to compute the final relative path instead of always enforcing `ensureCorrectRelative`.
- Keep the absolute‑path safety check (`!file.path.startsWith(baseAbs)`) to prevent escaping the output directory.
- Preserve the current behavior for non‑project AI output directories (e.g., under ai_output/) by keeping or adapting the old logic when `projectRoot` is null.
- Ensure that existing call sites that write into `basePathSnapshot` which is known to be a project root pass that root so the project‑aware logic is used there.

lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart

Update PersistableResult.saveToDisk to cooperate with the new path resolver. Concretely:
- Treat the provided `basePath` parameter as the project root when the result is meant to overwrite or mirror existing project files (which is the case for code update / plan workflows using `basePathSnapshot`).
- Before calling `writeFile`, run each `entry.key` (the logical relative path coming from AI) through `PersistantFileHelper.ensureProjectRelative(entry.key, projectRoot: basePath)` and then through `sanitizeRelativePath`.
- Pass `projectRoot` (or set a flag) to `writeFile` so that it does not re‑apply older lib/src forcing.
- Maintain compatibility for use cases where PersistableResult is used with a non‑project base directory by clearly documenting and, if necessary, branching on a new optional argument such as `bool treatBaseAsProjectRoot = true`.
- Add inline comments explaining that the purpose of this change is to avoid creating duplicate or misplaced files when the AI path matches existing project structure.

lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart

Refactor TaskApplicator to use the new Shared path resolution helpers instead of its local `_dedupeLibSrc` and repeated logic:
- Replace direct calls to `PersistantFileHelper.ensureCorrectRelative` in `locateFilePathSmart` and `_absPath` with a call to `PersistantFileHelper.ensureProjectRelative`, passing `rootPath` as projectRoot.
- Remove or drastically simplify `_dedupeLibSrc`, delegating de‑duplication to `PersistantFileHelper.dedupeLeadingSegments`.
- In `locateFilePathSmart`, after computing the candidate relative path, run it through the new resolver and then check for file existence under `rootPath`.
- Ensure that, when a new file must be created (no existing file found), the suggested relative path honors the framework rules (e.g., new Dart files go into lib/, non‑Dart config files like `pubspec.yaml` remain at root, assets into assets/).
- Add comments tying this behavior explicitly to the PLAN requirement of preventing wrong relative file paths for tasks/TODOs.

lib/modules/code_assistant_page/utils/task_applicator.dart

Refactor JobResultViewer’s internal path helpers used for “Add TODO to file” to delegate to PersistantFileHelper instead of duplicating the logic:
- Identify `_locateFilePathSmart`, `_absPath`, and `_dedupeLibSrc` in JobResultViewer and replace their core resolution logic with calls to `PersistantFileHelper.ensureProjectRelative` plus `sanitizeRelativePath`, using `currentGlobalEditorRootPath` as the project root.
- Remove or simplify the local `_dedupeLibSrc` in favor of the centralized helper.
- Keep the interactive dialog behavior (create new file vs pick existing) but ensure any suggested relative paths shown to the user use the same resolver, so creating `pubspec.yaml` or `assets/foo.png` does not get forced into lib/src.
- Verify that any file existence checks (`File(candidate).exists()`) are done after applying the shared normalization so duplicate files in sibling wrong folders stop occurring.

lib/modules/code_assistant_page/widgets/job_result_viewer.dart