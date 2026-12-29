import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/widgets/work_plan_view_support.dart';
import 'package:ai_project_shaper/v2/blockers/blocker_runner.dart';
import 'package:ai_project_shaper/v2/models/blocker_task.dart';
import 'package:ai_project_shaper/v2/models/workspace.dart';
import 'package:ai_project_shaper/v2/routing/v2_config.dart';
import 'package:ai_project_shaper/v2/store/blocker_store.dart';
import 'package:ai_project_shaper/v2/store/workspace_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Micro Shaper v2.1: the blocker sheet — every blocker task of a workspace
/// (bootstrap, blueprint, plan/WP dependencies, review, manual) with its
/// reason, an editable command (or the seed files, or a manual note), the
/// cwd, status and the streamed log. Runs them one by one through
/// [BlockerRunner], lets you mark done / skip / reopen / add / delete, and
/// offers Continue run once nothing blocks the plan.
class BlockerSheet {
  BlockerSheet._();

  /// Opens the sheet (heightFactor 0.9) over the blockers of [anchorRoot].
  /// [planId] scopes the "this plan" filter and Continue run; [onContinueRun]
  /// is called after the sheet popped when no task blocks the plan.
  static Future<void> show(
    BuildContext context, {
    required String anchorRoot,
    String? planId,
    Future<void> Function()? onContinueRun,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.9,
        child: BlockerSheetBody(anchorRoot: anchorRoot, planId: planId, onContinueRun: onContinueRun),
      ),
    );
  }
}

enum _Filter { all, open, plan }

class _Group {
  final BlockerOrigin origin;
  final String project;
  final List<BlockerTask> tasks;

  const _Group(this.origin, this.project, this.tasks);
}

/// The embeddable body of [BlockerSheet] — used by the sheet and (with
/// [embedded] = true: no close button, never pops) by the workspace wizard.
class BlockerSheetBody extends StatefulWidget {
  const BlockerSheetBody({
    super.key,
    required this.anchorRoot,
    this.planId,
    this.onContinueRun,
    this.embedded = false,
  });

  final String anchorRoot;
  final String? planId;
  final Future<void> Function()? onContinueRun;
  final bool embedded;

  @override
  State<BlockerSheetBody> createState() => _BlockerSheetBodyState();
}

class _BlockerSheetBodyState extends State<BlockerSheetBody> {
  final BlockerStore _store = BlockerStore.instance;
  final Map<String, TextEditingController> _commands = <String, TextEditingController>{};
  final Map<String, StringBuffer> _live = <String, StringBuffer>{};

  _Filter _filter = _Filter.all;
  Workspace? _ws;
  bool _busy = false;

  String get _root => widget.anchorRoot;

  /// Default cwd of a hand-added task: the workspace root when the anchor is
  /// a workspace, else the (single) project root.
  String get _defaultCwd => _ws?.workspaceRoot ?? _root;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void didUpdateWidget(covariant BlockerSheetBody old) {
    super.didUpdateWidget(old);
    if (old.anchorRoot != widget.anchorRoot) _init();
    if (widget.planId == null && _filter == _Filter.plan) _filter = _Filter.all;
  }

  @override
  void dispose() {
    for (final c in _commands.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _init() async {
    try {
      await _store.track(_root);
      await V2ConfigStore.load();
      final ws = await WorkspaceStore.instance.load(_root);
      if (!mounted) return;
      setState(() => _ws = ws);
    } catch (e) {
      _snack('$e', error: true);
    }
  }

  // ---------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    WorkPlanUi.snack(context, msg, error: error);
  }

  Future<void> _guard(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      _snack('$e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  BlockerTask? _latest(String id) {
    for (final t in _store.tasksNotifier.value) {
      if (t.id == id) return t;
    }
    return null;
  }

  TextEditingController _controllerFor(BlockerTask t) =>
      _commands.putIfAbsent(t.id, () => TextEditingController(text: t.command));

  List<BlockerTask> _visible(List<BlockerTask> tasks) {
    switch (_filter) {
      case _Filter.all:
        return tasks;
      case _Filter.open:
        return tasks.where((t) => t.isOpen || t.isRunning).toList(growable: false);
      case _Filter.plan:
        final pid = widget.planId;
        return tasks.where((t) => t.planId == pid).toList(growable: false);
    }
  }

  /// Grouped by origin (enum order), then by project (sorted); task order
  /// inside a group is the store order.
  List<_Group> _groups(List<BlockerTask> tasks) {
    final out = <_Group>[];
    for (final origin in BlockerOrigin.values) {
      final ofOrigin = tasks.where((t) => t.origin == origin).toList(growable: false);
      if (ofOrigin.isEmpty) continue;
      final projects = ofOrigin.map((t) => t.projectName.trim()).toSet().toList()..sort();
      for (final p in projects) {
        out.add(_Group(origin, p, ofOrigin.where((t) => t.projectName.trim() == p).toList(growable: false)));
      }
    }
    return out;
  }

  /// The workspace project folder [cwd] lives in ('' when none).
  String _projectNameFor(String cwd) {
    final ws = _ws;
    if (ws == null) return '';
    final root = ws.workspaceRoot;
    final p = cwd.replaceAll('\\', '/').trim();
    if (!p.startsWith('$root/')) return '';
    final rest = p.substring(root.length + 1);
    final idx = rest.indexOf('/');
    final seg = idx == -1 ? rest : rest.substring(0, idx);
    return ws.projectByFolder(seg) == null ? '' : seg;
  }

  void _appendLog(String id, String chunk) {
    final buf = _live.putIfAbsent(id, StringBuffer.new);
    buf.write(chunk);
    if (buf.length > 24000) {
      final s = buf.toString();
      buf.clear();
      buf.write(s.substring(s.length - 16000));
    }
    if (mounted) setState(() {});
  }

  static String _basename(String path) {
    var p = path.replaceAll('\\', '/').trim();
    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }
    final idx = p.lastIndexOf('/');
    return idx == -1 ? p : p.substring(idx + 1);
  }

  // ---------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------

  /// Persists an edited command (blur / before Run); skipped while a task
  /// runs so two writers never race on blockers.json — Run saves it anyway.
  Future<void> _saveCommand(String id) async {
    final c = _commands[id];
    final t = _latest(id);
    if (c == null || t == null || t.kind != BlockerKind.command) return;
    if (BlockerRunner.runningTaskId.value != null) return;
    final text = c.text.trim();
    if (text == t.command) return;
    try {
      await _store.update(_root, t.withCommand(text));
    } catch (e) {
      _snack('$e', error: true);
    }
  }

  Future<void> _run(BlockerTask task) => _guard(() async {
        if (BlockerRunner.runningTaskId.value != null) {
          throw StateError('Another blocker task is running — wait for it.');
        }
        var t = _latest(task.id) ?? task;
        if (t.kind == BlockerKind.manual) throw StateError('Manual tasks are marked done by hand.');
        if (t.kind == BlockerKind.command) {
          final text = (_commands[t.id]?.text ?? t.command).trim();
          if (text.isEmpty) throw StateError('The command is empty.');
          if (text != t.command) {
            t = t.withCommand(text);
            await _store.update(_root, t);
          }
        }
        final run = t;
        final config = V2ConfigStore.configNotifier.value;
        _live[run.id] = StringBuffer();
        final result = await BlockerRunner.runAndStore(
          _root,
          run,
          config: config,
          onLog: (chunk) => _appendLog(run.id, chunk),
        );
        _live.remove(run.id);
        final ok = result.status == BlockerStatus.done;
        _snack(
          ok
              ? '"${result.title}" done (exit ${result.exitCode ?? 0}).'
              : '"${result.title}" failed (exit ${result.exitCode ?? '?'}) — see the log.',
          error: !ok,
        );
      });

  Future<void> _runAllSafe(List<BlockerTask> visible) => _guard(() async {
        if (BlockerRunner.runningTaskId.value != null) {
          throw StateError('Another blocker task is running — wait for it.');
        }
        for (final t in visible) {
          if (t.kind == BlockerKind.command && t.isOpen) await _saveCommand(t.id);
        }
        final ids = visible.map((t) => t.id).toSet();
        final fresh = _store.tasksNotifier.value
            .where((t) => ids.contains(t.id) && t.isOpen && t.isAutoRunnable)
            .toList(growable: false);
        if (fresh.isEmpty) {
          throw StateError('No open task passes the auto-run policy — run them one by one.');
        }
        final config = V2ConfigStore.configNotifier.value;
        final results = await BlockerRunner.runAllSafe(
          _root,
          fresh,
          config: config,
          onLog: (t, chunk) => _appendLog(t.id, chunk),
        );
        for (final r in results) {
          _live.remove(r.id);
        }
        final failed = results.where((r) => r.status != BlockerStatus.done).toList(growable: false);
        final notRun = fresh.length - results.length;
        final sb = StringBuffer('${results.length} of ${fresh.length} safe task(s) run');
        if (failed.isNotEmpty) sb.write(' — stopped at "${failed.first.title}" (${failed.first.status.label})');
        if (notRun > 0) sb.write(', $notRun not run');
        sb.write('.');
        _snack(sb.toString(), error: failed.isNotEmpty);
      });

  Future<void> _markDone(BlockerTask task) => _guard(() async {
        final t = _latest(task.id) ?? task;
        await _store.update(_root, t.copyWith(status: BlockerStatus.done, note: 'marked done by hand'));
      });

  Future<void> _skip(BlockerTask task) => _guard(() async {
        final t = _latest(task.id) ?? task;
        await _store.update(_root, t.markSkipped());
      });

  Future<void> _reopen(BlockerTask task) => _guard(() async {
        final t = _latest(task.id) ?? task;
        await _store.update(_root, t.reopen('reopened by hand'));
      });

  Future<void> _delete(BlockerTask task) async {
    final ok = await WorkPlanUi.confirm(
      context,
      'Delete "${task.title}"?',
      'The task is removed from blockers.json. Nothing on disk changes.',
      confirmLabel: 'Delete',
    );
    if (!ok) return;
    await _guard(() async {
      await _store.remove(_root, task.id);
      _commands.remove(task.id)?.dispose();
      _live.remove(task.id);
    });
  }

  Future<void> _copy(String command) async {
    await Clipboard.setData(ClipboardData(text: command));
    _snack('Command copied.');
  }

  Future<void> _toggleAutoRun(V2Config cfg) => _guard(() async {
        final next = await V2ConfigStore.save(cfg.copyWith(autoRunSafeBlockers: !cfg.autoRunSafeBlockers));
        _snack(next.autoRunSafeBlockers
            ? 'Auto-run of safe blockers ON — bootstrap/dependency tasks that pass the policy run without a click.'
            : 'Auto-run of safe blockers OFF — every task waits for your click.');
      });

  Future<void> _addTask() async {
    final titleCtrl = TextEditingController();
    final commandCtrl = TextEditingController();
    final cwdCtrl = TextEditingController(text: _defaultCwd);
    final mono = Theme.of(context).textTheme.bodySmall?.copyWith(fontFamily: 'monospace', height: 1.35);
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Add blocker task'),
          content: SizedBox(
            width: 640,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'A command runs via /bin/sh -c in the cwd. Leave the command empty for a plain manual note you tick off by hand.',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: titleCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'Title', border: OutlineInputBorder(), isDense: true),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: commandCtrl,
                  minLines: 1,
                  maxLines: 4,
                  style: mono,
                  decoration: const InputDecoration(
                      labelText: 'Command (optional)', border: OutlineInputBorder(), isDense: true),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: cwdCtrl,
                  decoration: const InputDecoration(
                      labelText: 'cwd (absolute path)', border: OutlineInputBorder(), isDense: true),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
            ElevatedButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Add')),
          ],
        ),
      );
      if (ok != true || !mounted) return;

      final title = titleCtrl.text.trim();
      final command = commandCtrl.text.trim();
      final cwdRaw = cwdCtrl.text.trim();
      final cwd = cwdRaw.isEmpty ? _defaultCwd : cwdRaw;
      if (title.isEmpty && command.isEmpty) {
        _snack('Give the task a title or a command.', error: true);
        return;
      }

      await _guard(() async {
        final project = _projectNameFor(cwd);
        final task = BlockerTask.create(
          origin: BlockerOrigin.manual,
          kind: command.isEmpty ? BlockerKind.manual : BlockerKind.command,
          title: title.isEmpty ? command : title,
          planId: widget.planId,
          projectName: project,
          projectRoot: project.isEmpty ? '' : '${_ws!.workspaceRoot}/$project',
          cwd: cwd,
          command: command,
          reason: 'added by hand in the blocker sheet',
        );
        final stored = await _store.add(_root, [task]);
        if (stored.any((t) => t.id == task.id)) {
          _snack('Task "${task.title}" added.');
        } else {
          _snack('An open task with the same cwd + command already exists — nothing added.', error: true);
        }
      });
    } finally {
      titleCtrl.dispose();
      commandCtrl.dispose();
      cwdCtrl.dispose();
    }
  }

  Future<void> _continueRun(List<BlockerTask> tasks) async {
    final cb = widget.onContinueRun;
    if (cb == null) return;
    final open = BlockerStore.openOf(tasks, planId: widget.planId);
    if (open.isNotEmpty) {
      _snack('${open.length} blocker task(s) still open — run or skip them first.', error: true);
      return;
    }
    if (!widget.embedded && mounted) Navigator.of(context).pop();
    await cb();
  }

  // ---------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<BlockerTask>>(
      valueListenable: _store.tasksNotifier,
      builder: (context, tasks, _) => ValueListenableBuilder<String?>(
        valueListenable: BlockerRunner.runningTaskId,
        builder: (context, runningId, __) => ValueListenableBuilder<V2Config>(
          valueListenable: V2ConfigStore.configNotifier,
          builder: (context, config, ___) => Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _header(context, tasks, runningId, config),
                const SizedBox(height: 8),
                const Divider(height: 1),
                Expanded(child: _list(context, tasks, runningId)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context, List<BlockerTask> tasks, String? runningId, V2Config config) {
    final theme = Theme.of(context);
    final open = tasks.where((t) => t.isOpen).length;
    final failed = tasks.where((t) => t.status == BlockerStatus.failed).length;
    final done = tasks.where((t) => t.status == BlockerStatus.done).length;
    final skipped = tasks.where((t) => t.status == BlockerStatus.skipped).length;
    final planOpen = BlockerStore.openOf(tasks, planId: widget.planId).length;
    final planCount = widget.planId == null ? 0 : tasks.where((t) => t.planId == widget.planId).length;
    final visible = _visible(tasks);
    final safeCount = visible.where((t) => t.isOpen && t.isAutoRunnable).length;
    final locked = _busy || runningId != null;
    final autoOn = config.autoRunSafeBlockers;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.checklist_rtl),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Blockers — ${_basename(_root)} ($open open)',
                style: theme.textTheme.titleMedium,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (!widget.embedded)
              IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.of(context).pop()),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Commands run via /bin/sh -c in their cwd (PATH prepended from the config, CI=true). Edit a command before you run it; open and failed tasks pause the run, done and skipped ones do not.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            WorkPlanUi.chip(
              context,
              failed > 0 ? '$open open ($failed failed)' : '$open open',
              color: open > 0 ? Colors.amber.shade800 : Colors.grey,
              icon: Icons.radio_button_unchecked,
            ),
            WorkPlanUi.chip(context, '$done done', color: Colors.green.shade700, icon: Icons.check),
            WorkPlanUi.chip(context, '$skipped skipped', color: Colors.grey, icon: Icons.remove),
            Tooltip(
              message: autoOn
                  ? 'Auto-run ON: safe bootstrap/dependency blockers run without a click (tap to switch off)'
                  : 'Auto-run OFF: every blocker waits for your click (tap to switch on)',
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: locked ? null : () => _toggleAutoRun(config),
                child: WorkPlanUi.chip(
                  context,
                  autoOn ? 'auto-run ON' : 'auto-run OFF',
                  color: autoOn ? Colors.teal : Colors.grey,
                  icon: Icons.bolt,
                ),
              ),
            ),
            ElevatedButton.icon(
              onPressed: locked || safeCount == 0 ? null : () => _runAllSafe(visible),
              icon: const Icon(Icons.playlist_play, size: 18),
              label: Text('Run all safe ($safeCount)'),
            ),
            OutlinedButton.icon(
              onPressed: locked ? null : _addTask,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add task'),
            ),
            if (widget.onContinueRun != null)
              Tooltip(
                message: planOpen == 0
                    ? 'Nothing blocks the plan — resume the run'
                    : 'blocked: $planOpen task(s) open — run or skip them first',
                child: ElevatedButton.icon(
                  onPressed: locked || planOpen > 0 ? null : () => _continueRun(tasks),
                  icon: const Icon(Icons.fast_forward, size: 18),
                  label: const Text('Continue run'),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ChoiceChip(
              label: Text('all (${tasks.length})'),
              selected: _filter == _Filter.all,
              onSelected: (_) => setState(() => _filter = _Filter.all),
            ),
            ChoiceChip(
              label: Text('open ($open)'),
              selected: _filter == _Filter.open,
              onSelected: (_) => setState(() => _filter = _Filter.open),
            ),
            if (widget.planId != null)
              ChoiceChip(
                label: Text('this plan ($planCount)'),
                selected: _filter == _Filter.plan,
                onSelected: (_) => setState(() => _filter = _Filter.plan),
              ),
          ],
        ),
      ],
    );
  }

  Widget _list(BuildContext context, List<BlockerTask> tasks, String? runningId) {
    final theme = Theme.of(context);
    final visible = _visible(tasks);
    if (visible.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            tasks.isEmpty
                ? 'No blocker tasks for this workspace yet.'
                : 'No task matches the filter.',
            style: theme.textTheme.bodyMedium,
          ),
        ),
      );
    }

    final locked = _busy || runningId != null;
    final children = <Widget>[];
    for (final g in _groups(visible)) {
      children.add(Padding(
        padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
        child: Text(
          '${g.origin.label}${g.project.isEmpty ? '' : ' · ${g.project}'} (${g.tasks.length})',
          style: theme.textTheme.labelLarge,
        ),
      ));
      for (final t in g.tasks) {
        children.add(_taskCard(context, t, locked: locked, runningId: runningId));
      }
    }
    return ListView(padding: const EdgeInsets.only(bottom: 24), children: children);
  }

  Widget _taskCard(BuildContext context, BlockerTask t, {required bool locked, required String? runningId}) {
    final theme = Theme.of(context);
    final running = runningId == t.id || t.isRunning;
    final controller = t.kind == BlockerKind.command ? _controllerFor(t) : null;
    final commandText = (controller?.text ?? t.command).trim();
    final live = _live[t.id];
    final logText = running && live != null ? live.toString() : t.log;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _statusIcon(t, running, theme),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(t.title.isEmpty ? '(untitled)' : t.title,
                      style: theme.textTheme.titleSmall, overflow: TextOverflow.ellipsis),
                ),
                if (t.status == BlockerStatus.failed)
                  WorkPlanUi.chip(context, 'exit ${t.exitCode ?? '?'}',
                      color: theme.colorScheme.error, icon: Icons.error_outline),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                WorkPlanUi.chip(context, t.origin.label, icon: Icons.label_outline),
                if (t.projectName.trim().isNotEmpty)
                  WorkPlanUi.chip(context, t.projectName.trim(), icon: Icons.folder_outlined),
                WorkPlanUi.chip(context, t.kind.label),
                if (t.wpIndex != null) WorkPlanUi.chip(context, 'WP ${t.wpIndex}'),
                if (t.kind == BlockerKind.command) _safetyChip(context, commandText),
                if (t.kind == BlockerKind.seed)
                  WorkPlanUi.chip(context, 'safe (seed files)',
                      color: Colors.green.shade700, icon: Icons.verified_user_outlined),
              ],
            ),
            if (t.reason.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(t.reason.trim(), style: theme.textTheme.bodySmall),
            ],
            if (t.note.trim().isNotEmpty) ...[
              const SizedBox(height: 4),
              Text('note: ${t.note.trim()}',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: Colors.amber.shade900, fontStyle: FontStyle.italic)),
            ],
            if (controller != null) ...[
              const SizedBox(height: 8),
              Focus(
                onFocusChange: (has) {
                  if (!has) _saveCommand(t.id);
                },
                child: TextField(
                  controller: controller,
                  enabled: !running,
                  minLines: 1,
                  maxLines: 4,
                  style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace', height: 1.35),
                  decoration: const InputDecoration(
                    labelText: 'command (editable — runs via /bin/sh -c in cwd)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ],
            if (t.kind == BlockerKind.seed) ...[
              const SizedBox(height: 8),
              _SeedFileList(task: t),
            ],
            const SizedBox(height: 6),
            Text('cwd: ${t.cwd.isEmpty ? '(none)' : t.cwd}',
                style: theme.textTheme.bodySmall, overflow: TextOverflow.ellipsis),
            _logBox(context, t, logText, running),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _actions(context, t, commandText, locked: locked, running: running),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _actions(BuildContext context, BlockerTask t, String commandText,
      {required bool locked, required bool running}) {
    final theme = Theme.of(context);
    final disabled = locked || running;
    final out = <Widget>[];

    if (t.kind != BlockerKind.manual) {
      out.add(ElevatedButton.icon(
        onPressed: disabled ? null : () => _run(t),
        icon: running
            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.play_arrow, size: 18),
        label: Text(running ? 'Running…' : (t.isTerminal ? 'Run again' : 'Run')),
      ));
    }
    if (!running && t.status != BlockerStatus.done) {
      out.add(TextButton.icon(
        onPressed: disabled ? null : () => _markDone(t),
        icon: const Icon(Icons.check, size: 18),
        label: const Text('Mark done'),
      ));
    }
    if (!running && t.isOpen) {
      out.add(TextButton.icon(
        onPressed: disabled ? null : () => _skip(t),
        icon: const Icon(Icons.skip_next, size: 18),
        label: const Text('Skip'),
      ));
    }
    if (!running &&
        (t.status == BlockerStatus.done ||
            t.status == BlockerStatus.failed ||
            t.status == BlockerStatus.skipped)) {
      out.add(TextButton.icon(
        onPressed: disabled ? null : () => _reopen(t),
        icon: const Icon(Icons.undo, size: 18),
        label: const Text('Reopen'),
      ));
    }
    if (commandText.isNotEmpty) {
      out.add(TextButton.icon(
        onPressed: () => _copy(commandText),
        icon: const Icon(Icons.copy, size: 18),
        label: const Text('Copy command'),
      ));
    }
    if (t.origin == BlockerOrigin.manual || t.kind == BlockerKind.manual) {
      out.add(TextButton.icon(
        onPressed: disabled ? null : () => _delete(t),
        icon: Icon(Icons.delete_outline, size: 18, color: theme.colorScheme.error),
        label: Text('Delete', style: TextStyle(color: theme.colorScheme.error)),
      ));
    }
    return out;
  }

  Widget _statusIcon(BlockerTask t, bool running, ThemeData theme) {
    if (running || t.status == BlockerStatus.running) {
      return const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2));
    }
    switch (t.status) {
      case BlockerStatus.open:
        return const Icon(Icons.radio_button_unchecked, size: 20, color: Colors.grey);
      case BlockerStatus.running:
        return const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2));
      case BlockerStatus.done:
        return Icon(Icons.check_circle, size: 20, color: Colors.green.shade700);
      case BlockerStatus.failed:
        return Icon(Icons.error_outline, size: 20, color: theme.colorScheme.error);
      case BlockerStatus.skipped:
        return const Icon(Icons.remove_circle_outline, size: 20, color: Colors.grey);
    }
  }

  Widget _safetyChip(BuildContext context, String command) {
    final reason = BlockerCommandPolicy.reason(command);
    if (reason == null) {
      return WorkPlanUi.chip(context, 'safe', color: Colors.green.shade700, icon: Icons.verified_user_outlined);
    }
    return WorkPlanUi.chip(context, 'needs click: $reason', color: Colors.amber.shade800, icon: Icons.touch_app_outlined);
  }

  Widget _logBox(BuildContext context, BlockerTask t, String text, bool running) {
    if (text.trim().isEmpty && !running) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final title = running
        ? 'log (live)'
        : 'log (last run${t.exitCode == null ? '' : ', exit ${t.exitCode}'})';
    return ExpansionTile(
      key: ValueKey('${t.id}:${t.status.name}:${running ? 'live' : 'stored'}'),
      dense: true,
      tilePadding: EdgeInsets.zero,
      initiallyExpanded: running || t.status == BlockerStatus.failed,
      title: Text(title, style: theme.textTheme.bodySmall),
      children: [
        Container(
          width: double.infinity,
          constraints: const BoxConstraints(maxHeight: 280),
          padding: const EdgeInsets.all(8),
          color: theme.colorScheme.surfaceVariant.withOpacity(0.4),
          child: SingleChildScrollView(
            child: SelectableText(
              text.trim().isEmpty ? '(no output yet)' : text,
              style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace', fontSize: 11, height: 1.35),
            ),
          ),
        ),
      ],
    );
  }
}

/// The seed files of a seed task, with '(replaces existing file)' where the
/// target already exists under the task's cwd.
class _SeedFileList extends StatefulWidget {
  const _SeedFileList({required this.task});

  final BlockerTask task;

  @override
  State<_SeedFileList> createState() => _SeedFileListState();
}

class _SeedFileListState extends State<_SeedFileList> {
  Future<Set<String>>? _future;
  String? _key;

  Future<Set<String>> _load() async {
    final out = <String>{};
    final cwd = widget.task.cwd;
    if (cwd.isEmpty) return out;
    for (final k in widget.task.seedFiles.keys) {
      try {
        if (await File('$cwd/$k').exists()) out.add(k);
      } catch (_) {}
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final key = '${widget.task.id}|${widget.task.updatedAt.toIso8601String()}';
    if (key != _key) {
      _key = key;
      _future = _load();
    }
    final keys = widget.task.seedFiles.keys.toList()..sort();
    final mono = theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace');

    return FutureBuilder<Set<String>>(
      future: _future,
      builder: (context, snap) {
        final existing = snap.data ?? const <String>{};
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${keys.length} seed file(s) — written under cwd', style: theme.textTheme.labelSmall),
            for (final k in keys)
              Text('• $k${existing.contains(k) ? '  (replaces existing file)' : ''}', style: mono),
          ],
        );
      },
    );
  }
}
