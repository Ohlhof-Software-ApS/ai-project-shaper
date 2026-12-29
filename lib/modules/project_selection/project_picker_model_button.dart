import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/project_selection/project_info.dart';
import 'package:ai_project_shaper/modules/project_selection/project_list_page.dart';
import 'package:ai_project_shaper/modules/project_selection/project_list_view.dart';
import 'package:flutter/material.dart';

// Path to the AI projects root directory
const aiProjectsFolderpath = kAiProjectsFolderPath;

/// A button that opens a modal to pick a project from [rootPath].
///
/// - Mirrors the presentation options of AiShowfeaturesButton2.
/// - Reads projects as folders and their summaries from `summary.md`.
/// - When a project is chosen it updates local selection state and
///   calls [onProjectSelected].
class ProjectPickerButton extends StatefulWidget {
  const ProjectPickerButton({
    super.key,
    this.rootPath = aiProjectsFolderpath,
    this.title,
    this.initialSelectedProject,
    this.onProjectSelected,
  });

  /// Root path for the projects directories.
  final String rootPath;

  /// Optional title for the header/app bar depending on presentation.
  final String? title;

  /// Initial selection to highlight.
  final ProjectInfo? initialSelectedProject;

  /// Callback when a project is selected.
  final ValueChanged<ProjectInfo>? onProjectSelected;

  @override
  State<ProjectPickerButton> createState() => _ProjectPickerButtonState();
}

class _ProjectPickerButtonState extends State<ProjectPickerButton> {
  ProjectInfo? _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.initialSelectedProject;
  }

  Future<void> _openProjectPicker() async {
    final title = widget.title ?? 'Select Project';

    ProjectInfo? picked = await Navigator.of(context).push<ProjectInfo>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => ProjectListPage(
          rootPath: widget.rootPath,
          title: title,
          selectedProjectPath: currentGlobalEditorRootPath,
          onSelected: (p) => Navigator.of(context).pop(p),
        ),
      ),
    );

    if (picked != null) {
      setState(() => _selected = picked);
      widget.onProjectSelected?.call(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final root = currentGlobalEditorRootPath.trim();
    final label = root.isEmpty ? 'Pick Project' : 'Project: ${root.replaceAll('\\', '/').split('/').last}';
    return ElevatedButton.icon(
      icon: const Icon(Icons.change_circle_outlined),
      label: Text(label),
      onPressed: _openProjectPicker,
    );
  }
}
