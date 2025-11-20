# Applied tasks report

- Applied tasks: 1
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/code_assistant_page.dart
  - In Create Image button onPressed, prevent starting any job when the input is empty or contains only whitespace. Steps: - Read raw = _controller.text.trim(); after this, add an early guard: if (raw.isEmpty) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter a prompt.'))); return; } - After parsing (cap = ImageBatchInputParser.splitAndCap(raw)), add a second guard: if (cap.items.isEmpty) { // nothing to do (covers inputs like only separators or blank lines) return; } - Keep the rest of the logic unchanged: if items.length == 1 run the single-image flow; if >= 2 run the batch parent + child flows. This ensures empty or whitespace-only input does not start jobs, matching the acceptance criterion.
