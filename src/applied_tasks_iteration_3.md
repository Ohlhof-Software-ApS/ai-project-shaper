# Applied tasks report

- Applied tasks: 3
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/code_assistant_page.dart
  - Wire GlobalJobStarter to the page’s job manager so sub-jobs (batch children) can be scheduled. In AiCodeAssistantPage, call GlobalJobStarter.instance.attach(_jobManager) in initState (after _jobManager is created) and GlobalJobStarter.instance.detach(_jobManager) in dispose. Verify that batch-created child jobs appear under the parent Image Batch in JobList.
  - Define and use the filename helper functions referenced by the batch flow. In AiCodeAssistantPage, add: - String _firstWords(String text, int maxWords) => text.split(RegExp(r"\s+")).where((s)=>s.trim().isNotEmpty).take(maxWords).join(' '); - String _slugFromText(String text) => PersistantFileHelper.toSnakeSlug(text); Then ensure single-flow and batch-flow generators use these helpers when assigning ImageResult.baseFileName from either item.name or the slug of the first words of the prompt.
  - Adjust the confirmation dialog copy to explicitly match the acceptance phrasing when truncation occurs. In the Create Image onPressed AlertDialog, replace the note string with: "Only the first ${ImageBatchInputParser.maxBatch} items will be processed; ${cap.truncatedCount} items were ignored."
