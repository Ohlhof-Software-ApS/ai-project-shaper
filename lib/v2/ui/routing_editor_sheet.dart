import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/lyceum_data_source/lyceum_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/work_plan_view_support.dart';
import 'package:ai_project_shaper/v2/context/context_selector.dart';
import 'package:ai_project_shaper/v2/routing/stage_router.dart';
import 'package:ai_project_shaper/v2/routing/v2_config.dart';
import 'package:ai_project_shaper/v2/stages/v2_stages.dart';
import 'package:flutter/material.dart';

/// Micro Shaper v2: the routing editor — a DRAFT of the routing table; nothing
/// changes until Save. Presets fill the draft, per-stage rows override it
/// (the preset name becomes `custom`).
///
/// Layout rules learned the hard way: never a `Wrap` inside a `Row` (it gets
/// unbounded width and stops wrapping), and every dropdown in a fixed box is
/// `isExpanded` (otherwise it sizes to its widest menu item and overflows).
class RoutingEditorSheet extends StatefulWidget {
  const RoutingEditorSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const FractionallySizedBox(heightFactor: 0.94, child: RoutingEditorSheet()),
    );
  }

  @override
  State<RoutingEditorSheet> createState() => _RoutingEditorSheetState();
}

class _RoutingEditorSheetState extends State<RoutingEditorSheet> {
  static const double _kLabelWidth = 132;
  static const double _kProviderWidth = 236;
  static const double _kModelWidthNarrow = 260;
  static const double _kContextWidth = 148;
  static const double _kTokensWidth = 100;
  static const double _kWideBreakpoint = 880;

  late RoutingTable _draft;
  final Map<V2Stage, TextEditingController> _model = {};
  final Map<V2Stage, TextEditingController> _tokens = {};
  late final TextEditingController _baseUrl;
  late final TextEditingController _apiKey;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _draft = StageRouter.instance.table;
    for (final s in V2Stage.values) {
      final t = _draft.targetFor(s);
      _model[s] = TextEditingController(text: t.model);
      _tokens[s] = TextEditingController(text: t.maxOutputTokens?.toString() ?? '');
    }
    _baseUrl = TextEditingController(text: _draft.openaiCompatBaseUrl ?? '');
    _apiKey = TextEditingController(text: _draft.openaiCompatApiKey ?? '');
  }

  @override
  void dispose() {
    for (final c in _model.values) {
      c.dispose();
    }
    for (final c in _tokens.values) {
      c.dispose();
    }
    _baseUrl.dispose();
    _apiKey.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------
  // Draft mutations
  // ---------------------------------------------------------------------

  void _setDraft(RoutingTable table) {
    setState(() {
      _draft = table;
      for (final s in V2Stage.values) {
        final t = table.targetFor(s);
        _model[s]!.text = t.model;
        _tokens[s]!.text = t.maxOutputTokens?.toString() ?? '';
      }
    });
  }

  void _applyPreset(String name) {
    _setDraft(RoutingTable.preset(name).copyWith(
      openaiCompatBaseUrl: _draft.openaiCompatBaseUrl,
      openaiCompatApiKey: _draft.openaiCompatApiKey,
    ));
  }

  void _setProvider(V2Stage s, V2Provider p) {
    final t = _draft.targetFor(s);
    final model = p == V2Provider.openaiCompatible ? t.model : v2DefaultModelFor(p);
    final tokens = p == V2Provider.lyceum
        ? kV2LyceumMaxOutputTokens
        : (p == V2Provider.openaiCompatible ? t.maxOutputTokens : null);
    setState(() {
      _draft = _draft.withTarget(
        s,
        RouteTarget(provider: p, model: model, contextMode: t.contextMode, maxOutputTokens: tokens),
      );
      _model[s]!.text = model;
      _tokens[s]!.text = tokens?.toString() ?? '';
    });
  }

  void _setModel(V2Stage s, String model) {
    setState(() {
      _model[s]!.text = model;
      _draft = _draft.withTarget(s, _draft.targetFor(s).copyWith(model: model));
    });
  }

  void _setMode(V2Stage s, ContextMode m) {
    setState(() => _draft = _draft.withTarget(s, _draft.targetFor(s).copyWith(contextMode: m)));
  }

  /// The table as the controls currently show it (model ids / token caps are
  /// read from their controllers, everything else from the draft).
  RoutingTable _collect() {
    final routes = <V2Stage, RouteTarget>{};
    for (final s in V2Stage.values) {
      final t = _draft.targetFor(s);
      final model = _model[s]!.text.trim();
      final tokens = int.tryParse(_tokens[s]!.text.trim()) ?? 0;
      routes[s] = RouteTarget(
        provider: t.provider,
        model: model.isEmpty ? t.model : model,
        contextMode: t.contextMode,
        maxOutputTokens: tokens > 0 ? tokens : null,
      );
    }
    final base = _baseUrl.text.trim();
    final key = _apiKey.text.trim();
    return RoutingTable(
      routes: routes,
      openaiCompatBaseUrl: base.isEmpty ? null : base,
      openaiCompatApiKey: key.isEmpty ? null : key,
      presetName: _draft.presetName,
    );
  }

  Future<void> _save() async {
    final table = _collect();
    final unavailable = StageRouter.instance.unavailableProviders(table: table);
    if (unavailable.isNotEmpty) {
      final ok = await WorkPlanUi.confirm(
        context,
        'Missing credentials',
        'This table routes to ${unavailable.map((p) => p.label).join(', ')} without a key/endpoint. '
            'Runs will refuse to start until they exist. Save anyway?',
        confirmLabel: 'Save anyway',
      );
      if (!ok) return;
    }
    setState(() => _saving = true);
    try {
      await StageRouter.instance.save(table);
      if (!mounted) return;
      WorkPlanUi.snack(context, 'Routing saved (${table.presetName}).');
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) WorkPlanUi.snack(context, '$e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ---------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final router = StageRouter.instance;
    final current = _collect();
    final presetValue =
        RoutingTable.presetNames.contains(_draft.presetName) ? _draft.presetName : RoutingTable.presetCustom;
    final usesCompat = _draft.usedProviders.contains(V2Provider.openaiCompatible);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.alt_route),
              const SizedBox(width: 8),
              Expanded(child: Text('Stage routing (v2_routing.json)', style: theme.textTheme.titleMedium)),
              IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.of(context).pop()),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Every stage is routed on its own. Presets fill the table; per-stage changes make it "custom". '
            'Context modes: surface = signatures only, selected = edited files + imports in full, '
            'full = whole snapshot, none = no code.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          // Preset + credential chips: one Wrap, so the chips fold under the
          // preset picker on narrow sheets instead of overflowing.
          Wrap(
            spacing: 16,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Preset', style: theme.textTheme.labelLarge),
                  const SizedBox(width: 8),
                  DropdownButton<String>(
                    value: presetValue,
                    items: [
                      for (final p in RoutingTable.presetNames) DropdownMenuItem(value: p, child: Text(p)),
                      const DropdownMenuItem(value: RoutingTable.presetCustom, child: Text('custom')),
                    ],
                    onChanged: (v) {
                      if (v == null || v == RoutingTable.presetCustom) return;
                      _applyPreset(v);
                    },
                  ),
                ],
              ),
              for (final p in V2Provider.values)
                WorkPlanUi.chip(
                  context,
                  '${p.label}: ${router.isAvailable(p, table: current) ? 'key ok' : 'no key'}',
                  color: router.isAvailable(p, table: current) ? Colors.green.shade700 : Colors.blueGrey,
                ),
            ],
          ),
          const Divider(height: 24),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= _kWideBreakpoint;
                return ListView(
                  children: [
                    for (final s in V2Stage.values) _stageRow(context, s, wide: wide),
                    const Divider(height: 24),
                    Text('OpenAI-compatible endpoint (only for stages routed to it)',
                        style: theme.textTheme.labelLarge),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _baseUrl,
                      enabled: usesCompat || _baseUrl.text.isNotEmpty,
                      decoration: const InputDecoration(
                        labelText: 'Base URL (…/v1 — the provider appends /chat/completions)',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _apiKey,
                      enabled: usesCompat || _apiKey.text.isNotEmpty,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText:
                            'API key (plain text in the meta store — prefer env OPENAI_COMPAT_API_KEY)',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Lyceum needs no endpoint here — it uses the v1 LyceumDataSource with LYCEUM_API_KEY '
                      '(dart-define). Gemini/Claude use GEMINI_API_KEY / CLAUDE_API_KEY.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                );
              },
            ),
          ),
          const Divider(height: 16),
          Row(
            children: [
              Expanded(
                child: Text('Draft: ${_draft.presetName}',
                    style: theme.textTheme.bodySmall, overflow: TextOverflow.ellipsis),
              ),
              TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.save, size: 18),
                label: const Text('Save routing'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Stage row (wide: one Row · narrow: label line + wrapped fields)
  // ---------------------------------------------------------------------

  Widget _stageRow(BuildContext context, V2Stage s, {required bool wide}) {
    final theme = Theme.of(context);
    final t = _draft.targetFor(s);

    final label = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(s.label, style: theme.textTheme.labelLarge, overflow: TextOverflow.ellipsis),
        Text(s.key, style: theme.textTheme.bodySmall, overflow: TextOverflow.ellipsis),
      ],
    );

    if (wide) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(width: _kLabelWidth, child: label),
            const SizedBox(width: 8),
            SizedBox(width: _kProviderWidth, child: _providerDropdown(context, s, t)),
            const SizedBox(width: 8),
            Expanded(child: _modelField(context, s, t)),
            const SizedBox(width: 8),
            SizedBox(width: _kContextWidth, child: _contextDropdown(context, s, t)),
            const SizedBox(width: 8),
            SizedBox(width: _kTokensWidth, child: _tokensField(context, s, t)),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          label,
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              SizedBox(width: _kProviderWidth, child: _providerDropdown(context, s, t)),
              SizedBox(width: _kModelWidthNarrow, child: _modelField(context, s, t)),
              SizedBox(width: _kContextWidth, child: _contextDropdown(context, s, t)),
              if (_showTokens(t)) SizedBox(width: _kTokensWidth, child: _tokensField(context, s, t)),
            ],
          ),
        ],
      ),
    );
  }

  bool _showTokens(RouteTarget t) =>
      t.provider == V2Provider.lyceum || t.provider == V2Provider.openaiCompatible;

  Widget _providerDropdown(BuildContext context, V2Stage s, RouteTarget t) {
    final theme = Theme.of(context);
    final router = StageRouter.instance;
    return DropdownButtonFormField<V2Provider>(
      value: t.provider,
      isExpanded: true,
      isDense: true,
      decoration: const InputDecoration(labelText: 'Provider', border: OutlineInputBorder(), isDense: true),
      items: [
        for (final p in V2Provider.values)
          DropdownMenuItem(
            value: p,
            child: Text(
              router.isAvailable(p, table: _draft) ? p.label : '${p.label} (no key)',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: router.isAvailable(p, table: _draft) ? null : theme.disabledColor),
            ),
          ),
      ],
      onChanged: (p) {
        if (p != null) _setProvider(s, p);
      },
    );
  }

  Widget _modelField(BuildContext context, V2Stage s, RouteTarget t) {
    if (t.provider == V2Provider.lyceum) {
      final current = _model[s]!.text;
      return DropdownButtonFormField<String>(
        value: LyceumModels.all.contains(current) ? current : LyceumModels.defaultModel,
        isExpanded: true,
        isDense: true,
        decoration: const InputDecoration(labelText: 'Model', border: OutlineInputBorder(), isDense: true),
        items: [
          for (final m in LyceumModels.all)
            DropdownMenuItem(
              value: m,
              child: Text(LyceumModels.label(m), maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (m) {
          if (m != null) _setModel(s, m);
        },
      );
    }
    return TextField(
      controller: _model[s],
      decoration: const InputDecoration(labelText: 'Model id', border: OutlineInputBorder(), isDense: true),
      onChanged: (v) => _draft = _draft.withTarget(s, _draft.targetFor(s).copyWith(model: v.trim())),
    );
  }

  Widget _contextDropdown(BuildContext context, V2Stage s, RouteTarget t) {
    return DropdownButtonFormField<ContextMode>(
      value: t.contextMode,
      isExpanded: true,
      isDense: true,
      decoration: const InputDecoration(labelText: 'Context', border: OutlineInputBorder(), isDense: true),
      items: [
        for (final m in ContextMode.values)
          DropdownMenuItem(value: m, child: Text(m.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
      ],
      onChanged: (m) {
        if (m != null) _setMode(s, m);
      },
    );
  }

  Widget _tokensField(BuildContext context, V2Stage s, RouteTarget t) {
    if (!_showTokens(t)) return const SizedBox.shrink();
    return TextField(
      controller: _tokens[s],
      keyboardType: TextInputType.number,
      decoration: const InputDecoration(labelText: 'max out', border: OutlineInputBorder(), isDense: true),
    );
  }
}

/// Micro Shaper v2: gates & run config (`v2_config.json`) — verify commands
/// per owner project, fix-loop cap, context budget, checkpoint, gate timeout
/// and (v2.1) the blocker settings: auto-run of safe blockers, the shell PATH
/// prepend and the blocker timeout.
class V2ConfigDialog extends StatefulWidget {
  const V2ConfigDialog({super.key, this.suggestedProjects = const <String>[]});

  final List<String> suggestedProjects;

  static Future<void> show(BuildContext context, {List<String> suggestedProjects = const <String>[]}) {
    return showDialog<void>(
      context: context,
      builder: (_) => V2ConfigDialog(suggestedProjects: suggestedProjects),
    );
  }

  @override
  State<V2ConfigDialog> createState() => _V2ConfigDialogState();
}

class _CmdRow {
  final TextEditingController name;
  final TextEditingController command;

  _CmdRow(String n, String c)
      : name = TextEditingController(text: n),
        command = TextEditingController(text: c);

  void dispose() {
    name.dispose();
    command.dispose();
  }
}

class _V2ConfigDialogState extends State<V2ConfigDialog> {
  late final TextEditingController _fixCap;
  late final TextEditingController _budget;
  late final TextEditingController _timeout;
  late final TextEditingController _pathPrepend;
  late final TextEditingController _blockerTimeout;
  late bool _checkpoint;
  late bool _autoRun;
  final List<_CmdRow> _rows = <_CmdRow>[];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final cfg = V2ConfigStore.configNotifier.value;
    _fixCap = TextEditingController(text: '${cfg.fixLoopCap}');
    _budget = TextEditingController(text: '${cfg.contextBudgetTokens}');
    _timeout = TextEditingController(text: '${cfg.gateTimeoutSeconds}');
    _pathPrepend = TextEditingController(text: cfg.shellPathPrepend.join(', '));
    _blockerTimeout = TextEditingController(text: '${cfg.blockerTimeoutSeconds}');
    _checkpoint = cfg.checkpointAfterSpec;
    _autoRun = cfg.autoRunSafeBlockers;
    final names = cfg.verifyCommands.keys.toList()..sort();
    for (final n in names) {
      _rows.add(_CmdRow(n, cfg.verifyCommands[n]!));
    }
    for (final s in widget.suggestedProjects) {
      if (cfg.commandForProjectName(s) == null) _rows.add(_CmdRow(s, ''));
    }
    if (_rows.isEmpty) _rows.add(_CmdRow('', ''));
  }

  @override
  void dispose() {
    _fixCap.dispose();
    _budget.dispose();
    _timeout.dispose();
    _pathPrepend.dispose();
    _blockerTimeout.dispose();
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  /// Comma- or newline-separated PATH entries as typed (`\$HOME` stays literal;
  /// it is expanded when a blocker runs).
  List<String> _parsedPrepend() => _pathPrepend.text
      .split(RegExp(r'[,\n]'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList(growable: false);

  Future<void> _save() async {
    final cmds = <String, String>{};
    for (final r in _rows) {
      final n = r.name.text.trim();
      final c = r.command.text.trim();
      if (n.isEmpty || c.isEmpty) continue;
      cmds[n] = c;
    }
    final cfg = V2Config(
      verifyCommands: cmds,
      fixLoopCap: (int.tryParse(_fixCap.text.trim()) ?? 2).clamp(0, 10),
      contextBudgetTokens: (int.tryParse(_budget.text.trim()) ?? 150000).clamp(1000, 2000000),
      checkpointAfterSpec: _checkpoint,
      gateTimeoutSeconds: (int.tryParse(_timeout.text.trim()) ?? 600).clamp(1, 7200),
      autoRunSafeBlockers: _autoRun,
      shellPathPrepend: _parsedPrepend(),
      blockerTimeoutSeconds: (int.tryParse(_blockerTimeout.text.trim()) ?? 900).clamp(1, 7200),
    );
    setState(() => _saving = true);
    try {
      await V2ConfigStore.save(cfg);
      if (!mounted) return;
      WorkPlanUi.snack(context, 'v2 config saved (${cmds.length} gate command(s)).');
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) WorkPlanUi.snack(context, '$e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final resolved = V2Config(shellPathPrepend: _parsedPrepend()).expandedShellPathPrepend();

    return AlertDialog(
      title: const Text('Gates & run config (v2_config.json)'),
      content: SizedBox(
        width: 760,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Gate commands run via /bin/sh -c in the OWNER PROJECT ROOT after every WP apply '
                '(key = project folder name). Red output feeds the fix loop; a red final gate marks the '
                'review not passed. Projects without a command are verified by AI only.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              for (var i = 0; i < _rows.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 220,
                        child: TextField(
                          controller: _rows[i].name,
                          decoration: const InputDecoration(
                              labelText: 'project folder', border: OutlineInputBorder(), isDense: true),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _rows[i].command,
                          decoration: const InputDecoration(
                            labelText: 'verifyCommand (npm run build · flutter analyze · dart analyze)',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => setState(() => _rows.removeAt(i).dispose()),
                      ),
                    ],
                  ),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(() => _rows.add(_CmdRow('', ''))),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Add project'),
                ),
              ),
              const Divider(),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SizedBox(
                    width: 200,
                    child: TextField(
                      controller: _fixCap,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                          labelText: 'Fix loop cap per WP', border: OutlineInputBorder(), isDense: true),
                    ),
                  ),
                  SizedBox(
                    width: 220,
                    child: TextField(
                      controller: _budget,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                          labelText: 'Context budget (tokens)', border: OutlineInputBorder(), isDense: true),
                    ),
                  ),
                  SizedBox(
                    width: 180,
                    child: TextField(
                      controller: _timeout,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                          labelText: 'Gate timeout (s)', border: OutlineInputBorder(), isDense: true),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                value: _checkpoint,
                title: const Text('Checkpoint after spec (pause for acceptance)'),
                subtitle: const Text('Off = fully unattended: spec → plan → WPs → review without a stop.'),
                onChanged: (v) => setState(() => _checkpoint = v),
              ),
              const Divider(),
              Text('Blockers (v2.1)', style: theme.textTheme.labelLarge),
              const SizedBox(height: 4),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                value: _autoRun,
                title: const Text('Auto-run safe blocker commands (allowlisted dart/flutter/npm/npx/git/mkdir only)'),
                subtitle: const Text(
                    'Off = every bootstrap/dependency task waits for your click in the blocker sheet. Keep it off until the command lists have been reliable for a few runs.'),
                onChanged: (v) => setState(() => _autoRun = v),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _pathPrepend,
                minLines: 1,
                maxLines: 3,
                style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace', height: 1.35),
                decoration: const InputDecoration(
                  labelText: 'Shell PATH prepend (comma-separated dirs; \$HOME allowed)',
                  helperText:
                      'Prepended to PATH of every blocker shell — point it at your real flutter/dart/node bin dirs when the app is started from Finder.',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 6),
              Text(
                resolved.isEmpty
                    ? 'None of these directories exists on this machine right now.'
                    : 'Existing on this machine: ${resolved.join(', ')}',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: resolved.isEmpty ? theme.colorScheme.error : Colors.green.shade700),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: 200,
                child: TextField(
                  controller: _blockerTimeout,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'Blocker timeout (s)', border: OutlineInputBorder(), isDense: true),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        ElevatedButton.icon(
          onPressed: _saving ? null : _save,
          icon: const Icon(Icons.save, size: 18),
          label: const Text('Save'),
        ),
      ],
    );
  }
}
