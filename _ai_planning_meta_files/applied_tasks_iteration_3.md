# Applied tasks report

- Applied tasks: 2
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/code_assistant_page.dart
  - Branch default naming: change the blank-input fallback from using PersistantFileHelper.timestampYYYYMMddHHmmsss (microseconds) to the required yyyyMMddHHmmss format (seconds). Implement a small local formatter and use it when suffix is empty. Concrete changes in _AiCodeAssistantPageState (lib/modules/code_assistant_page/code_assistant_page.dart): - Add a private helper: ```dart String _timestampYmdHms(DateTime dt) { String two(int n) => n.toString().padLeft(2, '0'); return '${dt.year.toString().padLeft(4, '0')}' '${two(dt.month)}' '${two(dt.day)}' '${two(dt.hour)}' '${two(dt.minute)}' '${two(dt.second)}'; } ``` - In _sanitizeAiBranchName, replace the current default branch construction: ```dart if (suffix.isEmpty) { final ts = _timestampYmdHms(DateTime.now()); return 'ai/$ts'; } ``` - Keep the rest of the sanitization (lowercasing, replacing invalid chars with '-') unchanged so all inputs are silently converted to a safe branch name starting with ai/.
- lib/modules/git/git_summary_service.dart
  - Fix invalid string concatenation and strengthen guidance text in GitSummaryService for non-git folders and missing base commits. Concrete changes in lib/modules/git/git_summary_service.dart: - Replace the incorrect backslash-continued string assignment with valid adjacent literals (or +): ```dart final advice = 'This folder is not a git repository. ' 'Initialize git (git init) and create a working branch (e.g., ai/feature-xyz) with the Plan button, then re-run the summary.'; ``` - Ensure the missing-base-commit case also clearly advises to create an ai/ branch first (current code already does; keep or refine wording). - Keep the explicit line under "## Commits since base" when commitCount == '0': ```dart ..writeln(commitCount == '0' ? '\nNo commits since base' : '') ``` so the summary always states this explicitly, as required.
