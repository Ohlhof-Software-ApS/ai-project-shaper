# Applied tasks report

- Applied tasks: 2
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/code_assistant_page.dart
  - Add 'import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_snapshot_builder.dart';' to the imports section.
  - In `_AiCodeAssistantPageState`: 1. Add a boolean state variable `bool _grantProjectAccess = false;`. 2. In the `build` method, locate the `Expanded` widget containing the 'Ask Generic Assistant' button (bottom left of the input area). 3. Replace the `SizedBox(height: 8)` above the button with a `Row` containing a `Checkbox` (bound to `_grantProjectAccess`) and a `Text('Grant access to project')`. Ensure the text fits (e.g. Flexible/overflow). 4. Update the `onPressed` callback of the 'Ask Generic Assistant' button: - Make it `async`. - Capture `_controller.text.trim()` as the user input. - If `_grantProjectAccess` is true: - Show a `SnackBar` saying "Generating project snapshot...". - Call `await ProjectSnapshotBuilder.buildWholeCoreProjectFolderSnapshot(rootPath: currentGlobalEditorRootPath)` to get the code string. - Construct the new prompt: `'These are all the project\'s code files in a single string. Use it for additional context to answer the question : ' + userInput + '\n\n' + snapshot`. - Call `_startJob(JobType.generic, prompt)` with the (possibly enhanced) prompt.
