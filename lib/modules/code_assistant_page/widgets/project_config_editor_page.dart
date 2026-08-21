import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:flutter/material.dart';

class ProjectConfigEditorPage extends StatefulWidget {
  final String projectRootPath;

  const ProjectConfigEditorPage({
    super.key,
    required this.projectRootPath,
  });

  static Future<bool?> show(
    BuildContext context, {
    required String projectRootPath,
    String? scopeFolderPath,
  }) {
    return Navigator.of(context).push<bool>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => ProjectConfigEditorPage(
          projectRootPath: projectRootPath,
        ),
      ),
    );
  }

  @override
  State<ProjectConfigEditorPage> createState() => _ProjectConfigEditorPageState();
}

enum _ConfigSourceType { root, override }

class _ConfigSource {
  final String id;
  final _ConfigSourceType type;
  final String filePath;
  final String label;

  const _ConfigSource({
    required this.id,
    required this.type,
    required this.filePath,
    required this.label,
  });
}

/// WP5/WP7: editable state for one structured scope entry.
class _ScopeRow {
  final TextEditingController pathController;

  /// WP7: comma-separated exact file names (e.g. "Dockerfile, .gitignore").
  final TextEditingController fileNamesController;

  String? project; // null => local (this project)
  bool readOnly;

  /// WP7: per-scope extension override parsed from JSON. Not editable in the
  /// UI yet — preserved on save so editor round-trips don't lose it.
  List<String>? scopeExtensions;

  _ScopeRow({
    required this.pathController,
    required this.fileNamesController,
    this.project,
    this.readOnly = false,
    this.scopeExtensions,
  });

  void dispose() {
    pathController.dispose();
    fileNamesController.dispose();
  }
}

class _ProjectConfigEditorPageState extends State<ProjectConfigEditorPage> {
  static const List<String> _commonProjectKinds = <String>[
    'Flutter',
    'iOS SwiftUI',
    'Android Kotlin',
    'React',
    'Next.js',
    'Vue',
    'Angular',
    'Node.js API',
    'ASP .NET CORE',
    'Spring Boot',
    'Java Bootstrap',
    'Python FastAPI',
    'Go API',
    'Other',
  ];

  static const String _rootSourceId = '__root_source__';

  static const List<String> _commonExtensions = <String>[
    '.dart',
    '.swift',
    '.kt',
    '.java',
    '.xml',
    '.gradle',
    '.m',
    '.mm',
    '.h',
    '.cpp',
    '.c',
    '.js',
    '.jsx',
    '.ts',
    '.tsx',
    '.html',
    '.css',
    '.scss',
    '.json',
    '.yaml',
    '.yml',
    '.md',
    '.sql',
  ];

  final TextEditingController _projectNameController = TextEditingController();
  final TextEditingController _additionalInstructionsController = TextEditingController();
  final TextEditingController _customExtensionController = TextEditingController();

  /// WP5: structured scope rows (replaces plain string controllers).
  final List<_ScopeRow> _scopeRows = [];

  /// WP5: sibling project folder names under the workspace root.
  List<String> _siblingProjects = const <String>[];

  final TextEditingController _overrideInstructionsController = TextEditingController();
  final TextEditingController _overrideCustomExtensionController = TextEditingController();

  bool _loading = true;
  bool _saving = false;

  ResolvedProjectConfig? _resolved;

  List<String> _projectKindOptions = List<String>.from(_commonProjectKinds);
  String _selectedProjectKind = _commonProjectKinds.first;

  final Set<String> _selectedRootExtensions = <String>{};
  final Set<String> _selectedOverrideExtensions = <String>{};

  bool _overrideAdditionalAiInstructions = false;
  bool _overrideAllowedFileExtensions = false;

  List<_ConfigSource> _sources = const <_ConfigSource>[];
  String _selectedSourceId = _rootSourceId;

  final Map<String, ProjectConfigOverride> _loadedOverrideByPath = <String, ProjectConfigOverride>{};

  @override
  void initState() {
    super.initState();
    _loadConfig();
  }

  @override
  void dispose() {
    _projectNameController.dispose();
    _additionalInstructionsController.dispose();
    _customExtensionController.dispose();
    for (final row in _scopeRows) {
      row.dispose();
    }
    _overrideInstructionsController.dispose();
    _overrideCustomExtensionController.dispose();
    super.dispose();
  }

  Future<void> _loadConfig({String? preferredSourceId}) async {
    setState(() => _loading = true);

    try {
      final resolved = await ProjectConfigProvider.getEffectiveResolvedConfig(
        widget.projectRootPath,
      );

      final rootCfg = resolved.rootConfig;

      _projectNameController.text = (rootCfg.projectName ?? '').trim();
      _selectedProjectKind = (rootCfg.projectKind ?? '').trim().isEmpty
          ? _commonProjectKinds.first
          : rootCfg.projectKind!.trim();
      _additionalInstructionsController.text = rootCfg.additionalAiInstructions ?? '';

      _projectKindOptions = List<String>.from(_commonProjectKinds);
      if (!_projectKindOptions.contains(_selectedProjectKind)) {
        _projectKindOptions.insert(0, _selectedProjectKind);
      }

      // WP5: build structured scope rows from parsed entries.
      for (final row in _scopeRows) {
        row.dispose();
      }
      _scopeRows.clear();
      for (final entry in rootCfg.scopeEntries) {
        _scopeRows.add(
          _ScopeRow(
            pathController: TextEditingController(text: entry.path),
            fileNamesController: TextEditingController(text: entry.allowedFileNames.join(', ')),
            project: entry.project,
            readOnly: entry.readOnly,
            scopeExtensions: entry.allowedFileExtensions,
          ),
        );
      }

      _siblingProjects = await _loadSiblingProjects();

      _selectedRootExtensions
        ..clear()
        ..addAll(_normalizeExtensions(rootCfg.allowedFileExtensions));

      final sources = <_ConfigSource>[
        _ConfigSource(
          id: _rootSourceId,
          type: _ConfigSourceType.root,
          filePath: resolved.rootConfigPath,
          label: 'Root config',
        ),
      ];

      final overridePaths = resolved.editableOverrideSourcePaths;
      for (final path in overridePaths) {
        sources.add(
          _ConfigSource(
            id: path,
            type: _ConfigSourceType.override,
            filePath: path,
            label: 'Override (${_relativePath(path)})',
          ),
        );
      }

      _loadedOverrideByPath.clear();
      for (final src in sources.where((s) => s.type == _ConfigSourceType.override)) {
        final folderPath = _parentPath(src.filePath);
        final cfg = await ProjectConfigOverride.loadForFolder(folderPath) ?? ProjectConfigOverride.empty();
        _loadedOverrideByPath[src.filePath] = cfg;
      }

      final selectedSourceId = _chooseSelectedSourceId(
        sources: sources,
        nearestOverridePath: resolved.nearestFoundOverridePath,
        preferredSourceId: preferredSourceId,
      );

      _resolved = resolved;
      _sources = sources;
      _selectedSourceId = selectedSourceId;

      _loadSelectedOverrideStateIfNeeded();
    } catch (e) {
      _showSnack('Failed to load config: $e');
    }

    if (!mounted) return;
    setState(() => _loading = false);
  }

  /// WP5: sibling projects directly under the workspace root, excluding the
  /// anchor project itself, hidden folders and the workspace meta folder.
  Future<List<String>> _loadSiblingProjects() async {
    final out = <String>[];

    try {
      final dir = Directory(kAiProjectsFolderPath);
      if (!await dir.exists()) return out;

      final anchorName = _basenameOf(widget.projectRootPath);

      await for (final entity in dir.list(recursive: false, followLinks: false)) {
        if (entity is! Directory) continue;

        final name = _basenameOf(entity.path);
        if (name.isEmpty) continue;
        if (name.startsWith('.')) continue;
        if (name == kPlanningMetaDir) continue;
        if (name == anchorName) continue;

        out.add(name);
      }

      out.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    } catch (_) {
      // Best-effort listing; cross-project validation happens at resolve time.
    }

    return out;
  }

  String _chooseSelectedSourceId({
    required List<_ConfigSource> sources,
    required String? nearestOverridePath,
    String? preferredSourceId,
  }) {
    String selectedSourceId = _rootSourceId;

    final preferred = (preferredSourceId ?? '').trim();
    if (preferred.isNotEmpty) {
      final match = _findSourceByPath(sources, preferred);
      if (match != null) {
        return match.id;
      }
    }

    final current = _selectedSourceId.trim();
    if (current.isNotEmpty) {
      final byCurrentId = sources.where((s) => s.id == current).toList(growable: false);
      if (byCurrentId.isNotEmpty) {
        return byCurrentId.first.id;
      }
    }

    final nearest = (nearestOverridePath ?? '').trim();
    if (nearest.isNotEmpty) {
      final byNearest = _findSourceByPath(sources, nearest);
      if (byNearest != null) {
        return byNearest.id;
      }
    }

    if (sources.isNotEmpty) {
      final root = sources.where((s) => s.id == _rootSourceId).toList(growable: false);
      if (root.isNotEmpty) {
        selectedSourceId = root.first.id;
      } else {
        selectedSourceId = sources.first.id;
      }
    }

    return selectedSourceId;
  }

  _ConfigSource? _findSourceByPath(List<_ConfigSource> sources, String path) {
    for (final src in sources) {
      if (_samePath(src.id, path) || _samePath(src.filePath, path)) {
        return src;
      }
    }
    return null;
  }

  void _loadSelectedOverrideStateIfNeeded() {
    final src = _selectedSource;
    if (src == null || src.type != _ConfigSourceType.override) return;

    final cfg = _loadedOverrideByPath[src.filePath] ?? ProjectConfigOverride.empty();

    _overrideAdditionalAiInstructions = cfg.overrideAdditionalAiInstructions;
    _overrideInstructionsController.text = cfg.additionalAiInstructions;

    _overrideAllowedFileExtensions = cfg.overrideAllowedFileExtensions;
    _selectedOverrideExtensions
      ..clear()
      ..addAll(_normalizeExtensions(cfg.allowedFileExtensions));
  }

  _ConfigSource? get _selectedSource {
    for (final src in _sources) {
      if (src.id == _selectedSourceId) return src;
    }
    return _sources.isEmpty ? null : _sources.first;
  }

  bool get _isRootMode => _selectedSource?.type != _ConfigSourceType.override;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Project Config Editor'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildActiveConfigSelectionCard(context),
                  const SizedBox(height: 12),
                  if (_resolved != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text('Active Config: ${_resolved!.configName}',
                          style: Theme.of(context).textTheme.headlineSmall),
                    ),
                  _buildEffectivePreviewCard(context),
                  const SizedBox(height: 12),
                  if (_sources.length > 1) ...[
                    _buildSourceSwitcherCard(context),
                    const SizedBox(height: 12),
                  ],
                  _buildEditingFileCard(context),
                  const SizedBox(height: 12),
                  if (_isRootMode) ...[
                    _buildRootEditor(context),
                  ] else ...[
                    _buildOverrideEditor(context),
                  ],
                  const SizedBox(height: 80),
                ],
              ),
            ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _saving ? null : () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton(
                onPressed: _saving ? null : _saveAndClose,
                child: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Save & Close'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveConfigSelectionCard(BuildContext context) {
    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Active Config Selection', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            FutureBuilder<List<ProjectConfigDescriptor>>(
              future: ProjectConfigProvider.listAvailableConfigs(widget.projectRootPath),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Text('Error: ${snapshot.error}', style: const TextStyle(color: Colors.red));
                }
                final configs = snapshot.data ?? [];
                if (configs.isEmpty) return const Text('No configs available.');

                final active = configs.firstWhere((c) => c.isActive, orElse: () => configs.first);

                return Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: active.name,
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                          labelText: 'Select Config',
                        ),
                        items: configs
                            .map((c) => DropdownMenuItem<String>(
                                  value: c.name,
                                  child: Text(c.name),
                                ))
                            .toList(),
                        onChanged: (val) async {
                          if (val != null && val != active.name) {
                            try {
                              await ProjectConfigProvider.setActiveConfigForRoot(widget.projectRootPath, val);
                              _loadConfig();
                            } catch (e) {
                              _showSnack(e.toString());
                            }
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      icon: const Icon(Icons.add),
                      label: const Text('Create New Config'),
                      onPressed: () async {
                        final ctrl = TextEditingController();
                        final name = await showDialog<String>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Create New Config'),
                            content: TextField(
                              controller: ctrl,
                              decoration: const InputDecoration(labelText: 'Config Name'),
                              autofocus: true,
                              onSubmitted: (val) => Navigator.pop(ctx, val.trim()),
                            ),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                              ElevatedButton(
                                  onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
                                  child: const Text('Create')),
                            ],
                          ),
                        );

                        if (name != null && name.isNotEmpty) {
                          try {
                            await ProjectConfigProvider.createNamedConfigFromDefault(
                                widget.projectRootPath, name);
                            _loadConfig();
                          } catch (e) {
                            _showSnack(e.toString());
                          }
                        }
                      },
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEffectivePreviewCard(BuildContext context) {
    final resolved = _resolved;
    if (resolved == null) return const SizedBox.shrink();

    final mergedExt = List<String>.from(resolved.effectiveAllowedFileExtensions)..sort();
    final effectiveAdditional = resolved.effectiveAdditionalAiInstructions.trim();

    final scopeLabels = resolved.rootConfig.scopeEntries.map(_scopeEntryLabel).toList(growable: false);
    final hasCross = resolved.rootConfig.scopeEntries.any((e) => e.isCrossProject);

    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Merged Effective Config', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text('projectName: ${resolved.projectName.isEmpty ? '(empty)' : resolved.projectName}'),
            Text('projectKind: ${resolved.projectKind.isEmpty ? '(empty)' : resolved.projectKind}'),
            Text('workspace mode: ${hasCross ? 'YES (cross-project scopes present)' : 'no'}'),
            const SizedBox(height: 6),
            Text('Scopes (${scopeLabels.length}):', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: scopeLabels
                  .map(
                    (s) => Chip(
                      label: Text(s),
                      visualDensity: VisualDensity.compact,
                    ),
                  )
                  .toList(growable: false),
            ),
            const SizedBox(height: 8),
            Text(
              'additionalAiInstructions source: ${_relativePath(resolved.additionalAiInstructionsSourcePath)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 6),
            Text(
              'Effective additionalAiInstructions (read-only)',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.25),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
              ),
              child: SelectableText(
                effectiveAdditional.isEmpty ? '(empty)' : effectiveAdditional,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'allowedFileExtensions source: ${_relativePath(resolved.allowedFileExtensionsSourcePath)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 6),
            Text(
              'Effective allowedFileExtensions (read-only)',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 6),
            if (mergedExt.isEmpty)
              Text(
                '(none configured)',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic),
              )
            else
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: mergedExt
                    .map(
                      (e) => Chip(
                        label: Text(e),
                        visualDensity: VisualDensity.compact,
                      ),
                    )
                    .toList(growable: false),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSourceSwitcherCard(BuildContext context) {
    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Edit Source', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              value: _selectedSourceId,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: 'Choose source file to edit',
              ),
              items: _sources
                  .map((src) => DropdownMenuItem<String>(
                        value: src.id,
                        child: Text(src.label),
                      ))
                  .toList(growable: false),
              onChanged: (value) {
                if (value == null) return;
                setState(() {
                  _selectedSourceId = value;
                  _loadSelectedOverrideStateIfNeeded();
                });
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEditingFileCard(BuildContext context) {
    final src = _selectedSource;
    if (src == null) return const SizedBox.shrink();

    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Currently editing', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              src.type == _ConfigSourceType.root ? 'Root source' : 'Override source',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 4),
            SelectableText(
              'editing file: ${_relativePath(src.filePath)}',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRootEditor(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          elevation: 1,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Root Config Fields', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                TextField(
                  controller: _projectNameController,
                  decoration: const InputDecoration(
                    labelText: 'projectName',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _selectedProjectKind,
                  items: _projectKindOptions
                      .map((kind) => DropdownMenuItem<String>(
                            value: kind,
                            child: Text(kind),
                          ))
                      .toList(growable: false),
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() => _selectedProjectKind = value);
                  },
                  decoration: const InputDecoration(
                    labelText: 'projectKind',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        _buildScopeEntriesCard(context),
        const SizedBox(height: 12),
        Card(
          elevation: 1,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Root overridable values', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                TextField(
                  controller: _additionalInstructionsController,
                  maxLines: 8,
                  decoration: const InputDecoration(
                    labelText: 'additionalAiInstructions',
                    alignLabelWithHint: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                _buildExtensionEditor(
                  title: 'allowedFileExtensions',
                  selected: _selectedRootExtensions,
                  customController: _customExtensionController,
                  onAddCustom: () => _addCustomExtension(
                    selectedSet: _selectedRootExtensions,
                    controller: _customExtensionController,
                  ),
                  enabled: true,
                  onToggle: (ext, selected) {
                    setState(() {
                      if (selected) {
                        _selectedRootExtensions.add(ext);
                      } else {
                        _selectedRootExtensions.remove(ext);
                      }
                    });
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// WP5/WP7: structured scope entry editor.
  Widget _buildScopeEntriesCard(BuildContext context) {
    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('coreProjectFolderNames (scopes)', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              'Local scopes are writable by default. Cross-project scopes reference a sibling '
              'project under the workspace folder and default to READ-ONLY (context only). '
              'Empty path = whole project (local: read-only required). '
              'Allowed file names attach exact-name files (e.g. Dockerfile) in addition to '
              'extensions; dot-named files (.gitignore) are always read-only context.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _scopeRows.length,
              separatorBuilder: (_, __) => const Divider(height: 24),
              itemBuilder: (context, index) => _buildScopeRowEditor(context, index),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: ElevatedButton.icon(
                onPressed: () {
                  setState(() {
                    _scopeRows.add(
                      _ScopeRow(
                        pathController: TextEditingController(text: ''),
                        fileNamesController: TextEditingController(text: ''),
                      ),
                    );
                  });
                },
                icon: const Icon(Icons.add),
                label: const Text('Add Scope'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildScopeRowEditor(BuildContext context, int index) {
    final row = _scopeRows[index];

    final projectValues = <String?>{null, ..._siblingProjects};
    if (row.project != null) {
      projectValues.add(row.project);
    }
    final items = projectValues.toList(growable: false);

    final isCross = row.project != null;
    final hasScopeExtOverride = row.scopeExtensions != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: 220,
              child: DropdownButtonFormField<String?>(
                value: row.project,
                isDense: true,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Owner project',
                  border: OutlineInputBorder(),
                ),
                items: items
                    .map((p) => DropdownMenuItem<String?>(
                          value: p,
                          child: Text(p ?? '(this project)', overflow: TextOverflow.ellipsis),
                        ))
                    .toList(growable: false),
                onChanged: (value) {
                  setState(() {
                    final wasCross = row.project != null;
                    row.project = value;
                    final nowCross = value != null;

                    if (!wasCross && nowCross) row.readOnly = true;
                    if (wasCross && !nowCross) row.readOnly = false;
                  });
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: row.pathController,
                decoration: InputDecoration(
                  labelText: isCross
                      ? 'Path inside ${row.project} (empty = whole project)'
                      : 'Path (e.g. lib; empty = whole project, RO only)',
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Tooltip(
              message: 'Read-only: attached as AI context, never written, ignored by git lifecycle.',
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Checkbox(
                    value: row.readOnly,
                    onChanged: (v) => setState(() => row.readOnly = v ?? row.readOnly),
                  ),
                  const Text('RO'),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.delete, color: Colors.red),
              tooltip: 'Remove scope',
              onPressed: () {
                if (_scopeRows.length > 1) {
                  setState(() {
                    _scopeRows[index].dispose();
                    _scopeRows.removeAt(index);
                  });
                } else {
                  _showSnack('You must have at least one scope entry.');
                }
              },
            ),
          ],
        ),
        const SizedBox(height: 6),
        TextField(
          controller: row.fileNamesController,
          decoration: InputDecoration(
            labelText:
                'Allowed file names (comma-separated, e.g. Dockerfile, docker-compose.yml, .gitignore)',
            helperText: hasScopeExtOverride
                ? 'This scope has a per-scope extension override in JSON: '
                    '${row.scopeExtensions!.isEmpty ? '(names-only, no extensions)' : row.scopeExtensions!.join(', ')} — preserved on save.'
                : 'Dot-named files are always read-only context.',
            border: const OutlineInputBorder(),
            isDense: true,
          ),
        ),
      ],
    );
  }

  Widget _buildOverrideEditor(BuildContext context) {
    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Override Source Fields', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            CheckboxListTile(
              value: _overrideAdditionalAiInstructions,
              title: const Text('overrideAdditionalAiInstructions'),
              subtitle: const Text('When enabled, this source replaces root additional instructions.'),
              controlAffinity: ListTileControlAffinity.leading,
              onChanged: (v) {
                setState(() => _overrideAdditionalAiInstructions = v ?? false);
              },
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _overrideInstructionsController,
              enabled: _overrideAdditionalAiInstructions,
              maxLines: 6,
              decoration: const InputDecoration(
                labelText: 'additionalAiInstructions (override value)',
                border: OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 12),
            CheckboxListTile(
              value: _overrideAllowedFileExtensions,
              title: const Text('overrideAllowedFileExtensions'),
              subtitle: const Text('When enabled, this source replaces root allowed extensions.'),
              controlAffinity: ListTileControlAffinity.leading,
              onChanged: (v) {
                setState(() => _overrideAllowedFileExtensions = v ?? false);
              },
            ),
            const SizedBox(height: 8),
            _buildExtensionEditor(
              title: 'allowedFileExtensions (override value)',
              selected: _selectedOverrideExtensions,
              customController: _overrideCustomExtensionController,
              onAddCustom: () => _addCustomExtension(
                selectedSet: _selectedOverrideExtensions,
                controller: _overrideCustomExtensionController,
              ),
              enabled: _overrideAllowedFileExtensions,
              onToggle: (ext, selected) {
                setState(() {
                  if (selected) {
                    _selectedOverrideExtensions.add(ext);
                  } else {
                    _selectedOverrideExtensions.remove(ext);
                  }
                });
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExtensionEditor({
    required String title,
    required Set<String> selected,
    required TextEditingController customController,
    required VoidCallback onAddCustom,
    required bool enabled,
    required void Function(String ext, bool selected) onToggle,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _commonExtensions.map((ext) {
            final isSelected = selected.contains(ext);
            return FilterChip(
              selected: isSelected,
              label: Text(ext),
              onSelected: enabled ? (v) => onToggle(ext, v) : null,
            );
          }).toList(growable: false),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: customController,
                enabled: enabled,
                decoration: const InputDecoration(
                  labelText: 'Add custom extension (e.g. .graphql)',
                  border: OutlineInputBorder(),
                ),
                onSubmitted: (_) {
                  if (enabled) onAddCustom();
                },
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: enabled ? onAddCustom : null,
              child: const Text('Add'),
            ),
          ],
        ),
      ],
    );
  }

  void _addCustomExtension({
    required Set<String> selectedSet,
    required TextEditingController controller,
  }) {
    final raw = controller.text.trim();
    if (raw.isEmpty) {
      _showSnack('Please enter an extension like ".dart".');
      return;
    }

    var normalized = raw.toLowerCase();
    if (!normalized.startsWith('.')) normalized = '.$normalized';

    if (selectedSet.contains(normalized)) {
      _showSnack('Extension "$normalized" is already selected.');
      return;
    }

    setState(() {
      selectedSet.add(normalized);
      controller.clear();
    });
  }

  Future<void> _saveAndClose() async {
    final src = _selectedSource;
    if (src == null) {
      _showSnack('No source selected.');
      return;
    }

    setState(() => _saving = true);

    try {
      if (src.type == _ConfigSourceType.root) {
        await _saveRootConfig();
      } else {
        await _saveOverrideConfig(src.filePath);
      }

      // Validate and reload the active config snapshot after saving.
      // Fail-loud for invalid config/override state (including invalid
      // cross-project references) before closing the editor.
      await ProjectConfigProvider.resolveActiveConfigSnapshot(widget.projectRootPath);

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      _showSnack('Failed to save config: $e');
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _saveRootConfig() async {
    if (_scopeRows.isEmpty) {
      throw Exception('Please add at least one scope entry.');
    }

    if (_selectedRootExtensions.isEmpty) {
      throw Exception('Please select at least one allowed file extension for root config.');
    }

    // Validate each row via the canonical parser and serialize via
    // ScopeEntry.toSerializable():
    // - plain local writable  -> compact string (legacy-identical JSON)
    // - cross-project         -> compact "@..."/"@rw:..." string
    // - WP7 fields / local RO -> object form
    final serializedScopes = <dynamic>[];
    final seenKeys = <String>{};
    var hasWritable = false;

    for (final row in _scopeRows) {
      final names = row.fileNamesController.text
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList(growable: false);

      final map = <String, dynamic>{
        'path': row.pathController.text.trim(),
        if ((row.project ?? '').trim().isNotEmpty) 'project': row.project!.trim(),
        'readOnly': row.readOnly,
        if (names.isNotEmpty) 'allowedFileNames': names,
        if (row.scopeExtensions != null) 'allowedFileExtensions': row.scopeExtensions,
      };

      // Throws ProjectConfigException with a precise message on invalid input.
      final entry = ScopeEntry.parse(map);

      if (!seenKeys.add(entry.dedupeKey)) {
        throw Exception('Duplicate scope entry: ${_scopeEntryLabel(entry)}');
      }

      if (!entry.readOnly) hasWritable = true;

      serializedScopes.add(entry.toSerializable());
    }

    if (!hasWritable) {
      _showSnack('Note: this config has only READ-ONLY scopes. Plan/update workflows will refuse to run.');
    }

    final payload = <String, dynamic>{
      'projectName': _projectNameController.text.trim(),
      'projectKind': _selectedProjectKind.trim(),
      'additionalAiInstructions': _additionalInstructionsController.text,
      'allowedFileExtensions': _sortedExtensions(_selectedRootExtensions),
      'coreProjectFolderNames': serializedScopes,
    };

    final sourcePath = _selectedSource?.filePath ?? '${widget.projectRootPath}/.ai_shaper.json';
    final file = File(sourcePath);
    await file.parent.create(recursive: true);

    final pretty = const JsonEncoder.withIndent('  ').convert(payload);
    await file.writeAsString('$pretty\n');
  }

  Future<void> _saveOverrideConfig(String filePath) async {
    if (_overrideAllowedFileExtensions && _selectedOverrideExtensions.isEmpty) {
      throw Exception(
        'overrideAllowedFileExtensions is true but allowedFileExtensions is empty. Select at least one extension.',
      );
    }

    final cfg = ProjectConfigOverride(
      overrideAdditionalAiInstructions: _overrideAdditionalAiInstructions,
      additionalAiInstructions: _overrideInstructionsController.text,
      overrideAllowedFileExtensions: _overrideAllowedFileExtensions,
      allowedFileExtensions: _sortedExtensions(_selectedOverrideExtensions),
    );

    await ProjectConfigOverride.saveToFile(
      filePath: filePath,
      config: cfg,
    );

    _loadedOverrideByPath[filePath] = cfg;
  }

  String _scopeEntryLabel(ScopeEntry e) {
    final base = e.isCrossProject
        ? (e.path.isEmpty ? e.project! : '${e.project}/${e.path}')
        : (e.path.isEmpty ? '.' : e.path);
    return e.readOnly ? '$base (RO)' : base;
  }

  List<String> _sortedExtensions(Set<String> source) {
    final list = source.toList()..sort();
    return list;
  }

  Set<String> _normalizeExtensions(Iterable<String> extensions) {
    final out = <String>{};
    for (final raw in extensions) {
      var ext = raw.trim().toLowerCase();
      if (ext.isEmpty) continue;
      if (!ext.startsWith('.')) ext = '.$ext';
      out.add(ext);
    }
    return out;
  }

  String _relativePath(String path) {
    final root = widget.projectRootPath.replaceAll('\\', '/').trim();
    final p = path.replaceAll('\\', '/').trim();

    if (p == root) return '.';
    if (p.startsWith('$root/')) {
      return p.substring(root.length + 1);
    }

    return p;
  }

  String _parentPath(String p) {
    final norm = p.replaceAll('\\', '/');
    final idx = norm.lastIndexOf('/');
    if (idx <= 0) return norm;
    return norm.substring(0, idx);
  }

  String _basenameOf(String fullPath) {
    var normalized = fullPath.replaceAll('\\', '/').trim();
    while (normalized.endsWith('/') && normalized.length > 1) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    final idx = normalized.lastIndexOf('/');
    return idx >= 0 ? normalized.substring(idx + 1) : normalized;
  }

  bool _samePath(String a, String b) {
    String normalize(String p) {
      var n = p.replaceAll('\\', '/').trim();
      while (n.endsWith('/') && n.length > 1) {
        n = n.substring(0, n.length - 1);
      }
      return n;
    }

    return normalize(a) == normalize(b);
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }
}
