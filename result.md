# Review: Markdown routing to _ai_planning_meta_files

I audited the path resolution, persistence, and job save pipeline to verify that project-generated markdown files are routed to <projectRoot>/_ai_planning_meta_files/ with the documented exceptions and behaviors. The relevant logic is centralized in:

- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart (ensureProjectRelative, writeFile, sanitizeRelativePath, resolveProjectPath)
- lib/constants.dart (kPlanningMetaDir = '_ai_planning_meta_files')
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart (saveToDisk)
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart (filesToPersist)
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_evaluation_result.dart (filesToPersist)
- lib/modules/code_assistant_page/utils/job_manager.dart (AiCodeJobManager._run) – passes project root to saveToDisk
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart – image save path is overridden, unaffected by markdown routing

Below I evaluate each acceptance criterion and cite the exact places where it is implemented.

---

1) CodePlanResult markdown files save into <projectRoot>/_ai_planning_meta_files/

- CodePlanResult.filesToPersist() returns keys: 'result.md', 'fileNames.md', 'acceptanceCriteria.md', 'tasks.md'.
- PersistableResult.saveToDisk() calls PersistantFileHelper.writeFile(outDir, entry.key, entry.value, projectRoot: basePath) when treatBaseAsProjectRoot is true (default). AiCodeJobManager._run passes basePathSnapshot (the selected project root) to saveToDisk.
- PersistantFileHelper.ensureProjectRelative() has a special markdown rule placed before framework-specific logic:
  - Detects markdown by extension (.md/.markdown/.mdown)
  - If basename is README.md or SUMMARY.md, keep at root
  - If the provided path already includes a folder, pass through unchanged
  - If it already starts with _ai_planning_meta_files/, pass through unchanged
  - Otherwise, prepend kPlanningMetaDir so the final project-relative path is "_ai_planning_meta_files/<baseName>"
- kPlanningMetaDir is defined centrally in lib/constants.dart.

Conclusion: When a CodePlanResult is saved at the project root, the four markdown outputs are created at <root>/_ai_planning_meta_files/ with exactly those file names. Fully met.

---

2) CodeEvaluationResult markdown files save into <projectRoot>/_ai_planning_meta_files/ (not lib/ or src/)

- CodeEvaluationResult.filesToPersist() returns 'result.md', 'requirements.md', 'tasks.md'.
- Same pipeline and markdown routing rule as above. No Flutter lib/src routing is applied to markdown.

Conclusion: The three evaluation markdown files go under the meta folder by default, never into lib/src. Fully met.

---

3) Explicit markdown paths with a folder are respected (no reroute)

- In PersistantFileHelper.ensureProjectRelative(), when isMarkdown is true and the relative path contains a '/', the function returns sanitizeRelativePath(normRel) immediately (no re-prefixing).
- Additionally, if the path starts with '_ai_planning_meta_files/', it is returned as-is.

Conclusion: 'docs/notes.md' or '_ai_planning_meta_files/notes.md' are saved exactly at those relative locations. Fully met.

---

4) Special root-level markdown names (README.md, SUMMARY.md) remain at project root

- The markdown rule explicitly checks baseName.toLowerCase() against 'readme.md' and 'summary.md' and returns the base name unchanged, keeping them at <projectRoot>.

Conclusion: README.md and SUMMARY.md are not moved into the meta folder. Fully met.

---

5) Non-markdown files resolve as before; image logic unchanged

- The new markdown routing only triggers for .md/.markdown/.mdown.
- All other path resolution uses the existing framework-aware logic (Flutter: Dart → lib/, assets under assets/, root config at root; Web: src/public/assets, root configs at root). This behavior is implemented in _resolveFlutterRelative/_resolveWebRelative/_resolveGenericRelative and exercised throughout TaskApplicator, JobPathResolver, and tests.
- ImageResult overrides saveToDisk() and writes to <root>/assets/generated/…; it bypasses markdown rules and continues unchanged.

Conclusion: Non-markdown routing semantics and the existing image output behavior remain unchanged. Fully met.

---

6) The meta folder is created automatically if missing; no errors on first write

- PersistantFileHelper.writeFile() calls await file.parent.create(recursive: true) before writing content. If _ai_planning_meta_files doesn’t exist, it will be created automatically.

Conclusion: No manual setup needed; first markdown write succeeds. Fully met.

---

7) Path sanitization and safety checks remain intact; no traversal; avoid duplicate prefixes

- sanitizeRelativePath() cleans unsafe characters per segment and removes leading empty segments; combined with the safety check in writeFile() that ensures the final absolute path starts with the base directory, path traversal is prevented.
- Deduplication helpers for lib/src are in place (_dedupeLeadingSegments), and markdown paths are not re-prefixed when already under _ai_planning_meta_files/.

Conclusion: Sanitization and the base-directory safety guard remain in force; duplicate prefixes and traversal are avoided. Fully met.

---

8) Applies equally to Flutter and web projects

- The markdown rule in ensureProjectRelative() runs before project kind detection and the framework-specific resolvers, so it applies uniformly. Framework distinction only runs for non-markdown files.

Conclusion: The behavior is identical for Flutter and web projects. Fully met.

---

Additional corroboration

- Tests cover the resolver matrix for Flutter and web (test/path_resolver_test.dart), TaskApplicator behavior (test/task_applicator_path_test.dart), and Job viewer resolution via JobPathResolver (test/job_result_viewer_path_test.dart). While they don’t explicitly assert the meta-folder routing for markdown, the code-level routing is clearly implemented in ensureProjectRelative() ahead of other logic and used by PersistableResult.saveToDisk() for plan/evaluation results.

---

Overall assessment

All acceptance criteria for markdown routing and special-case handling are implemented and satisfied by the current code. No gaps or regressions observed. The change is centralized (PersistantFileHelper.ensureProjectRelative), uses a named constant for the folder, and is invoked consistently via PersistableResult.saveToDisk with projectRoot scoping.
