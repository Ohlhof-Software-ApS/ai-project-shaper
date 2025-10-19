//TODO like visuallizing TODOs also visualize //QUESTION comments the same way but visualize in a different color. Also visualize images by showing a small preview in the file tile.

import 'package:ai_project_shaper/constants.dart';
import 'package:flutter/material.dart';

import '../pages/editor_file_picker_modal_page.dart';

class EditorFilePickerButton extends StatelessWidget {
  final void Function(List<String> files) onFilesPicked;
  final bool isGenerating;
  final String label;
  final IconData iconData;

  const EditorFilePickerButton(
      {super.key,
      required this.onFilesPicked,
      this.label = 'Pick Files to update',
      this.isGenerating = false,
      this.iconData = Icons.auto_awesome});

  @override
  Widget build(BuildContext context) {
    return ElevatedButton.icon(
      onPressed: () async {
        final result =
            await EditorFilePickerModalPage.show(context, selectedProjectRoot: currentGlobalEditorRootPath);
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
