import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/random_widgets/feature_modal_button/modal_presentation.dart';
import 'package:flutter/material.dart';

import '../models/project_info.dart';
import 'projects_list_page.dart';
import 'projects_list_view.dart';

/// Button that opens a modal to pick a project from [kAiProjectsFolderPath].
///
/// Mirrors the presentation styles used by AiShowfeaturesButton2.
class ProjectPickerButtonByAi2 extends StatefulWidget {
  const ProjectPickerButtonByAi2({
    super.key,
    this.presentation = ModalPresentation.draggableBottomSheet,
    this.rootPath = kAiProjectsFolderPath,
    this.initialSelected,
    this.onProjectSelected,
    this.label,
  });

  /// How to present the picker UI.
  final ModalPresentation presentation;

  /// Root path containing all projects.
  final String rootPath;

  /// Initially selected project.
  final ProjectInfo? initialSelected;

  /// Optional callback invoked when a project is selected.
  final ValueChanged<ProjectInfo>? onProjectSelected;

  /// Optional label for the button; defaults to icon-only if null.
  final String? label;

  @override
  State<ProjectPickerButtonByAi2> createState() => _ProjectPickerButtonByAi2State();
}

class _ProjectPickerButtonByAi2State extends State<ProjectPickerButtonByAi2> {
  ProjectInfo? _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.initialSelected;
  }

  @override
  void didUpdateWidget(covariant ProjectPickerButtonByAi2 oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialSelected != widget.initialSelected) {
      _selected = widget.initialSelected;
    }
  }

  Future<void> _openPicker() async {
    final title = 'Pick a Project';
    ProjectInfo? picked;

    switch (widget.presentation) {
      case ModalPresentation.bottomSheet:
        picked = await showModalBottomSheet<ProjectInfo>(
          context: context,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (_) => SafeArea(
            child: SizedBox(
              height: MediaQuery.of(context).size.height * 0.8,
              child: ProjectsListView(
                rootPath: widget.rootPath,
                title: title,
                showHeader: true,
              ),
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
                    child: ProjectsListView(
                      rootPath: widget.rootPath,
                      title: title,
                      scrollController: scrollController,
                      showHeader: true,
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
                  child: ProjectsListView(
                    rootPath: widget.rootPath,
                    title: title,
                    showHeader: true,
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
            builder: (_) => ProjectsListPage(
              rootPath: widget.rootPath,
              title: title,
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
    final tooltip = _selected == null ? 'Pick a project' : 'Selected: ${_selected!.name}';

    if (widget.label != null) {
      return ElevatedButton.icon(
        onPressed: _openPicker,
        icon: const Icon(Icons.change_circle_outlined),
        label: Text(widget.label!),
      );
    }

    return IconButton.filledTonal(
      onPressed: _openPicker,
      tooltip: tooltip,
      icon: const Icon(Icons.change_circle_outlined),
    );
  }
}
