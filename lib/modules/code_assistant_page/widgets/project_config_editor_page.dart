import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:flutter/material.dart';

class ProjectConfigEditorPage extends StatefulWidget {
  final String projectRootPath;
  final String? scopeFolderPath;

  const ProjectConfigEditorPage({
    super.key,
    required this.projectRootPath,
    this.scopeFolderPath,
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
          scopeFolderPath: scopeFolderPath,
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

  static const List<String> _commonCoreFolders = <String>[
    'lib',
    'src',
    'app',
    'web',
    'frontend',
    'backend',
    'server',
    'api',
    'client',
    'shared',
    'packages',
    'modules',
  ];

  static const String _customCoreFolderOption = '__custom__';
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
  final TextEditingController _customCoreFolderController = TextEditingController();

  final TextEditingController _overrideInstructionsController = TextEditingController();
  final TextEditingController _overrideCustomExtensionController = TextEditingController();

  bool _loading = true;
  bool _saving = false;

  ResolvedProjectConfig? _resolved;

  List<String> _projectKindOptions = List<String>.from(_commonProjectKinds);
  String _selectedProjectKind = _commonProjectKinds.first;

  String _selectedCoreFolderOption = _commonCoreFolders.first;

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
    _customCoreFolderController.dispose();
    _overrideInstructionsController.dispose();
    _overrideCustomExtensionController.dispose();
    super.dispose();
  }

  Future<void> _loadConfig() async {
    setState(() => _loading = true);

    try {
      final resolved = await ProjectConfigProvider.getEffectiveResolvedConfig(
        widget.projectRootPath,
        scopeFolderPath: widget.scopeFolderPath,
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

      final coreFolder = rootCfg.coreProjectFolderName.trim().isEmpty ? 'lib' : rootCfg.coreProjectFolderName;
      if (_commonCoreFolders.contains(coreFolder)) {
        _selectedCoreFolderOption = coreFolder;
        _customCoreFolderController.clear();
      } else {
        _selectedCoreFolderOption = _customCoreFolderOption;
        _customCoreFolderController.text = coreFolder;
      }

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

      String selectedSourceId = _rootSourceId;
      final nearest = resolved.nearestFoundOverridePath;
      if ((nearest ?? '').trim().isNotEmpty && sources.any((s) => s.id == nearest)) {
        selectedSourceId = nearest!;
      }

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
                  _buildScopeInfoCard(context),
                  const SizedBox(height: 12),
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

  Widget _buildScopeInfoCard(BuildContext context) {
    final resolved = _resolved;
    if (resolved == null) return const SizedBox.shrink();

    final nearest = resolved.nearestFoundOverridePath;
    final hasNearest = (nearest ?? '').trim().isNotEmpty;

    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Scope Context', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text('Project root: ${_relativePath(resolved.projectRootPath)}'),
            Text('Active scope: ${_relativePath(resolved.scopeFolderPath)}'),
            const SizedBox(height: 6),
            if (hasNearest)
              Text('Nearest found override: ${_relativePath(nearest!)}')
            else
              Text(
                'No override found from active scope to root. Effective values fall back to root config.',
                style: Theme.of(context).textTheme.bodySmall,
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
            Text('coreProjectFolderName: ${resolved.coreProjectFolderName}'),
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
        Card(
          elevation: 1,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('coreProjectFolderName', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _selectedCoreFolderOption,
                  items: <String>[..._commonCoreFolders, _customCoreFolderOption]
                      .map(
                        (value) => DropdownMenuItem<String>(
                          value: value,
                          child: Text(value == _customCoreFolderOption ? 'Custom…' : value),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() => _selectedCoreFolderOption = value);
                  },
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                  ),
                ),
                if (_selectedCoreFolderOption == _customCoreFolderOption) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _customCoreFolderController,
                    decoration: const InputDecoration(
                      labelText: 'Custom core folder (e.g. lib, src)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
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

      await ProjectConfigProvider.setCurrentForRoot(
        widget.projectRootPath,
        scopeFolderPath: _resolved?.scopeFolderPath ?? widget.scopeFolderPath,
      );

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
    final coreFolder = _effectiveCoreFolderName();
    final coreError = _validateCoreFolderName(coreFolder);
    if (coreError != null) {
      throw Exception(coreError);
    }

    if (_selectedRootExtensions.isEmpty) {
      throw Exception('Please select at least one allowed file extension for root config.');
    }

    final payload = <String, dynamic>{
      'projectName': _projectNameController.text.trim(),
      'projectKind': _selectedProjectKind.trim(),
      'additionalAiInstructions': _additionalInstructionsController.text,
      'allowedFileExtensions': _sortedExtensions(_selectedRootExtensions),
      'coreProjectFolderName': coreFolder,
    };

    final file = File('${widget.projectRootPath}/.ai_shaper.json');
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

  String _effectiveCoreFolderName() {
    if (_selectedCoreFolderOption == _customCoreFolderOption) {
      return _customCoreFolderController.text.trim();
    }
    return _selectedCoreFolderOption.trim();
  }

  String? _validateCoreFolderName(String value) {
    final v = value.trim();
    if (v.isEmpty) return 'Core folder name cannot be empty.';
    if (v.contains('/') || v.contains('\\')) {
      return 'Core folder name must be a folder name only (no slashes).';
    }
    return null;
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

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }
}
//TODO Extend `ProjectConfigEditorPage` to support creating a missing override config in the currently active scope folder, and auto-switch into editing that new override. Implementation steps: 1. Add editor state for active-scope override status (target override path, whether scope is root, whether file exists, and optional create-in-progress flag). 2. Update `_loadConfig` to compute active scope override target using the new `ProjectConfigProvider` helper. Also support an optional preferred source id parameter so after creation the newly created override source can be auto-selected. 3. Add a new UI section/card (near scope/source cards) that clearly shows active scope override status and target path: - If scope == project root: show informative message and disable creation action. - If override file for active scope already exists: show an `Edit scope override` action that switches `_selectedSourceId` to that override source and loads override state. - If override file for active scope is missing and scope != root: show `Create override in active scope` action. 4. Implement create action handler: - Resolve target file path for active scope. - Guard against root scope and invalid path with snackbar feedback. - Write `ProjectConfigOverride.empty()` using `ProjectConfigOverride.saveToFile(...)`. - Reload config via `_loadConfig(preferredSourceId: newlyCreatedPath)`. - Ensure override editor becomes active for that source after successful creation. - Show success/failure snackbars. 5. Keep current root editor and override save behavior unchanged: - root save still writes `.ai_shaper.json`, - override save still writes selected override file and respects override flags. 6. Ensure the screen remains stable when there is only root source before creation (no crashes/null selections), and that source switcher behavior remains correct after creation.
