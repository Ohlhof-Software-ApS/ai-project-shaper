import 'package:ai_project_shaper/modules/git/data/git_service.dart';
import 'package:ai_project_shaper/modules/git/domain/git_models.dart';
import 'package:ai_project_shaper/modules/git/git_client.dart';
import 'package:ai_project_shaper/modules/git/ui/widgets/branch_list_view.dart';
import 'package:ai_project_shaper/modules/git/ui/widgets/commit_list_view.dart';
import 'package:ai_project_shaper/modules/git/ui/widgets/diff_view.dart';
import 'package:flutter/material.dart';

class GitToolPage extends StatefulWidget {
  final String rootPath;
  const GitToolPage({super.key, required this.rootPath});

  @override
  State<GitToolPage> createState() => _GitToolPageState();
}

class _GitToolPageState extends State<GitToolPage> {
  late GitService _service;
  List<GitBranch> _branches = [];
  List<GitCommit> _commits = [];
  List<GitFileDiff> _diffs = [];
  GitCommit? _selectedCommit;
  GitFileDiff? _selectedFile;
  String _selectedFileDiffContent = '';
  String _graphRaw = '';
  bool _showGraph = false;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _service = GitService(const GitClient());
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    try {
      final branches = await _service.getBranches(widget.rootPath);
      final commits = await _service.getCommitHistory(widget.rootPath);
      final graph = await _service.getGraphRaw(widget.rootPath);
      setState(() {
        _branches = branches;
        _commits = commits;
        _graphRaw = graph;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _onCommitSelected(GitCommit commit) async {
    setState(() => _selectedCommit = commit);
    final diffs = await _service.getDiffSummary(widget.rootPath, commit.hash);
    setState(() {
      _diffs = diffs;
      _selectedFile = null;
      _selectedFileDiffContent = '';
    });
  }

  Future<void> _onFileSelected(GitFileDiff file) async {
    setState(() => _selectedFile = file);
    if (_selectedCommit != null) {
      final content = await _service.getFileDiff(widget.rootPath, _selectedCommit!.hash, file.filePath);
      setState(() => _selectedFileDiffContent = content);
    }
  }

  Future<void> _onCreateBranch(GitCommit commit) async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create Branch'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Create a new branch from commit ${commit.shortHash}'),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              decoration: const InputDecoration(
                labelText: 'Branch Name',
                border: OutlineInputBorder(),
              ),
              autofocus: true,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: const Text('Create'),
          ),
        ],
      ),
    );

    if (name != null && name.isNotEmpty) {
      try {
        await _service.createBranchFromCommit(widget.rootPath, name, commit.hash);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Branch "$name" created')));
        }
        _refresh();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Git Tool'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _refresh),
          IconButton(
            icon: Icon(_showGraph ? Icons.list : Icons.auto_graph),
            tooltip: 'Toggle Graph',
            onPressed: () => setState(() => _showGraph = !_showGraph),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Row(
              children: [
                Expanded(
                  flex: 1,
                  child: BranchListView(
                    branches: _branches,
                    onBranchSelected: (b) async {
                      try {
                        await _service.checkout(widget.rootPath, b.name);
                        _refresh();
                      } catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Checkout failed: $e')));
                        }
                      }
                    },
                  ),
                ),
                const VerticalDivider(width: 1),
                Expanded(
                  flex: 2,
                  child: _showGraph
                      ? SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: SingleChildScrollView(
                            child: Padding(
                              padding: const EdgeInsets.all(8.0),
                              child: SelectableText(_graphRaw, style: const TextStyle(fontFamily: 'monospace')),
                            ),
                          ),
                        )
                      : CommitListView(
                          commits: _commits,
                          selectedCommit: _selectedCommit,
                          onCommitSelected: _onCommitSelected,
                          onCreateBranch: _onCreateBranch,
                        ),
                ),
                const VerticalDivider(width: 1),
                Expanded(
                  flex: 2,
                  child: DiffView(
                    diffs: _diffs,
                    selectedFile: _selectedFile,
                    onFileSelected: _onFileSelected,
                    diffContent: _selectedFileDiffContent,
                  ),
                ),
              ],
            ),
    );
  }
}
//TODO In `lib/modules/git/ui/git_tool_page.dart`, modify the main `Row` layout. Change the first child (Branch list) from `Expanded(flex: 1)` to a `SizedBox` with a fixed width of 240 pixels. Increase the flex values of the Commit list and Diff view to utilize the remaining space effectively.
//TODO In `lib/modules/git/ui/git_tool_page.dart`, modify the main `Row` layout. Change the first child (Branch list) from `Expanded(flex: 1)` to a `SizedBox` with a fixed width of 240 pixels. Increase the flex values of the Commit list and Diff view to utilize the remaining space effectively.
