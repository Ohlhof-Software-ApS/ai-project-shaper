import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/work_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/model_pricing.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/services/work_plan_asset_service.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/services/work_plan_service.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/work_plan_store.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/markdown_util.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/work_plan_view_support.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/wp_execution_result_view.dart';
import 'package:ai_project_shaper/modules/editor_browser/presentation/pages/editor_file_picker_modal_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Shaper 2.0: the plan artifact as a working view.
///
/// Used for craft/revise job results (dispatcher) and for "View plan" from the
/// build panel ([open]). Always renders the live plan from the store.
///
/// Tabs: Overview (incl. AI calls & cost) · Assumptions · Work packages ·
/// Assets (exists/missing, generate, place) · Manual tasks · History.
class WorkPlanResultView extends StatefulWidget {
  const WorkPlanResultView({
    super.key,
    required this.projectRoot,
    required this.planId,
    this.fallbackPlan,
    this.changeSummary = '',
    this.kind,
  });

  final String projectRoot;
  final String planId;
  final WorkPlan? fallbackPlan;
  final String changeSummary;
  final WorkPlanResultKind? kind;

  static Future<void> open(
    BuildContext context, {
    required String projectRoot,
    required String planId,
    WorkPlan? fallbackPlan,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(fallbackPlan?.name ?? 'Work plan')),
          body: WorkPlanResultView(projectRoot: projectRoot, planId: planId, fallbackPlan: fallbackPlan),
        ),
      ),
    );
  }

  @override
  State<WorkPlanResultView> createState() => _WorkPlanResultViewState();
}

class _WorkPlanResultViewState extends State<WorkPlanResultView> {
  final WorkPlanService _service = WorkPlanService.instance;
  final WorkPlanAssetService _assets = WorkPlanAssetService.instance;
  final TextEditingController _newTaskCtrl = TextEditingController();

  bool _busy = false;
  bool _placeGenerated = true;

  String? _assetsKey;
  Future<Map<String, bool>>? _assetsFuture;
  int _assetsRefresh = 0;

  String? _callsKey;
  Future<List<AiCallLogEntry>>? _callsFuture;

  @override
  void dispose() {
    _newTaskCtrl.dispose();
    super.dispose();
  }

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

  void _popToPage() {
    if (mounted) Navigator.of(context).maybePop();
  }

  Future<String?> _askHint(String title) {
    return WorkPlanUi.promptText(
      context,
      title: title,
      description: 'Optional note for the executor of this work package. Leave empty for none.',
      hint: 'e.g. "keep the old widget names", "the config file moved to …"',
      minLines: 3,
      confirmLabel: 'Run',
    );
  }

  Future<void> _runWp(WorkPlan plan, int index, {bool force = false}) => _guard(() async {
        final hint = await _askHint(force ? 'Re-run WP $index (force)' : 'Run WP $index');
        if (hint == null) return;
        final handle = await _service.executeWp(
          plan: plan,
          index: index,
          hint: hint.trim().isEmpty ? null : hint.trim(),
          force: force,
        );
        if (handle == null) return;
        _snack('WP $index running — watch the job list.');
        _popToPage();
      });

  Future<void> _acceptAllAndRun(WorkPlan plan) => _guard(() async {
        final next = plan.nextPendingWp;
        if (next == null) throw const WorkPlanServiceException('No pending work package left.');

        final hint = await _askHint('Accept all open assumptions → run WP ${next.index} "${next.title}"');
        if (hint == null) return;

        final handle = await _service.confirmAllAndRunNext(
          plan: plan,
          hint: hint.trim().isEmpty ? null : hint.trim(),
        );
        if (handle == null) return;
        _snack('Assumptions confirmed, WP ${next.index} running — watch the job list.');
        _popToPage();
      });

  Future<void> _revise(WorkPlan plan) => _guard(() async {
        final notes = await WorkPlanUi.promptText(
          context,
          title: 'Revise plan "${plan.name}"',
          description:
              'Answers to assumptions ("yes to all" / "yes except a2: …"), change requests after testing, re-sorting wishes. Applied/skipped WPs stay untouched.',
          minLines: 8,
          confirmLabel: 'Revise',
        );
        if (notes == null) return;
        final job = await _service.revise(plan: plan, notes: notes);
        if (job == null) return;
        _snack('Revising plan — watch the job list.');
        _popToPage();
      });

  Future<void> _review(WorkPlan plan) => _guard(() async {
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
        _popToPage();
      });

  Future<void> _skip(WorkPlan plan, int index) => _guard(() async {
        await _service.skipWp(plan: plan, index: index);
        _snack('WP $index skipped.');
      });

  Future<void> _discard(WorkPlan plan, int index) => _guard(() async {
        await _service.discardWpOutput(plan: plan, index: index);
        _snack('WP $index output discarded — back to pending.');
      });

  Future<void> _openFiles(WorkPlan plan, int index) => _guard(() async {
        final ok = await WpExecutionResultView.openFromStore(
          context,
          projectRoot: widget.projectRoot,
          plan: plan,
          wpIndex: index,
        );
        if (!ok) _snack('No generated output stored for WP $index.', error: true);
      });

  Future<void> _confirmAll(WorkPlan plan) => _guard(() async {
        await _service.confirmAllOpenAssumptions(plan);
        _snack('All open assumptions confirmed.');
      });

  Future<void> _setAssumption(WorkPlan plan, PlanAssumption a, AssumptionStatus status, {String? note}) =>
      _guard(() async {
        await _service.updateAssumption(plan, a.id, status: status, userNote: note);
      });

  Future<void> _adjust(WorkPlan plan, PlanAssumption a) => _guard(() async {
        final note = await WorkPlanUi.promptText(
          context,
          title: 'Adjust ${a.id}',
          description: a.text,
          hint: 'Your adjustment — the revise stage folds it into the plan.',
          initial: a.userNote,
          minLines: 3,
          confirmLabel: 'Save as adjusted',
        );
        if (note == null) return;
        await _service.updateAssumption(plan, a.id, status: AssumptionStatus.adjusted, userNote: note.trim());
      });

  Future<void> _toggleTask(WorkPlan plan, int position, bool done) => _guard(() async {
        await _service.setManualTaskDone(plan, position, done);
      });

  Future<void> _addTask(WorkPlan plan) => _guard(() async {
        final text = _newTaskCtrl.text.trim();
        if (text.isEmpty) return;
        await _service.addManualTask(plan, text);
        _newTaskCtrl.clear();
      });

  Future<void> _copyMarkdown(WorkPlan plan) async {
    await Clipboard.setData(
        ClipboardData(text: plan.toContextMarkdown(includeDetails: true, includeHistory: true)));
    _snack('Plan markdown copied.');
  }

  // --- Assets ---

  Future<void> _generateAsset(WorkPlan plan, PlannedAsset asset) => _guard(() async {
        _assets.generateAsset(plan: plan, asset: asset, placeIntoProject: _placeGenerated);
        _snack('Generating ${asset.fileName} (${asset.aspectRatio}) — watch the job list'
            '${_placeGenerated ? '; it is placed at ${asset.path} when done.' : '.'}');
      });

  Future<void> _placeAssetFile(WorkPlan plan, PlannedAsset asset) => _guard(() async {
        final picked = await EditorFilePickerModalPage.show(
          context,
          selectedProjectRoot: currentGlobalEditorRootPath,
          maxSelectableFiles: 1,
        );
        if (picked == null || picked.isEmpty) return;
        final placed = await _assets.placeFile(plan: plan, asset: asset, sourceAbsPath: picked.first);
        _snack(
            'Placed at ${placed.relPath}${placed.extensionChanged ? ' — extension differs from the manifest path, adjust the reference' : ''}.');
        setState(() => _assetsRefresh++);
      });

  Future<void> _copyPrompt(PlannedAsset asset) async {
    await Clipboard.setData(ClipboardData(text: asset.prompt));
    _snack('Prompt copied.');
  }

  Future<void> _copyMissingPrompts(WorkPlan plan, Map<String, bool> exists) async {
    final sb = StringBuffer();
    for (final a in plan.assetManifest) {
      if (exists[a.path] == true) continue;
      sb
        ..writeln('### ${a.path} (${a.aspectRatio}, ${a.source.name}) — ${a.purpose}')
        ..writeln(a.prompt.isEmpty ? '(no prompt)' : a.prompt)
        ..writeln();
    }
    if (sb.isEmpty) {
      _snack('All assets exist.');
      return;
    }
    await Clipboard.setData(ClipboardData(text: sb.toString()));
    _snack('Copied prompts of all missing assets.');
  }

  Future<Map<String, bool>> _assetsFor(WorkPlan plan) {
    final key = '${plan.id}|${plan.updatedAt.toIso8601String()}|$_assetsRefresh';
    if (key != _assetsKey) {
      _assetsKey = key;
      _assetsFuture = _assets.existence(plan).catchError((_) => <String, bool>{});
    }
    return _assetsFuture!;
  }

  Future<List<AiCallLogEntry>> _callsFor(WorkPlan plan) {
    final key = '${plan.id}|${plan.updatedAt.toIso8601String()}';
    if (key != _callsKey) {
      _callsKey = key;
      _callsFuture = WorkPlanStore.instance.readCallLog(widget.projectRoot, plan.id);
    }
    return _callsFuture!;
  }

  // ---------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return LiveWorkPlan(
      projectRoot: widget.projectRoot,
      planId: widget.planId,
      fallback: widget.fallbackPlan,
      builder: (context, plan, refresh) {
        if (plan == null) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Plan ${widget.planId} was not found in the meta store of "${widget.projectRoot}". It may have been deleted.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        return DefaultTabController(
          length: 6,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _header(context, plan),
              TabBar(
                isScrollable: true,
                tabs: [
                  const Tab(text: 'Overview'),
                  Tab(text: 'Assumptions (${plan.openAssumptionCount} open)'),
                  Tab(text: 'Work packages (${plan.doneCount}/${plan.workPackages.length})'),
                  Tab(text: 'Assets (${plan.assetManifest.length})'),
                  Tab(text: 'Manual tasks (${plan.openManualTaskCount})'),
                  Tab(text: 'History (${plan.history.length})'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    _overviewTab(context, plan),
                    _assumptionsTab(context, plan),
                    _workPackagesTab(context, plan),
                    _assetsTab(context, plan),
                    _manualTasksTab(context, plan),
                    _historyTab(context, plan),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _header(BuildContext context, WorkPlan plan) {
    final theme = Theme.of(context);
    final next = plan.nextPendingWp;
    final stale = plan.generatedNotApplied;
    final disabled = _busy || plan.hasRunningWp;

    return Container(
      color: theme.colorScheme.surfaceVariant.withOpacity(0.35),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.architecture),
              const SizedBox(width: 8),
              Expanded(
                  child: Text(plan.name, style: theme.textTheme.titleLarge, overflow: TextOverflow.ellipsis)),
              IconButton(
                tooltip: 'Copy plan markdown',
                icon: const Icon(Icons.copy_all),
                onPressed: () => _copyMarkdown(plan),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (widget.kind != null)
                WorkPlanUi.chip(context, widget.kind == WorkPlanResultKind.craft ? 'crafted' : 'revised',
                    icon: Icons.auto_awesome),
              WorkPlanUi.chip(context, plan.status.name, color: WorkPlanUi.planStatusColor(plan.status)),
              WorkPlanUi.chip(context, plan.progressLabel),
              if (plan.openAssumptionCount > 0)
                WorkPlanUi.chip(context, '${plan.openAssumptionCount} assumption(s) open',
                    color: Colors.orange.shade800),
              if (plan.openManualTaskCount > 0)
                WorkPlanUi.chip(context, '${plan.openManualTaskCount} manual task(s)'),
              if (plan.assetManifest.isNotEmpty)
                WorkPlanUi.chip(context, '${plan.assetManifest.length} planned asset(s)',
                    icon: Icons.image_outlined),
              if (stale != null)
                WorkPlanUi.chip(context, 'WP ${stale.index} generated, not applied',
                    color: Colors.amber.shade800),
              if (plan.hasRunningWp) WorkPlanUi.chip(context, 'WP running', color: theme.colorScheme.primary),
              WorkPlanUi.chip(context, 'config ${plan.configName}'),
            ],
          ),
          if (plan.valueMoment.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.flag, size: 16, color: theme.colorScheme.primary),
                const SizedBox(width: 6),
                Expanded(child: Text(plan.valueMoment.trim(), style: theme.textTheme.bodyMedium)),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (next != null && plan.openAssumptionCount > 0)
                ElevatedButton.icon(
                  onPressed: disabled ? null : () => _acceptAllAndRun(plan),
                  icon: const Icon(Icons.done_all, size: 18),
                  label: Text('Accept all open → run WP ${next.index}'),
                ),
              if (next != null && plan.openAssumptionCount == 0)
                ElevatedButton.icon(
                  onPressed: disabled ? null : () => _runWp(plan, next.index),
                  icon: const Icon(Icons.play_arrow, size: 18),
                  label: Text('Run WP ${next.index} — ${next.title}'),
                ),
              OutlinedButton.icon(
                onPressed: disabled ? null : () => _revise(plan),
                icon: const Icon(Icons.edit_note, size: 18),
                label: const Text('Revise with notes…'),
              ),
              OutlinedButton.icon(
                onPressed: disabled ? null : () => _review(plan),
                icon: const Icon(Icons.fact_check_outlined, size: 18),
                label: const Text('Review…'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Tabs
  // ---------------------------------------------------------------------

  Widget _card(BuildContext context, String title, Widget child, {IconData? icon}) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (icon != null) ...[Icon(icon, size: 18), const SizedBox(width: 8)],
                Text(title, style: Theme.of(context).textTheme.titleSmall),
              ],
            ),
            const SizedBox(height: 8),
            child,
          ],
        ),
      ),
    );
  }

  Widget _overviewTab(BuildContext context, WorkPlan plan) {
    final theme = Theme.of(context);
    final scopes = plan.scopeRelPaths.map((s) => s.isEmpty ? '.' : s).join(', ');

    return ListView(
      padding: const EdgeInsets.fromLTRB(40, 20, 40, 40),
      children: [
        if (widget.changeSummary.trim().isNotEmpty)
          _card(context, 'Change summary', MarkdownRender(markdown: widget.changeSummary),
              icon: Icons.difference),
        _card(context, 'Goal', MarkdownRender(markdown: plan.goal.trim().isEmpty ? '_(none)_' : plan.goal),
            icon: Icons.flag_outlined),
        _card(context, 'Value moment',
            SelectableText(plan.valueMoment.trim().isEmpty ? '(none)' : plan.valueMoment.trim()),
            icon: Icons.flag),
        _card(context, 'Core risk',
            SelectableText(plan.coreRisk.trim().isEmpty ? '(none)' : plan.coreRisk.trim()),
            icon: Icons.warning_amber),
        _card(
          context,
          'Visual strategy',
          MarkdownRender(markdown: plan.visualStrategy.trim().isEmpty ? '_(none)_' : plan.visualStrategy),
          icon: Icons.image_outlined,
        ),
        _card(context, 'AI calls, time & cost', _costCard(context, plan), icon: Icons.payments_outlined),
        _card(
          context,
          'Context',
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Config: ${plan.configName} · scopes: $scopes', style: theme.textTheme.bodySmall),
              Text('Project root: ${plan.projectRoot}', style: theme.textTheme.bodySmall),
              if (plan.sourceConversationId != null)
                Text('Source conversation: ${plan.sourceConversationId}', style: theme.textTheme.bodySmall),
              Text(
                  'Created: ${WorkPlanUi.fmtDateTime(plan.createdAt)} · updated: ${WorkPlanUi.fmtDateTime(plan.updatedAt)}',
                  style: theme.textTheme.bodySmall),
              Text('Plan id: ${plan.id}', style: theme.textTheme.bodySmall),
            ],
          ),
          icon: Icons.info_outline,
        ),
      ],
    );
  }

  Widget _costCard(BuildContext context, WorkPlan plan) {
    final theme = Theme.of(context);
    return FutureBuilder<List<AiCallLogEntry>>(
      future: _callsFor(plan),
      builder: (context, snap) {
        final entries = snap.data;
        if (entries == null)
          return const SizedBox(height: 24, child: Center(child: LinearProgressIndicator()));
        final stats = PlanCallStats.from(entries);
        if (stats.calls == 0) {
          return Text('No AI calls logged for this plan yet.', style: theme.textTheme.bodySmall);
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                WorkPlanUi.chip(context, '${stats.calls} call(s)', icon: Icons.call_made),
                WorkPlanUi.chip(context, 'AI time ${ModelPricing.formatDuration(stats.totalDuration)}',
                    icon: Icons.timer_outlined),
                WorkPlanUi.chip(context, '${_k(stats.inputTokens)} in / ${_k(stats.outputTokens)} out tokens',
                    icon: Icons.data_usage),
                WorkPlanUi.chip(context, stats.costLabel, color: Colors.teal, icon: Icons.payments_outlined),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Prices come from the hardcoded ModelPricing map — verify them; wall time of a plan is larger than AI time (apply, review, your own steps).',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            for (final e in entries.reversed)
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  '${WorkPlanUi.fmtDateTime(e.at)} · ${e.label} · ${e.model.isEmpty ? e.provider : e.model} · '
                  '${_k(e.inputTokens)}/${_k(e.outputTokens)} tok · ${ModelPricing.formatDuration(e.duration)}'
                  '${e.retries > 0 ? ' · ${e.retries} retry' : ''} · ${e.costUsd == null ? 'price ?' : '~${ModelPricing.formatUsd(e.costUsd!)}'}',
                  style: theme.textTheme.bodySmall,
                ),
              ),
          ],
        );
      },
    );
  }

  static String _k(int n) => n >= 1000 ? '${(n / 1000).toStringAsFixed(1)}k' : '$n';

  Widget _assumptionsTab(BuildContext context, WorkPlan plan) {
    final theme = Theme.of(context);

    if (plan.assumptions.isEmpty) {
      return const Center(child: Text('No assumptions in this plan.'));
    }

    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(40, 20, 40, 20),
            itemCount: plan.assumptions.length,
            itemBuilder: (context, i) {
              final a = plan.assumptions[i];
              final color = WorkPlanUi.assumptionColor(a.status);

              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          WorkPlanUi.chip(context, a.id, color: color),
                          const SizedBox(width: 6),
                          WorkPlanUi.chip(context, a.status.name, color: color),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SelectableText(a.text, style: theme.textTheme.bodyMedium),
                      if (a.recommendation.trim().isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text('Recommendation: ${a.recommendation.trim()}',
                            style: theme.textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
                      ],
                      if (a.userNote.trim().isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceVariant.withOpacity(0.4),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text('Your note: ${a.userNote.trim()}', style: theme.textTheme.bodySmall),
                        ),
                      ],
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 4,
                        children: [
                          if (a.status != AssumptionStatus.confirmed)
                            TextButton.icon(
                              onPressed:
                                  _busy ? null : () => _setAssumption(plan, a, AssumptionStatus.confirmed),
                              icon: const Icon(Icons.check, size: 16),
                              label: const Text('Confirm recommendation'),
                            ),
                          TextButton.icon(
                            onPressed: _busy ? null : () => _adjust(plan, a),
                            icon: const Icon(Icons.edit, size: 16),
                            label:
                                Text(a.status == AssumptionStatus.adjusted ? 'Edit adjustment' : 'Adjust…'),
                          ),
                          if (a.status != AssumptionStatus.open)
                            TextButton.icon(
                              onPressed: _busy ? null : () => _setAssumption(plan, a, AssumptionStatus.open),
                              icon: const Icon(Icons.undo, size: 16),
                              label: const Text('Reopen'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        if (plan.openAssumptionCount > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(40, 0, 40, 16),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Adjustments are only folded into the plan by "Revise with notes" — confirming alone changes nothing in the packages.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  onPressed: _busy ? null : () => _confirmAll(plan),
                  icon: const Icon(Icons.done_all, size: 18),
                  label: Text('Confirm all open (${plan.openAssumptionCount})'),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _workPackagesTab(BuildContext context, WorkPlan plan) {
    final theme = Theme.of(context);
    final disabled = _busy || plan.hasRunningWp;

    if (plan.workPackages.isEmpty) {
      return const Center(child: Text('No work packages in this plan.'));
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(40, 20, 40, 40),
      itemCount: plan.workPackages.length,
      itemBuilder: (context, i) {
        final wp = plan.workPackages[i];
        final s = wp.status;
        final hasOutput = wp.outputFile != null || s == WorkPackageStatus.generated;

        final canRun = s == WorkPackageStatus.pending || s == WorkPackageStatus.failed;
        final canRerun = s == WorkPackageStatus.applied || s == WorkPackageStatus.skipped;
        final canSkip = s == WorkPackageStatus.pending ||
            s == WorkPackageStatus.generated ||
            s == WorkPackageStatus.failed;
        final canDiscard = s == WorkPackageStatus.generated || s == WorkPackageStatus.failed;

        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: ExpansionTile(
            leading: WorkPlanUi.wpStatusIcon(s, theme, size: 22),
            title: Text('WP ${wp.index} · ${wp.title}', style: theme.textTheme.titleSmall),
            subtitle: Text(
              '${s.label}${wp.source != WorkPackageSource.plan ? ' · from ${wp.source.name}' : ''}'
              '${wp.deliverable.isNotEmpty ? ' — ${wp.deliverable}' : ''}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
            childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (wp.goal.isNotEmpty) _kv(context, 'Goal', wp.goal),
              if (wp.deliverable.isNotEmpty) _kv(context, 'Deliverable', wp.deliverable),
              if (wp.files.isNotEmpty) _chipList(context, 'Files', wp.files),
              if (wp.hubFiles.isNotEmpty)
                _chipList(context, 'Hub files (additive)', wp.hubFiles, color: Colors.blueGrey),
              if (wp.details.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('Details', style: theme.textTheme.labelLarge),
                const SizedBox(height: 4),
                MarkdownRender(markdown: wp.details),
              ],
              if (wp.manualTasks.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('Manual tasks (parked)', style: theme.textTheme.labelLarge),
                for (final t in wp.manualTasks) Text('• $t', style: theme.textTheme.bodySmall),
              ],
              if (wp.executionSummary.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('Execution summary', style: theme.textTheme.labelLarge),
                const SizedBox(height: 4),
                MarkdownRender(markdown: wp.executionSummary),
              ],
              if (wp.appliedAt != null || wp.resultJobId != null) ...[
                const SizedBox(height: 8),
                Text(
                  [
                    if (wp.appliedAt != null) 'applied ${WorkPlanUi.fmtDateTime(wp.appliedAt!)}',
                    if (wp.resultJobId != null) 'job ${wp.resultJobId}',
                  ].join(' · '),
                  style: theme.textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (hasOutput)
                    ElevatedButton.icon(
                      onPressed: _busy ? null : () => _openFiles(plan, wp.index),
                      icon: const Icon(Icons.folder_open, size: 18),
                      label: Text(s == WorkPackageStatus.generated
                          ? 'Open generated files (apply)'
                          : 'Open generated files'),
                    ),
                  if (canRun)
                    ElevatedButton.icon(
                      onPressed: disabled ? null : () => _runWp(plan, wp.index),
                      icon: const Icon(Icons.play_arrow, size: 18),
                      label: const Text('Run this WP'),
                    ),
                  if (canRerun)
                    OutlinedButton.icon(
                      onPressed: disabled ? null : () => _runWp(plan, wp.index, force: true),
                      icon: const Icon(Icons.replay, size: 18),
                      label: const Text('Re-run (force)'),
                    ),
                  if (canSkip)
                    TextButton.icon(
                      onPressed: disabled ? null : () => _skip(plan, wp.index),
                      icon: const Icon(Icons.skip_next, size: 18),
                      label: const Text('Skip'),
                    ),
                  if (canDiscard)
                    TextButton.icon(
                      onPressed: disabled ? null : () => _discard(plan, wp.index),
                      icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                      label: const Text('Discard output → pending'),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _assetsTab(BuildContext context, WorkPlan plan) {
    final theme = Theme.of(context);

    if (plan.assetManifest.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            plan.hasVisualLayer
                ? 'The plan has a visual strategy but no asset manifest entries.'
                : 'No visual layer planned (visual strategy: ${plan.visualStrategy.trim().isEmpty ? 'none' : plan.visualStrategy.trim()}).\n'
                    'Revise with a note like "we need images: hero per section, real photo of the team" to add one.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium,
          ),
        ),
      );
    }

    return FutureBuilder<Map<String, bool>>(
      future: _assetsFor(plan),
      builder: (context, snap) {
        final exists = snap.data ?? const <String, bool>{};
        final missing = plan.assetManifest.where((a) => exists[a.path] != true).length;

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(40, 16, 40, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (plan.visualStrategy.trim().isNotEmpty)
                    Text(plan.visualStrategy.trim(),
                        style: theme.textTheme.bodySmall, maxLines: 4, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      WorkPlanUi.chip(context,
                          snap.data == null ? 'checking…' : '$missing missing / ${plan.assetManifest.length}',
                          color: missing == 0 ? Colors.green.shade700 : Colors.amber.shade800),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Checkbox(
                              value: _placeGenerated,
                              onChanged: (v) => setState(() => _placeGenerated = v ?? true)),
                          Text('place generated image at the asset path', style: theme.textTheme.bodySmall),
                        ],
                      ),
                      TextButton.icon(
                        onPressed: () => setState(() => _assetsRefresh++),
                        icon: const Icon(Icons.refresh, size: 18),
                        label: const Text('Re-check'),
                      ),
                      TextButton.icon(
                        onPressed: () => _copyMissingPrompts(plan, exists),
                        icon: const Icon(Icons.copy, size: 18),
                        label: const Text('Copy missing prompts'),
                      ),
                    ],
                  ),
                  Text(
                    'Generated images land in assets/generated of the anchor project as always; with the checkbox on, the first image is also written to the manifest path. '
                    '"Place file…" copies any picked file (e.g. one of nine pipeline candidates) to the path.',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(40, 12, 40, 40),
                itemCount: plan.assetManifest.length,
                itemBuilder: (context, i) {
                  final a = plan.assetManifest[i];
                  final has = exists[a.path] == true;
                  final color = has ? Colors.green.shade700 : Colors.amber.shade800;

                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ExpansionTile(
                      leading: Icon(has ? Icons.check_circle : Icons.image_not_supported_outlined,
                          color: color, size: 22),
                      title: Text(a.path, style: theme.textTheme.titleSmall),
                      subtitle: Text(
                        '${has ? 'exists' : 'missing'} · ${a.source.name} · ${a.aspectRatio}${a.purpose.isNotEmpty ? ' — ${a.purpose}' : ''}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                      childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (a.prompt.isNotEmpty) ...[
                          Text(a.source == PlannedAssetSource.photo ? 'The shot' : 'Prompt',
                              style: theme.textTheme.labelLarge),
                          const SizedBox(height: 4),
                          SelectableText(a.prompt, style: theme.textTheme.bodyMedium),
                        ],
                        if (a.note.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text('Note: ${a.note}', style: theme.textTheme.bodySmall),
                        ],
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (a.isGeneratable)
                              ElevatedButton.icon(
                                onPressed: _busy ? null : () => _generateAsset(plan, a),
                                icon: const Icon(Icons.auto_awesome, size: 18),
                                label: Text(has ? 'Regenerate' : 'Generate'),
                              ),
                            OutlinedButton.icon(
                              onPressed: _busy ? null : () => _placeAssetFile(plan, a),
                              icon: const Icon(Icons.file_upload_outlined, size: 18),
                              label: const Text('Place file…'),
                            ),
                            if (a.prompt.isNotEmpty)
                              TextButton.icon(
                                onPressed: () => _copyPrompt(a),
                                icon: const Icon(Icons.copy, size: 18),
                                label: const Text('Copy prompt'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _kv(BuildContext context, String k, String v) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(k, style: theme.textTheme.labelLarge),
          SelectableText(v, style: theme.textTheme.bodyMedium),
        ],
      ),
    );
  }

  Widget _chipList(BuildContext context, String label, List<String> items, {Color? color}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 4),
          Wrap(
              spacing: 6,
              runSpacing: 6,
              children: items.map((f) => WorkPlanUi.chip(context, f, color: color)).toList()),
        ],
      ),
    );
  }

  Widget _manualTasksTab(BuildContext context, WorkPlan plan) {
    final theme = Theme.of(context);

    return Column(
      children: [
        Expanded(
          child: plan.manualTasks.isEmpty
              ? const Center(child: Text('No manual tasks parked.'))
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(40, 12, 40, 12),
                  itemCount: plan.manualTasks.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final t = plan.manualTasks[i];
                    return CheckboxListTile(
                      dense: true,
                      value: t.done,
                      controlAffinity: ListTileControlAffinity.leading,
                      onChanged: _busy ? null : (v) => _toggleTask(plan, i, v ?? false),
                      title: Text(
                        t.text,
                        style: t.done
                            ? const TextStyle(decoration: TextDecoration.lineThrough, color: Colors.grey)
                            : null,
                      ),
                      secondary: t.wpIndex == null
                          ? null
                          : Text('WP ${t.wpIndex}', style: theme.textTheme.bodySmall),
                    );
                  },
                ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(40, 12, 40, 16),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _newTaskCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Add a manual task', border: OutlineInputBorder(), isDense: true),
                  onSubmitted: (_) => _addTask(plan),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: _busy ? null : () => _addTask(plan),
                icon: const Icon(Icons.add),
                label: const Text('Add'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _historyTab(BuildContext context, WorkPlan plan) {
    final theme = Theme.of(context);
    final entries = plan.history.reversed.toList(growable: false);

    if (entries.isEmpty) return const Center(child: Text('No history yet.'));

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(40, 12, 40, 40),
      itemCount: entries.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final h = entries[i];
        return ListTile(
          leading: SizedBox(
            width: 120,
            child: Text(WorkPlanUi.fmtDateTime(h.at), style: theme.textTheme.bodySmall),
          ),
          title: Row(
            children: [
              WorkPlanUi.chip(context, h.kind),
              const SizedBox(width: 8),
              Expanded(child: SelectableText(h.summary.trim().isEmpty ? '(no summary)' : h.summary.trim())),
            ],
          ),
          subtitle: h.prompt.trim().isEmpty
              ? null
              : Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Prompt: ${h.prompt.trim()}',
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
        );
      },
    );
  }
}
