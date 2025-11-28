# Applied tasks report

- Applied tasks: 2
- Created files: 0

## Details by file
- lib/constants.dart
  - Add a public constant for the planning meta folder name so it can be reused across the codebase. Name it kPlanningMetaDir and set it to '_ai_planning_meta_files'. Place it near other constants for discoverability.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart
  - Modify PersistantFileHelper.ensureProjectRelative to route markdown files without an explicit folder into the new meta folder: - Detect markdown via extension (.md, .markdown, .mdown). - Exempt base names README.md and SUMMARY.md so they remain at project root. - If the provided path already contains a folder (contains '/'), respect it and do not rewrite. - If the provided path already starts with _ai_planning_meta_files/, leave it as-is. - Otherwise, return '_ai_planning_meta_files/<originalFileName>' as the project-relative path. Keep this check before the framework-specific (Flutter/web/generic) resolution so it applies uniformly. Ensure sanitized output and avoid duplicate leading segments with the existing sanitization/dedup helpers.
