import 'package:ai_project_shaper/constants.dart';
import 'package:flutter/material.dart';

import 'modal_presentation.dart';
import 'widgets/features_list_view.dart';

// Path to the modules root directory on your machine
//  var projectRoot = '$currentGlobalEditorRootPath/modules/';

/// A small helper button to preview the list of detected modules.
///
/// Improvements over the previous version:
/// - Supports multiple presentation modes via [presentation].
/// - Defaults to a draggable bottom sheet which plays nicely with scrollables.
/// - Allows overriding the [rootPath] and optional [title].
class ShowModulesButton extends StatefulWidget {
  const ShowModulesButton({
    super.key,
    this.presentation = ModalPresentation.draggableBottomSheet,
    this.title,
  });

  /// How to present the modules list UI.
  final ModalPresentation presentation;

  /// Optional title for the header/app bar depending on presentation.
  final String? title;

  @override
  State<ShowModulesButton> createState() => _ShowModulesButtonState();
}

class _ShowModulesButtonState extends State<ShowModulesButton> {
  Future<void> _openModulesModal() async {
    final title = widget.title ?? 'Available Modules';

    switch (widget.presentation) {
      case ModalPresentation.bottomSheet:
        // A simple modal bottom sheet (fixed height ~80% of screen).
        await showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (_) => SafeArea(
            child: SizedBox(
              height: MediaQuery.of(context).size.height * 0.8,
              child: ModulesListView(
                rootPath: '$currentGlobalEditorRootPath/modules',
                title: title,
                showHeader: true,
              ),
            ),
          ),
        );
        break;

      case ModalPresentation.draggableBottomSheet:
        // A draggable bottom sheet that coordinates drag + inner scroll.
        await showModalBottomSheet(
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
                    padding: EdgeInsets.only(
                      bottom: media.viewInsets.bottom,
                    ),
                    child: ModulesListView(
                      rootPath: '$currentGlobalEditorRootPath/modules',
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
        // A centered dialog with constrained max size; good for desktop and web.
        await showDialog<void>(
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
                  child: ModulesListView(
                    rootPath: '$currentGlobalEditorRootPath/modules',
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
        // A full-screen page route with an AppBar.
        await Navigator.of(context).push(
          MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => ModulesListPage(
              rootPath: '$currentGlobalEditorRootPath/modules',
              title: title,
            ),
          ),
        );
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ElevatedButton.icon(
        icon: const Icon(Icons.list_alt),
        label: const Text('Show Modules'),
        onPressed: _openModulesModal,
      ),
    );
  }
}
