import 'package:ai_project_shaper/constants.dart';
import 'package:flutter/material.dart';

import '../pages/editor_file_picker_modal_page.dart';

class EditorFilePickerButton extends StatelessWidget {
  final void Function(List<String> files) onFilesPicked;
  final bool isGenerating;
  final String label;
  final IconData iconData;

  /// Optional maximum number of files that can be selected.
  /// - null => unlimited (default / legacy behavior)
  final int? maxSelectableFiles;

  /// When true, only files matching [allowedFileExtensions] are selectable.
  /// Defaults to false (legacy behavior).
  final bool onlyFromAllowedFileExtensions;

  /// Optional allowed file extensions (e.g. ['.dart', '.md']).
  /// Used only when [onlyFromAllowedFileExtensions] is true.
  final List<String>? allowedFileExtensions;

  const EditorFilePickerButton({
    super.key,
    required this.onFilesPicked,
    this.label = 'Pick Files to update',
    this.isGenerating = false,
    this.iconData = Icons.auto_awesome,
    this.maxSelectableFiles,
    this.onlyFromAllowedFileExtensions = false,
    this.allowedFileExtensions,
  });

  @override
  Widget build(BuildContext context) {
    return ElevatedButton.icon(
      onPressed: () async {
        final result = await EditorFilePickerModalPage.show(
          context,
          selectedProjectRoot: currentGlobalEditorRootPath,
          maxSelectableFiles: maxSelectableFiles,
          onlyFromAllowedFileExtensions: onlyFromAllowedFileExtensions,
          allowedFileExtensions: allowedFileExtensions,
        );
        if (result != null && result.isNotEmpty) {
          onFilesPicked(result);
        }
      },
      icon: isGenerating
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(iconData),
      label: Text(
        isGenerating ? 'Generating code…' : label,
      ),
    );
  }
}
//TODO Add an optional `bool pickDirectory = false` parameter to `EditorFilePickerButton` and pass it down into the `EditorFilePickerModalPage.show` call.
