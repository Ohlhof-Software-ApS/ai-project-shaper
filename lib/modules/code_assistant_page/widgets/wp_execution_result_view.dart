import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/wp_execution_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/services/work_plan_service.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/work_plan_file_applier.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/work_plan_store.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/code_text_view.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/markdown_util.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/work_plan_view_support.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Shaper 2.0 / WP5 — the value moment.
///
/// Generated files of one work package with the inspection verdict per file
/// (replace · new · path mistake? · blocked), line counts, retarget / accept
/// as new / edit path, per-file Apply + Copy, **Apply all**, then Next WP.
///
/// Also reachable without a job ([openFromStore]) — the output JSON is
/// persisted in the plan's meta folder, so an app restart never loses it.
class WpExecutionResultView extends StatefulWidget {
  const WpExecutionResultView({super.key, required this.result, required this.projectRoot});

  final WpExecutionResult result;
  final String projectRoot;

  static Future<void> open(BuildContext context,
      {required WpExecutionResult result, required String projectRoot}) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text('WP ${result.wpIndex} — ${result.wpTitle}')),
          body: WpExecutionResultView(result: result, projectRoot: projectRoot),
        ),
      ),
    );
  }

  /// Re-opens the persisted output of [wpIndex]. Returns false when none exists.
  static Future<bool> openFromStore(
    BuildContext context, {
    required String projectRoot,
    required WorkPlan plan,
    required int wpIndex,
  }) async {
    final output = await WorkPlanStore.instance.readWpOutput(projectRoot, plan.id, wpIndex);
    if (output == null) return false;

    final wp = plan.wpByIndex(wpIndex);
    final result = WpExecutionResult(
      planId: plan.id,
      wpIndex: wpIndex,
      wpTitle: wp?.title ?? 'WP $wpIndex',
      output: output,
      commitMessage: 'WP $wpIndex: ${wp?.title ?? ''}'.trim(),
    );

    if (!context.mounted) return true;
    await open(context, result: result, projectRoot: projectRoot);
    return true;
  }

  @override
  State<WpExecutionResultView> createState() => _WpExecutionResultViewState();
}

class _FileRow {
  final GeneratedFile file;
  final FileApplyInspection? inspection;

  const _FileRow(this.file, this.inspection);

  String get key => file.fileName;
  String get displayPath => inspection?.displayPath ?? file.fileName;
}

class _WpExecutionResultViewState extends State<WpExecutionResultView> {
  final WorkPlanService _service = WorkPlanService.instance;
  final WorkPlanStore _store = WorkPlanStore.instance;
  final ScrollController _codeCtrl = ScrollController();

  WorkPlan? _plan;
  List<FileApplyInspection>? _inspections;
  String? _inspectError;
  bool _inspecting = false;
  bool _busy = false;
  bool _commit = false;
  bool _showSummary = false;
  int _selected = 0;

  final Map<String, String> _pathOverrides = <String, String>{};
  final Set<String> _acceptAsNew = <String>{};
  final Set<String> _writtenKeys = <String>{};
  final List<AppliedFileEntry> _appliedAcc = <AppliedFileEntry>[];
  final List<SkippedFileEntry> _skippedAcc = <SkippedFileEntry>[];
  final List<String> _notes = <String>[];

  WpExecutionResult get _result => widget.result;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final p = await _store.load(widget.projectRoot, _result.planId);
    if (!mounted) return;
    setState(() => _plan = p);
    await _inspect();
  }

  Future<void> _reloadPlan() async {
    final p = await _store.load(widget.projectRoot, _result.planId);
    if (!mounted) return;
    setState(() => _plan = p);
  }

  // ---------------------------------------------------------------------
  // Inspection
  // ---------------------------------------------------------------------

  Future<void> _inspect() async {
    final plan = _plan;
    if (plan == null) {
      setState(() {
        _inspectError =
            'Plan ${_result.planId} not found in the meta store of "${widget.projectRoot}". Files can still be copied.';
      });
      return;
    }

    setState(() {
      _inspecting = true;
      _inspectError = null;
    });

    try {
      final list = await _service.inspectWp(
        plan: plan,
        result: _result,
        pathOverrides: _pathOverrides,
        acceptAsNew: _acceptAsNew,
      );
      if (!mounted) return;
      setState(() {
        _inspections = list;
        _inspecting = false;
        if (_selected >= list.length) _selected = 0;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _inspecting = false;
        _inspectError = 'Inspection failed: $e';
      });
    }
  }

  List<_FileRow> get _rows {
    final ins = _inspections;
    if (ins != null) return ins.map((i) => _FileRow(i.file, i)).toList(growable: false);
    return _result.output.files.map((f) => _FileRow(f, null)).toList(growable: false);
  }

  List<FileApplyInspection> get _applicablePending => (_inspections ?? const <FileApplyInspection>[])
      .where((i) => i.isApplicable && !_writtenKeys.contains(i.file.fileName))
      .toList(growable: false);

  List<FileApplyInspection> get _problemPending => (_inspections ?? const <FileApplyInspection>[])
      .where((i) => !i.isApplicable && !_writtenKeys.contains(i.file.fileName))
      .toList(growable: false);

  // ---------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------

  Future<void> _guard(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } on WorkPlanServiceException catch (e) {
      _snack(e.message, error: true);
    } catch (e) {
      _snack('$e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    WorkPlanUi.snack(context, msg, error: error);
  }

  Future<void> _applyMany(List<FileApplyInspection> batch) async {
    final plan = _plan;
    if (plan == null) throw const WorkPlanServiceException('Plan not loaded — cannot apply.');
    if (batch.isEmpty) throw const WorkPlanServiceException('Nothing to apply.');

    final outcome = await _service.applyWp(plan: plan, result: _result, inspections: batch, commit: _commit);

    _appliedAcc.addAll(outcome.report.applied);
    _skippedAcc.addAll(outcome.report.skipped);

    for (final ins in batch) {
      if (outcome.report.applied.any((a) => a.relPath == ins.normalizedRelPath)) {
        _writtenKeys.add(ins.file.fileName);
      }
    }

    _result.applyReport = WorkPlanApplyReport(
      at: outcome.report.at,
      effectiveRootPath: outcome.report.effectiveRootPath,
      applied: List<AppliedFileEntry>.from(_appliedAcc),
      skipped: List<SkippedFileEntry>.from(_skippedAcc),
    );

    _notes.addAll(outcome.commits.map((c) => 'Commit: $c'));
    _notes.addAll(outcome.commitErrors.map((e) => 'Commit error: $e'));

    _plan = outcome.plan;

    final sb = StringBuffer(
        '${outcome.report.writtenCount} file(s) written, ${outcome.report.skipped.length} skipped.');
    if (outcome.markedApplied) sb.write(' WP ${_result.wpIndex} marked applied.');
    if (outcome.commits.isNotEmpty) sb.write(' ${outcome.commits.length} commit(s).');
    if (outcome.commitErrors.isNotEmpty) sb.write(' Commit issues: ${outcome.commitErrors.length}.');
    _snack(sb.toString(), error: outcome.commitErrors.isNotEmpty);

    await _inspect();
  }

  Future<void> _applyAll() => _guard(() async {
        final applicable = _applicablePending;
        final problems = _problemPending;

        if (applicable.isEmpty) {
          throw const WorkPlanServiceException(
            'Nothing applicable to apply — retarget or accept the flagged paths first, or copy them manually.',
          );
        }

        if (problems.isNotEmpty) {
          final ok = await WorkPlanUi.confirm(
            context,
            'Apply ${applicable.length} of ${applicable.length + problems.length} files?',
            '${problems.length} file(s) are flagged and will be skipped:\n\n'
                '${problems.map((p) => '• ${p.displayPath} — ${p.kind.label}').join('\n')}\n\n'
                'You can retarget or accept them afterwards and apply again.',
            confirmLabel: 'Apply ${applicable.length}',
          );
          if (!ok) return;
        }

        await _applyMany(applicable);
      });

  Future<void> _applyOne(FileApplyInspection ins) => _guard(() => _applyMany([ins]));

  Future<void> _retarget(FileApplyInspection ins, String suggestion) => _guard(() async {
        _pathOverrides[ins.file.fileName] = suggestion;
        _acceptAsNew.remove(ins.file.fileName);
        await _inspect();
      });

  Future<void> _acceptNew(FileApplyInspection ins) => _guard(() async {
        _acceptAsNew.add(ins.file.fileName);
        await _inspect();
      });

  Future<void> _editPath(FileApplyInspection ins) => _guard(() async {
        final path = await WorkPlanUi.promptText(
          context,
          title: 'Target path for ${ins.file.fileName}',
          description:
              'Project-relative (workspace-relative in cross-project configs), inside a writable scope.',
          initial: ins.displayPath,
          confirmLabel: 'Use path',
        );
        if (path == null) return;
        final t = path.trim();
        if (t.isEmpty || t == ins.file.fileName) {
          _pathOverrides.remove(ins.file.fileName);
        } else {
          _pathOverrides[ins.file.fileName] = t;
        }
        _acceptAsNew.remove(ins.file.fileName);
        await _inspect();
      });

  Future<void> _copy(GeneratedFile file) async {
    await Clipboard.setData(ClipboardData(text: file.code));
    _snack('Copied ${file.fileName}');
  }

  Future<void> _copyAllAsMarkdown() async {
    final sb = StringBuffer();
    for (final f in _result.output.files) {
      final lang = WorkPlanUi.languageForPath(f.fileName);
      sb
        ..writeln('### ${f.fileName}')
        ..writeln()
        ..writeln('```$lang')
        ..writeln(f.code)
        ..writeln('```')
        ..writeln();
    }
    await Clipboard.setData(ClipboardData(text: sb.toString()));
    _snack('Copied ${_result.output.files.length} file(s) as markdown.');
  }

  Future<void> _nextWp() => _guard(() async {
        await _reloadPlan();
        final plan = _plan;
        if (plan == null) throw const WorkPlanServiceException('Plan not loaded.');

        final next = plan.nextPendingWp;
        if (next == null) {
          throw const WorkPlanServiceException('No pending work package left. Review or revise the plan.');
        }

        if (plan.openAssumptionCount > 0) {
          final ok = await WorkPlanUi.confirm(
            context,
            '${plan.openAssumptionCount} assumption(s) still open',
            'Accept all recommendations and run WP ${next.index} "${next.title}"?',
            confirmLabel: 'Accept all & run',
          );
          if (!ok) return;
        }

        final hint = await WorkPlanUi.promptText(
          context,
          title: 'Run WP ${next.index} — ${next.title}',
          description: 'Optional note for the executor. Leave empty for none.',
          minLines: 3,
          confirmLabel: 'Run',
        );
        if (hint == null) return;
        final h = hint.trim().isEmpty ? null : hint.trim();

        final handle = plan.openAssumptionCount > 0
            ? await _service.confirmAllAndRunNext(plan: plan, hint: h)
            : await _service.executeWp(plan: plan, index: next.index, hint: h);

        if (handle == null) return;
        _snack('WP ${next.index} running — watch the job list.');
        if (mounted) Navigator.of(context).maybePop();
      });

  Future<void> _review() => _guard(() async {
        await _reloadPlan();
        final plan = _plan;
        if (plan == null) throw const WorkPlanServiceException('Plan not loaded.');

        final focus = await WorkPlanUi.promptText(
          context,
          title: 'Review "${plan.name}" against the code',
          description:
              'Your focus: doubts, "did we not implement X?", flows to trace. Empty = value moment + all deliverables.',
          minLines: 5,
          confirmLabel: 'Review',
        );
        if (focus == null) return;

        final job = await _service.review(plan: plan, focus: focus);
        if (job == null) return;
        _snack('Reviewing — watch the job list.');
        if (mounted) Navigator.of(context).maybePop();
      });

  Future<void> _skip() => _guard(() async {
        final plan = _plan;
        if (plan == null) throw const WorkPlanServiceException('Plan not loaded.');
        final ok = await WorkPlanUi.confirm(
          context,
          'Skip WP ${_result.wpIndex}?',
          'The WP is marked skipped; its generated files stay in the meta store and can be re-opened.',
          confirmLabel: 'Skip',
        );
        if (!ok) return;
        _plan = await _service.skipWp(plan: plan, index: _result.wpIndex);
        _snack('WP ${_result.wpIndex} skipped.');
      });

  Future<void> _discard() => _guard(() async {
        final plan = _plan;
        if (plan == null) throw const WorkPlanServiceException('Plan not loaded.');
        final ok = await WorkPlanUi.confirm(
          context,
          'Discard output of WP ${_result.wpIndex}?',
          'The WP goes back to pending (nothing on disk is touched). Re-run it to get a fresh output.',
          confirmLabel: 'Discard',
        );
        if (!ok) return;
        _plan = await _service.discardWpOutput(plan: plan, index: _result.wpIndex);
        _snack('WP ${_result.wpIndex} output discarded — back to pending.');
        if (mounted) Navigator.of(context).maybePop();
      });

  // ---------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    final wp = plan?.wpByIndex(_result.wpIndex);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _toolbar(context, plan, wp),
        const Divider(height: 1),
        Expanded(
          child: Row(
            children: [
              _fileList(context),
              const VerticalDivider(width: 1),
              Expanded(child: _showSummary ? _summaryPane(context, wp) : _filePane(context)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _toolbar(BuildContext context, WorkPlan? plan, WorkPackage? wp) {
    final theme = Theme.of(context);
    final ins = _inspections ?? const <FileApplyInspection>[];

    int count(FileApplyKind k) => ins.where((i) => i.kind == k).length;

    final applicable = _applicablePending.length;
    final wpDone = wp != null && wp.isDone;
    final canProceed = wpDone || _writtenKeys.isNotEmpty;
    final next = plan?.nextPendingWp;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (wp != null)
                WorkPlanUi.chip(context, 'WP ${wp.index} ${wp.status.label}',
                    color: WorkPlanUi.wpStatusColor(wp.status, theme)),
              WorkPlanUi.chip(context, '${_result.output.files.length} file(s)'),
              if (ins.isNotEmpty) ...[
                WorkPlanUi.chip(context, '${count(FileApplyKind.replace)} replace',
                    color: WorkPlanUi.applyKindColor(FileApplyKind.replace, theme)),
                WorkPlanUi.chip(context, '${count(FileApplyKind.create)} new',
                    color: WorkPlanUi.applyKindColor(FileApplyKind.create, theme)),
                if (count(FileApplyKind.possiblePathMistake) > 0)
                  WorkPlanUi.chip(context, '${count(FileApplyKind.possiblePathMistake)} path mistake?',
                      color: WorkPlanUi.applyKindColor(FileApplyKind.possiblePathMistake, theme)),
                if (count(FileApplyKind.blocked) > 0)
                  WorkPlanUi.chip(context, '${count(FileApplyKind.blocked)} blocked',
                      color: WorkPlanUi.applyKindColor(FileApplyKind.blocked, theme)),
              ],
              if (_writtenKeys.isNotEmpty)
                WorkPlanUi.chip(context, '${_writtenKeys.length} written',
                    color: Colors.green.shade700, icon: Icons.check),
              if (_result.output.manualTasks.isNotEmpty)
                WorkPlanUi.chip(context, '${_result.output.manualTasks.length} manual task(s) parked',
                    icon: Icons.checklist),
              if (_inspecting) WorkPlanUi.chip(context, 'inspecting…', icon: Icons.hourglass_top),
              if (_inspectError != null)
                WorkPlanUi.chip(context, 'inspection failed',
                    color: theme.colorScheme.error, icon: Icons.error_outline),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ElevatedButton.icon(
                onPressed: _busy || _inspecting || applicable == 0 ? null : _applyAll,
                icon: const Icon(Icons.done_all, size: 18),
                label: Text(applicable == 0 ? 'Nothing to apply' : 'Apply all ($applicable)'),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Checkbox(
                      value: _commit, onChanged: _busy ? null : (v) => setState(() => _commit = v ?? false)),
                  Text('commit after apply', style: theme.textTheme.bodySmall),
                ],
              ),
              TextButton.icon(
                onPressed: _busy || _inspecting ? null : () => _guard(_inspect),
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Re-inspect'),
              ),
              TextButton.icon(
                onPressed: () => setState(() => _showSummary = !_showSummary),
                icon: Icon(_showSummary ? Icons.folder_open : Icons.notes, size: 18),
                label: Text(_showSummary ? 'Files' : 'Summary & tasks'),
              ),
              if (canProceed)
                ElevatedButton.icon(
                  onPressed: _busy || next == null ? null : _nextWp,
                  icon: const Icon(Icons.play_arrow, size: 18),
                  label: Text(next == null ? 'No pending WP' : 'Next WP (${next.index})'),
                ),
              if (canProceed)
                OutlinedButton.icon(
                  onPressed: _busy ? null : _review,
                  icon: const Icon(Icons.fact_check_outlined, size: 18),
                  label: const Text('Review…'),
                ),
              PopupMenuButton<String>(
                tooltip: 'More',
                enabled: !_busy,
                onSelected: (v) {
                  switch (v) {
                    case 'copy_md':
                      _copyAllAsMarkdown();
                      break;
                    case 'skip':
                      _skip();
                      break;
                    case 'discard':
                      _discard();
                      break;
                  }
                },
                itemBuilder: (ctx) => [
                  const PopupMenuItem(value: 'copy_md', child: Text('Copy all files as markdown')),
                  if (wp != null && wp.status != WorkPackageStatus.running)
                    const PopupMenuItem(value: 'skip', child: Text('Skip this WP')),
                  if (wp != null &&
                      (wp.status == WorkPackageStatus.generated || wp.status == WorkPackageStatus.failed))
                    const PopupMenuItem(value: 'discard', child: Text('Discard output → pending')),
                ],
              ),
            ],
          ),
          if (_inspectError != null) ...[
            const SizedBox(height: 8),
            Text(_inspectError!, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error)),
          ],
        ],
      ),
    );
  }

  Widget _fileList(BuildContext context) {
    final theme = Theme.of(context);
    final rows = _rows;

    return Container(
      width: 340,
      color: theme.colorScheme.surfaceVariant.withOpacity(0.35),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            alignment: Alignment.centerLeft,
            child: Text('Files (${rows.length})', style: theme.textTheme.titleSmall),
          ),
          const Divider(height: 1),
          Expanded(
            child: rows.isEmpty
                ? const Center(child: Text('No files returned'))
                : ListView.builder(
                    itemCount: rows.length,
                    itemBuilder: (context, i) {
                      final row = rows[i];
                      final ins = row.inspection;
                      final written = _writtenKeys.contains(row.key);
                      final selected = !_showSummary && i == _selected;

                      final Widget leading;
                      if (written) {
                        leading = Icon(Icons.check_circle, size: 20, color: Colors.green.shade700);
                      } else if (ins == null) {
                        leading = const Icon(Icons.insert_drive_file_outlined, size: 20);
                      } else {
                        leading = Icon(WorkPlanUi.applyKindIcon(ins.kind),
                            size: 20, color: WorkPlanUi.applyKindColor(ins.kind, theme));
                      }

                      final subtitle = ins == null
                          ? '${row.file.lineCount} lines · not inspected'
                          : '${written ? 'written · ' : ''}${ins.kind.label} · ${ins.lineCountLabel}';

                      return Material(
                        color: selected ? theme.colorScheme.primary.withOpacity(0.12) : Colors.transparent,
                        child: ListTile(
                          dense: true,
                          leading: leading,
                          title: Text(
                            row.displayPath,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontWeight: selected ? FontWeight.w600 : FontWeight.w400),
                          ),
                          subtitle: Text(subtitle, style: theme.textTheme.bodySmall),
                          onTap: () => setState(() {
                            _selected = i;
                            _showSummary = false;
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (_codeCtrl.hasClients) _codeCtrl.jumpTo(0);
                            });
                          }),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _filePane(BuildContext context) {
    final theme = Theme.of(context);
    final rows = _rows;
    if (rows.isEmpty) return const Center(child: Text('No files to display'));

    final row = rows[_selected.clamp(0, rows.length - 1)];
    final ins = row.inspection;
    final written = _writtenKeys.contains(row.key);
    final override = _pathOverrides[row.key];

    Color reasonColor = theme.colorScheme.onSurfaceVariant;
    if (ins != null) {
      if (ins.kind == FileApplyKind.blocked) reasonColor = theme.colorScheme.error;
      if (ins.kind == FileApplyKind.possiblePathMistake) reasonColor = Colors.amber.shade900;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: theme.colorScheme.surfaceVariant.withOpacity(0.6),
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (ins != null)
                    WorkPlanUi.chip(context, written ? 'written' : ins.kind.label,
                        color: written ? Colors.green.shade700 : WorkPlanUi.applyKindColor(ins.kind, theme),
                        icon: written ? Icons.check : WorkPlanUi.applyKindIcon(ins.kind)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SelectableText(row.displayPath, style: theme.textTheme.titleSmall, maxLines: 2),
                  ),
                  const SizedBox(width: 8),
                  Text(ins?.lineCountLabel ?? '${row.file.lineCount} lines',
                      style: theme.textTheme.bodySmall),
                ],
              ),
              if (override != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('retargeted from ${row.file.fileName}', style: theme.textTheme.bodySmall),
                ),
              if (ins != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(ins.reason, style: theme.textTheme.bodySmall?.copyWith(color: reasonColor)),
                ),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: _actionsFor(ins, row.file, written)),
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
            child: Scrollbar(
              controller: _codeCtrl,
              thumbVisibility: true,
              child: CodeTextView(text: row.file.code, controller: _codeCtrl, showScrollbar: false),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _actionsFor(FileApplyInspection? ins, GeneratedFile file, bool written) {
    final out = <Widget>[];

    if (ins != null) {
      if (ins.isApplicable) {
        out.add(ElevatedButton.icon(
          onPressed: _busy ? null : () => _applyOne(ins),
          icon: const Icon(Icons.save_alt, size: 18),
          label: Text(written
              ? 'Apply again'
              : ins.kind == FileApplyKind.create
                  ? 'Create file'
                  : 'Replace file'),
        ));
      }

      for (final s in ins.suggestions) {
        out.add(OutlinedButton.icon(
          onPressed: _busy ? null : () => _retarget(ins, s),
          icon: const Icon(Icons.alt_route, size: 18),
          label: Text('Retarget → $s'),
        ));
      }

      if (ins.kind == FileApplyKind.possiblePathMistake) {
        out.add(OutlinedButton.icon(
          onPressed: _busy ? null : () => _acceptNew(ins),
          icon: const Icon(Icons.add_circle_outline, size: 18),
          label: const Text('Accept as new file'),
        ));
      }

      out.add(TextButton.icon(
        onPressed: _busy ? null : () => _editPath(ins),
        icon: const Icon(Icons.edit, size: 18),
        label: const Text('Edit path…'),
      ));
    }

    out.add(TextButton.icon(
      onPressed: () => _copy(file),
      icon: const Icon(Icons.copy, size: 18),
      label: const Text('Copy code'),
    ));

    return out;
  }

  Widget _summaryPane(BuildContext context, WorkPackage? wp) {
    final theme = Theme.of(context);
    final report = _result.applyReport;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(40, 20, 40, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('WP ${_result.wpIndex} — ${_result.wpTitle}', style: theme.textTheme.titleMedium),
          if (wp != null && wp.deliverable.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text('Deliverable: ${wp.deliverable}', style: theme.textTheme.bodySmall),
          ],
          const SizedBox(height: 16),
          Text('Executor summary', style: theme.textTheme.titleSmall),
          const SizedBox(height: 6),
          MarkdownRender(
              markdown: _result.output.summary.trim().isEmpty ? '_(none)_' : _result.output.summary),
          const SizedBox(height: 16),
          Text('Parked manual tasks (${_result.output.manualTasks.length})',
              style: theme.textTheme.titleSmall),
          const SizedBox(height: 6),
          if (_result.output.manualTasks.isEmpty)
            Text('(none)', style: theme.textTheme.bodySmall)
          else
            for (final t in _result.output.manualTasks) Text('• $t'),
          const SizedBox(height: 16),
          Text('Apply report', style: theme.textTheme.titleSmall),
          const SizedBox(height: 6),
          if (report == null)
            Text('Nothing applied in this session yet.', style: theme.textTheme.bodySmall)
          else
            MarkdownRender(markdown: report.toMarkdown()),
          if (_notes.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (final n in _notes) Text('• $n', style: theme.textTheme.bodySmall),
          ],
        ],
      ),
    );
  }
}
