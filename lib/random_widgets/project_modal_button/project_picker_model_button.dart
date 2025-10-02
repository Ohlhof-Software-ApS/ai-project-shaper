// import 'package:ai_project_shaper/ai_output/attempt_project_button_1/_/internal/ai_project_shaper.dart';
// import 'package:ai_project_shaper/ai_output/attempt_project_button_1/lib/random_widgets/project_.dart';
import 'package:ai_project_shaper/ai_output/attempt_project_button_1/lib/random_widgets/project_.dart';
import 'package:ai_project_shaper/ai_output/test_project_button/project_list_page.dart';
import 'package:ai_project_shaper/ai_output/test_project_button/project_list_view.dart';
import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/random_widgets/feature_modal_button/modal_presentation.dart';
import 'package:flutter/material.dart';

// Path to the AI projects root directory
const aiProjectsFolderpath = kAiProjectsFolderPath;

/// A button that opens a modal to pick a project from [rootPath].
///
/// - Mirrors the presentation options of AiShowfeaturesButton2.
/// - Reads projects as folders and their summaries from `summary.md`.
/// - When a project is chosen it updates local selection state and
///   calls [onProjectSelected].
class ProjectPickerButtonByAi1 extends StatefulWidget {
  const ProjectPickerButtonByAi1({
    super.key,
    this.presentation = ModalPresentation.draggableBottomSheet,
    this.rootPath = aiProjectsFolderpath,
    this.title,
    this.initialSelectedProject,
    this.onProjectSelected,
  });

  /// How to present the project list UI.
  final ModalPresentation presentation;

  /// Root path for the projects directories.
  final String rootPath;

  /// Optional title for the header/app bar depending on presentation.
  final String? title;

  /// Initial selection to highlight.
  final ProjectInfo? initialSelectedProject;

  /// Callback when a project is selected.
  final ValueChanged<ProjectInfo>? onProjectSelected;

  @override
  State<ProjectPickerButtonByAi1> createState() => _ProjectPickerButtonByAi1State();
}

class _ProjectPickerButtonByAi1State extends State<ProjectPickerButtonByAi1> {
  ProjectInfo? _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.initialSelectedProject;
  }

  Future<void> _openProjectPicker() async {
    final title = widget.title ?? 'Select Project';

    Future<ProjectInfo?> openSheet(Widget child) {
      return showModalBottomSheet<ProjectInfo>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => SafeArea(child: child),
      );
    }

    ProjectInfo? picked;

    switch (widget.presentation) {
      case ModalPresentation.bottomSheet:
        picked = await openSheet(
          SizedBox(
            height: MediaQuery.of(context).size.height * 0.8,
            child: ProjectListView(
              rootPath: widget.rootPath,
              title: title,
              showHeader: true,
              selectedProjectPath: _selected?.path,
              onSelected: (p) => Navigator.of(context).pop(p),
            ),
          ),
        );
        break;

      case ModalPresentation.draggableBottomSheet:
        picked = await showModalBottomSheet<ProjectInfo>(
          context: context,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (ctx) {
            final media = MediaQuery.of(ctx);
            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.8,
              minChildSize: 0.4,
              maxChildSize: 0.95,
              builder: (context, scrollController) => Material(
                color: Theme.of(context).colorScheme.surface,
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
                    child: ProjectListView(
                      rootPath: widget.rootPath,
                      title: title,
                      scrollController: scrollController,
                      showHeader: true,
                      selectedProjectPath: _selected?.path,
                      onSelected: (p) => Navigator.of(context).pop(p),
                    ),
                  ),
                ),
              ),
            );
          },
        );
        break;

      case ModalPresentation.dialog:
        picked = await showDialog<ProjectInfo>(
          context: context,
          barrierDismissible: true,
          builder: (ctx) {
            final size = MediaQuery.of(ctx).size;
            return Dialog(
              insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 720,
                  maxHeight: size.height * 0.9,
                ),
                child: SafeArea(
                  child: ProjectListView(
                    rootPath: widget.rootPath,
                    title: title,
                    showHeader: true,
                    selectedProjectPath: _selected?.path,
                    onSelected: (p) => Navigator.of(ctx).pop(p),
                  ),
                ),
              ),
            );
          },
        );
        break;

      case ModalPresentation.fullScreen:
        picked = await Navigator.of(context).push<ProjectInfo>(
          MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => ProjectListPage(
              rootPath: widget.rootPath,
              title: title,
              selectedProjectPath: _selected?.path,
              onSelected: (p) => Navigator.of(context).pop(p),
            ),
          ),
        );
        break;
    }

    if (picked != null) {
      setState(() => _selected = picked);
      widget.onProjectSelected?.call(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = _selected == null ? 'Pick Project' : 'Project: ${_selected!.name}';
    return ElevatedButton.icon(
      icon: const Icon(Icons.change_circle_outlined),
      label: Text(label),
      onPressed: _openProjectPicker,
    );
  }
}
