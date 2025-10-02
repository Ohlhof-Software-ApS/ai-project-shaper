import 'package:flutter/material.dart';

import '../models/project_info.dart';
import '../services/project_service.dart';

/// A reusable list view that loads and displays projects.
///
/// Tapping an item will Navigator.pop the selected [ProjectInfo].
class ProjectsListView extends StatefulWidget {
  const ProjectsListView({
    super.key,
    required this.rootPath,
    this.title,
    this.scrollController,
    this.showHeader = true,
  });

  final String rootPath;
  final String? title;
  final ScrollController? scrollController;
  final bool showHeader;

  @override
  State<ProjectsListView> createState() => _ProjectsListViewState();
}

class _ProjectsListViewState extends State<ProjectsListView> {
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

  @override
  Widget build(BuildContext context) {
    final titleText = widget.title ?? 'Available Projects';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showHeader)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text(
              titleText,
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
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Failed to load projects', style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 8),
                        Text(
                          snapshot.error.toString(),
                          style: Theme.of(context).textTheme.bodySmall,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          onPressed: _refresh,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                );
              }

              final projects = snapshot.data ?? const <ProjectInfo>[];
              if (projects.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.inbox, size: 48),
                      const SizedBox(height: 8),
                      const Text('No projects found'),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: _refresh,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Refresh'),
                      )
                    ],
                  ),
                );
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
                    return ListTile(
                      leading: const Icon(Icons.folder),
                      title: Text(p.name),
                      subtitle: Text(
                        p.summaryPreview,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => Navigator.of(context).pop<ProjectInfo>(p),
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
