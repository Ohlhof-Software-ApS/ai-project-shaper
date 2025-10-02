import 'package:ai_project_shaper/ai_output/attempt_project_button_1/lib/random_widgets/project_.dart';
import 'package:flutter/material.dart';
import 'package:markdown_widget/config/all.dart';
import 'package:markdown_widget/widget/all.dart';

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
  State<ProjectListView> createState() => _ProjectListViewState();
}

class _ProjectListViewState extends State<ProjectListView> {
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

  Widget buildMarkdown({required String data, required int subListStartIndex, int? subListEndIndex}) =>
      Column(children: MarkdownGenerator().buildWidgets(data).sublist(subListStartIndex, subListEndIndex));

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
                return _ErrorView(
                  message: 'Failed to load projects',
                  details: snapshot.error.toString(),
                  onRetry: _refresh,
                );
              }

              final projects = snapshot.data ?? const <ProjectInfo>[];
              if (projects.isEmpty) {
                return _EmptyView(onRetry: _refresh);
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
                    final isSelected =
                        widget.selectedProjectPath != null && widget.selectedProjectPath == p.path;
//TODO subtitle is often too long. Needs to be rebuild to have some sort of expandable dropdown functionality where you can toggle to see the description/subtitle
                    return ListTile(
                      leading: const Icon(Icons.folder_open),
                      title: buildMarkdown(data: md, subListStartIndex: 0, subListEndIndex: 1),
                      subtitle: buildMarkdown(data: md, subListStartIndex: 1),
                      trailing: isSelected ? const Icon(Icons.check_circle, color: Colors.green) : null,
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

class ProjectListPage extends StatelessWidget {
  const ProjectListPage({
    super.key,
    required this.rootPath,
    this.title = 'Select Project',
    this.onSelected,
    this.selectedProjectPath,
  });

  final String rootPath;
  final String title;
  final ValueChanged<ProjectInfo>? onSelected;
  final String? selectedProjectPath;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: ProjectListView(
          rootPath: rootPath,
          title: title,
          showHeader: false,
          onSelected: onSelected,
          selectedProjectPath: selectedProjectPath,
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({
    required this.message,
    required this.details,
    required this.onRetry,
  });
  final String message;
  final String details;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              details,
              style: Theme.of(context).textTheme.bodySmall,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyView extends StatelessWidget {
  const _EmptyView({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.inbox, size: 48),
          const SizedBox(height: 8),
          const Text('No projects found'),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: const Text('Refresh'),
          )
        ],
      ),
    );
  }
}
