## Plan to route all generated .md files to _ai_planning_meta_files

Original PLAN comment: “Right now .md files get saved into the src folder. It must be changed to get put into a new folder called _ai_planning_meta_files.”

I split this into two actionable parts:

1) Change the default save-location logic for markdown files
   - Ensure any result files with a .md/.markdown/.mdown extension that don’t explicitly specify a folder are written to <projectRoot>/_ai_planning_meta_files/.
   - Keep special root-level files like README.md or SUMMARY.md at the project root.
   - Respect explicitly provided paths (e.g., docs/notes.md or _ai_planning_meta_files/result.md). Do not override those.
   - Do not affect non-markdown files, Dart code, assets, or image outputs.

2) Centralize the new folder name
   - Add a constant for the meta folder name to avoid string-littering and make it easy to adjust later.

Why this approach works
- The app writes results through PersistableResult.saveToDisk(..) which funnels all path resolution into PersistantFileHelper.ensureProjectRelative when saving into a project root. By adding a small rule there for markdown files, we change behavior globally and consistently for CodePlanResult, CodeEvaluationResult, ArtworkPromptResult, ArtworkDescriptionResult and SimpleTextResult.
- ImageResult overrides saveToDisk and writes to assets/generated; unaffected.

Edge cases handled
- README.md and SUMMARY.md remain at project root.
- If the file name already includes a folder (e.g., docs/report.md) we respect it (no forced move).
- If the file already targets _ai_planning_meta_files, we don’t duplicate the segment.
- Flutter/web/generic projects share this behavior because the routing happens before framework-specific resolution.

