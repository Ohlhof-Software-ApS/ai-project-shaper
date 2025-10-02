import 'package:flutter/material.dart';

import '../services/feature_service.d.dart';

/// A reusable list view that loads and displays modules.
///
/// When used inside a DraggableScrollableSheet, pass [scrollController]
/// to ensure drag and list scrolling are coordinated.
class ModulesListView extends StatefulWidget {
  const ModulesListView({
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
  State<ModulesListView> createState() => _ModulesListViewState();
}

class _ModulesListViewState extends State<ModulesListView> {
  late Future<List<ModuleInfo>> _future;

  @override
  void initState() {
    super.initState();
    _future = ModuleService.getModulesWithDescriptions(widget.rootPath);
  }

  Future<void> _refresh() async {
    setState(() {
      _future = ModuleService.getModulesWithDescriptions(widget.rootPath);
    });
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showHeader)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text(
              widget.title ?? 'Available Modules',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        Expanded(
          child: FutureBuilder<List<ModuleInfo>>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return _ErrorView(
                  message: 'Failed to load modules',
                  details: snapshot.error.toString(),
                  onRetry: _refresh,
                );
              }

              final modules = snapshot.data ?? const <ModuleInfo>[];
              if (modules.isEmpty) {
                return _EmptyView(onRetry: _refresh);
              }

              return RefreshIndicator(
                onRefresh: _refresh,
                child: ListView.separated(
                  controller: widget.scrollController,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: modules.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final f = modules[index];
                    final subtitle = (f.description == null || f.description!.trim().isEmpty)
                        ? 'No description provided'
                        : f.description!;
                    return ListTile(
                      leading: const Icon(Icons.folder),
                      title: Text(f.name),
                      subtitle: Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () {
                        // Placeholder for future interaction.
                      },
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

class ModulesListPage extends StatelessWidget {
  const ModulesListPage({
    super.key,
    required this.rootPath,
    this.title = 'Available Modules',
  });

  final String rootPath;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: ModulesListView(
          rootPath: rootPath,
          title: title,
          showHeader: false,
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
          const Text('No modules found'),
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
