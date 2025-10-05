import 'package:ai_project_shaper/random_widgets/project_modal_button/project_info.dart';
import 'package:flutter/material.dart';
import 'package:markdown_widget/config/all.dart';

import 'empty_view.dart';
import 'error_view.dart';
import 'expandable_project_tile.dart';

/// A reusable list view that loads and displays projects.
///
/// - Reads projects as folders under [rootPath].
/// - Displays the summary from `summary.md` if present.
/// - Use [onSelected] to react to taps (e.g. pop the modal with result).
/// - When used inside a DraggableScrollableSheet, pass [scrollController]
///   to ensure drag and list scrolling are coordinated.
class ProjectListView extends StatefulWidget {
  const ProjectListView({
    super.key,
    required this.rootPath,
    this.title,
    this.scrollController,
    this.showHeader = true,
    this.onSelected,
    this.selectedProjectPath,
  });

  final String rootPath;
  final String? title;
  final ScrollController? scrollController;
  final bool showHeader;
  final ValueChanged<ProjectInfo>? onSelected;
  final String? selectedProjectPath;

  @override
  State<ProjectListView> createState() => ProjectListViewState();
}

class ProjectListViewState extends State<ProjectListView> {
  late Future<List<ProjectInfo>> _future;

  @override
  void initState() {
    super.initState();
    _future = ProjectService.getProjectsWithSummaries(widget.rootPath);
  }

  Future<void> _refresh() async {
    setState(() {
      _future = ProjectService.getProjectsWithSummaries(widget.rootPath);
    });
    await _future;
  }

  List<Widget> _buildMarkdownWidgets(String data) => MarkdownGenerator().buildWidgets(data);

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showHeader)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text(
              widget.title ?? 'Select Project',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        Expanded(
          child: FutureBuilder<List<ProjectInfo>>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return ErrorView(
                  message: 'Failed to load projects',
                  details: snapshot.error.toString(),
                  onRetry: _refresh,
                );
              }

              final projects = snapshot.data ?? const <ProjectInfo>[];
              projects.removeWhere((p) => p.path.contains('_example'));
              if (projects.isEmpty) {
                return EmptyView(onRetry: _refresh);
              }

              return RefreshIndicator(
                onRefresh: _refresh,
                child: ListView.separated(
                  controller: widget.scrollController,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: projects.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final p = projects[index];
                    final md = (p.summaryMarkdown == null || p.summaryMarkdown!.trim().isEmpty)
                        ? 'No summary provided'
                        : p.summaryMarkdown!;
                    final widgets = _buildMarkdownWidgets(md);
                    final titleWidget =
                        widgets.isNotEmpty ? widgets.first : const Text('No summary provided');
                    final descWidgets = widgets.length > 1 ? widgets.sublist(1) : const <Widget>[];
                    final isSelected =
                        widget.selectedProjectPath != null && widget.selectedProjectPath == p.path;
                    final pathParts = p.path.split('/');
                    final penultimateFolder = pathParts[pathParts.length - 2];
                    final fileName = pathParts.last;
                    final relPath = '$penultimateFolder/$fileName';
                    return ExpandableProjectTile(
                      leading: const Icon(Icons.folder_open),
                      title: titleWidget,
                      relPath: relPath,
                      description: descWidgets,
                      isSelected: isSelected,
                      onTap: () => widget.onSelected?.call(p),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
