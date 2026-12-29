import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/model_pricing.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/services/work_plan_asset_service.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/work_plan_store.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/manual_tasks_sheet.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/markdown_util.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/work_plan_result_view.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/work_plan_view_support.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/wp_execution_result_view.dart';
import 'package:ai_project_shaper/v2/log/micro_call_log.dart';
import 'package:ai_project_shaper/v2/models/blocker_task.dart';
import 'package:ai_project_shaper/v2/models/micro_plan.dart';
import 'package:ai_project_shaper/v2/models/wp_contract.dart';
import 'package:ai_project_shaper/v2/services/micro_results.dart';
import 'package:ai_project_shaper/v2/store/blocker_store.dart';
import 'package:ai_project_shaper/v2/store/micro_plan_store.dart';
import 'package:ai_project_shaper/v2/ui/ledger_matrix_view.dart';
import 'package:ai_project_shaper/v2/ui/micro_shaper_dialogs.dart';
import 'package:flutter/material.dart';

/// Micro Shaper v2: the plan after the checkpoint — what v2 adds on top of
/// the v1 plan view.
///
/// Header: chips (incl. the open-blocker count, v2.1) + the run actions
/// (craft plan, next WP, continue run, review, re-plan, cancel) and doors
/// into the v1 widgets (manual tasks, assets/v1 view). Tabs: Spec & ledger
/// (matrix) · Work packages (contract + rounds + blockers + v1 file viewer +
/// context preview) · Reports (persisted review/run/round markdown) · Calls &
/// cost.
class MicroPlanDetailView extends StatefulWidget {
  const MicroPlanDetailView({
    super.key,
    required this.rootPath,
    required this.plan,
    required this.micro,
    required this.hasSidecar,
    required this.busy,
    required this.runInFlight,
    required this.openBlockerCount,
    required this.onOpenBlockers,
    required this.onCraftPlan,
    required this.onNextWp,
    required this.onContinueRun,
    required this.onReview,
    required this.onCancel,
  });

  final String rootPath;
  final WorkPlan plan;
  final MicroPlan micro;
  final bool hasSidecar;
  final bool busy;
  final bool runInFlight;

  /// Open (open | failed) blocker tasks of this plan plus the plan-less ones.
  final int openBlockerCount;
  final VoidCallback onOpenBlockers;
  final Future<void> Function({String? hint}) onCraftPlan;
  final Future<void> Function({String? hint}) onNextWp;
  final Future<void> Function({String focus}) onContinueRun;
  final Future<void> Function(String focus) onReview;
  final VoidCallback onCancel;

  @override
  State<MicroPlanDetailView> createState() => _MicroPlanDetailViewState();
}

class _MicroPlanDetailViewState extends State<MicroPlanDetailView> {
  bool _localBusy = false;

  bool get _disabled => widget.busy || widget.runInFlight || _localBusy || widget.plan.hasRunningWp;

  WorkPlan get _plan => widget.plan;
  MicroPlan get _micro => widget.micro;

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    WorkPlanUi.snack(context, msg, error: error);
  }

  Future<void> _guard(Future<void> Function() action) async {
    if (_localBusy) return;
    setState(() => _localBusy = true);
    try {
      await action();
    } catch (e) {
      _snack('$e', error: true);
    } finally {
      if (mounted) setState(() => _localBusy = false);
    }
  }

  // ---------------------------------------------------------------------
  // Header actions
  // ---------------------------------------------------------------------

  Future<void> _craftPlan() async {
    final note = await WorkPlanUi.promptText(
      context,
      title: 'Craft work packages + contracts',
      description: 'Optional note for the planner (sizing, order, what to defer). Empty = none.',
      minLines: 3,
      confirmLabel: 'Craft plan',
    );
    if (note == null) return;
    await widget.onCraftPlan(hint: note.trim().isEmpty ? null : note.trim());
  }

  Future<void> _replan() async {
    final notes = await WorkPlanUi.promptText(
      context,
      title: 'Re-plan with notes',
      description:
          'Pending work packages and their contracts are REPLACED by a fresh plan crafted from the accepted spec + your notes. Only possible while no WP is applied.',
      minLines: 5,
      confirmLabel: 'Re-plan',
    );
    if (notes == null || notes.trim().isEmpty) return;
    await widget.onCraftPlan(hint: notes.trim());
  }

  Future<void> _nextWp() async {
    final next = _plan.nextPendingWp;
    if (next == null) return;
    final hint = await WorkPlanUi.promptText(
      context,
      title: 'Run WP ${next.index} — ${next.title}',
      description: 'Optional MY NOTE for the executor (overrides the package text). Empty = none.',
      minLines: 3,
      confirmLabel: 'Run WP ${next.index}',
    );
    if (hint == null) return;
    await widget.onNextWp(hint: hint.trim().isEmpty ? null : hint.trim());
  }

  Future<void> _continue() async {
    final focus = await WorkPlanUi.promptText(
      context,
      title: 'Continue run — ${_plan.pendingCount} pending WP(s), then final gates + review',
      description:
          'Optional review focus (doubts, flows to trace, a pasted build report). Empty = default focus.',
      minLines: 3,
      confirmLabel: 'Continue run',
    );
    if (focus == null) return;
    await widget.onContinueRun(focus: focus.trim());
  }

  Future<void> _review() async {
    final focus = await WorkPlanUi.promptText(
      context,
      title: 'Map-reduce review of "${_plan.name}"',
      description:
          'Gates run first for the writable projects, then one mapper per project and the seam-checking reducer. Focus: doubts, "did we not implement X?", a pasted test report. Empty = value moment + every must-requirement + every seam.',
      minLines: 5,
      confirmLabel: 'Review',
    );
    if (focus == null) return;
    await widget.onReview(focus.trim());
  }

  Future<void> _openFiles(int index) => _guard(() async {
        final ok = await WpExecutionResultView.openFromStore(
          context,
          projectRoot: widget.rootPath,
          plan: _plan,
          wpIndex: index,
        );
        if (!ok) _snack('No stored output for WP $index.', error: true);
      });

  Future<void> _previewContext(WorkPackage wp) =>
      ContextPreviewDialog.show(context, rootPath: widget.rootPath, plan: _plan, micro: _micro, wp: wp);

  Future<void> _calibrate(int index) =>
      VerifyStoredOutputDialog.show(context, rootPath: widget.rootPath, plan: _plan, wpIndex: index);

  void _openV1() =>
      WorkPlanResultView.open(context, projectRoot: widget.rootPath, planId: _plan.id, fallbackPlan: _plan);

  /// Next WP / Continue run stay enabled while blockers are open (the
  /// service refuses with a clear message); the tooltip says why it will.
  Widget _blockedTooltip(Widget child) {
    if (widget.openBlockerCount == 0) return child;
    return Tooltip(message: 'blocked: run the blockers first', child: child);
  }

  // ---------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(context),
          TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: 'Spec & ledger (${_micro.requirements.length})'),
              Tab(text: 'Work packages (${_plan.doneCount}/${_plan.workPackages.length})'),
              const Tab(text: 'Reports'),
              const Tab(text: 'Calls & cost'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _specTab(context),
                _wpTab(context),
                _ReportsTab(rootPath: widget.rootPath, planId: _plan.id, updatedAt: _plan.updatedAt),
                _CallsTab(rootPath: widget.rootPath, planId: _plan.id, updatedAt: _plan.updatedAt),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(BuildContext context) {
    final theme = Theme.of(context);
    final plan = _plan;
    final micro = _micro;
    final next = plan.nextPendingWp;
    final canReplan = plan.workPackages.isNotEmpty &&
        plan.workPackages
            .every((w) => w.status == WorkPackageStatus.pending || w.status == WorkPackageStatus.failed);
    final preset = (micro.routingSnapshot['preset'] ?? '').toString();
    final blockers = widget.openBlockerCount;

    return Container(
      color: theme.colorScheme.surfaceVariant.withOpacity(0.35),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.hub_outlined),
              const SizedBox(width: 8),
              Expanded(
                  child:
                      Text(plan.name, style: theme.textTheme.titleMedium, overflow: TextOverflow.ellipsis)),
              TextButton.icon(
                onPressed: _openV1,
                icon: const Icon(Icons.open_in_new, size: 16),
                label: const Text('v1 view (assumptions · assets · history)'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              WorkPlanUi.chip(context, plan.status.name, color: WorkPlanUi.planStatusColor(plan.status)),
              WorkPlanUi.chip(context, plan.progressLabel),
              if (blockers > 0)
                InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: widget.onOpenBlockers,
                  child: WorkPlanUi.chip(context, '$blockers blocker(s) open',
                      color: Colors.amber.shade800, icon: Icons.checklist_rtl),
                ),
              if (micro.requirements.isNotEmpty)
                WorkPlanUi.chip(context, 'R ${micro.satisfiedCount}/${micro.requirements.length} satisfied',
                    color: Colors.green.shade700, icon: Icons.checklist),
              if (micro.openMustCount > 0)
                WorkPlanUi.chip(context, '${micro.openMustCount} must open', color: Colors.orange.shade800),
              if (preset.isNotEmpty) WorkPlanUi.chip(context, 'routing $preset', icon: Icons.alt_route),
              if (!widget.hasSidecar)
                WorkPlanUi.chip(context, 'no v2 sidecar (v1 plan) — Next WP creates one',
                    color: Colors.amber.shade800, icon: Icons.info_outline),
              if (plan.hasRunningWp) WorkPlanUi.chip(context, 'WP running', color: theme.colorScheme.primary),
              if (micro.specAmendments.isNotEmpty)
                WorkPlanUi.chip(context, '${micro.specAmendments.length} spec amendment(s)',
                    icon: Icons.note_add_outlined),
            ],
          ),
          if (plan.valueMoment.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.flag, size: 16, color: theme.colorScheme.primary),
                const SizedBox(width: 6),
                Expanded(child: Text(plan.valueMoment.trim(), style: theme.textTheme.bodySmall)),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (plan.workPackages.isEmpty)
                ElevatedButton.icon(
                  onPressed: _disabled ? null : _craftPlan,
                  icon: const Icon(Icons.architecture, size: 18),
                  label: const Text('Craft plan (WPs + contracts)'),
                ),
              if (next != null)
                _blockedTooltip(
                  ElevatedButton.icon(
                    onPressed: _disabled ? null : _nextWp,
                    icon: const Icon(Icons.play_arrow, size: 18),
                    label: Text('Next WP (${next.index}) — ${next.title}', overflow: TextOverflow.ellipsis),
                  ),
                ),
              if (plan.workPackages.isNotEmpty && plan.pendingCount > 0)
                _blockedTooltip(
                  ElevatedButton.icon(
                    onPressed: _disabled ? null : _continue,
                    icon: const Icon(Icons.fast_forward, size: 18),
                    label: Text('Continue run (${plan.pendingCount} WP(s) → gates → review)'),
                  ),
                ),
              if (plan.workPackages.isEmpty && micro.specAccepted && widget.hasSidecar)
                _blockedTooltip(
                  OutlinedButton.icon(
                    onPressed: _disabled ? null : _continue,
                    icon: const Icon(Icons.fast_forward, size: 18),
                    label: const Text('Continue run (plan → WPs → review)'),
                  ),
                ),
              if (canReplan)
                OutlinedButton.icon(
                  onPressed: _disabled ? null : _replan,
                  icon: const Icon(Icons.edit_note, size: 18),
                  label: const Text('Re-plan with notes…'),
                ),
              if (plan.workPackages.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: _disabled ? null : _review,
                  icon: const Icon(Icons.fact_check_outlined, size: 18),
                  label: const Text('Review…'),
                ),
              if (widget.runInFlight)
                TextButton.icon(
                  onPressed: widget.onCancel,
                  icon: const Icon(Icons.stop, size: 18),
                  label: const Text('Cancel run'),
                ),
              OutlinedButton.icon(
                onPressed: widget.onOpenBlockers,
                icon: Icon(Icons.checklist_rtl, size: 18, color: blockers > 0 ? Colors.amber.shade800 : null),
                label: Text('Blockers ($blockers open)'),
              ),
              OutlinedButton.icon(
                onPressed: () => ManualTasksSheet.show(context, plan),
                icon: const Icon(Icons.checklist, size: 18),
                label: Text('Manual tasks (${plan.openManualTaskCount})'),
              ),
              _AssetsButton(plan: plan, onOpen: _openV1),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Tab: spec & ledger
  // ---------------------------------------------------------------------

  Widget _specTab(BuildContext context) {
    final theme = Theme.of(context);
    final micro = _micro;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 40),
      children: [
        _card(
          context,
          'Value moment · money moment · core risk',
          icon: Icons.flag,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _kv(context, 'Value moment', _plan.valueMoment),
              _kv(context, 'Money moment', micro.moneyMoment),
              _kv(context, 'Core risk', _plan.coreRisk),
            ],
          ),
        ),
        _card(context, 'Ledger matrix (requirement × work package)',
            icon: Icons.grid_on, child: LedgerMatrixView(plan: _plan, micro: micro)),
        _card(
          context,
          'System spec',
          icon: Icons.account_tree_outlined,
          child: MarkdownRender(
              markdown: micro.systemSpec.trim().isEmpty ? '_(no system spec — v1 plan)_' : micro.systemSpec),
        ),
        if (micro.specAmendments.isNotEmpty)
          _card(
            context,
            'Spec amendments (appended by executors, newest last)',
            icon: Icons.note_add_outlined,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final a in micro.specAmendments)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text('WP ${a.wpIndex} · ${WorkPlanUi.fmtDateTime(a.at)}: ${a.text}',
                        style: theme.textTheme.bodySmall),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------
  // Tab: work packages
  // ---------------------------------------------------------------------

  Widget _wpTab(BuildContext context) {
    final theme = Theme.of(context);
    final plan = _plan;
    if (plan.workPackages.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _micro.specAccepted
                ? 'No work packages yet — press "Craft plan" (or "Continue run").'
                : 'Accept the spec first.',
            style: theme.textTheme.bodyMedium,
          ),
        ),
      );
    }

    // Read once per build: the blocker tasks of this workspace (v2.1).
    final allBlockers = BlockerStore.instance.tasksNotifier.value;

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 40),
      itemCount: plan.workPackages.length,
      itemBuilder: (context, i) {
        final wp = plan.workPackages[i];
        final contract = _micro.contractFor(wp.index);
        final effective = contract ?? WpContract.fromLegacy(wp);
        final gates = _micro.gateResults[wp.index] ?? const <GateResult>[];
        final verifies = _micro.verifyResults[wp.index] ?? const <WpVerifyResult>[];
        final latestVerify = _micro.latestVerify(wp.index);
        final hasOutput = wp.outputFile != null ||
            wp.status == WorkPackageStatus.generated ||
            wp.status == WorkPackageStatus.applied;
        final wpBlockers = allBlockers
            .where((t) => t.wpIndex == wp.index && (t.planId == null || t.planId == plan.id))
            .toList(growable: false);
        final openWpBlockers = wpBlockers.where((t) => t.isOpen).length;

        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: ExpansionTile(
            leading: WorkPlanUi.wpStatusIcon(wp.status, theme, size: 22),
            title: Text('WP ${wp.index} · ${wp.title}', style: theme.textTheme.titleSmall),
            subtitle: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                Text(wp.status.label, style: theme.textTheme.bodySmall),
                if (wp.source != WorkPackageSource.plan)
                  Text('from ${wp.source.name}', style: theme.textTheme.bodySmall),
                if (gates.isNotEmpty)
                  WorkPlanUi.chip(context, gates.last.ok ? 'gate green' : 'gate RED',
                      color: gates.last.ok ? Colors.green.shade700 : theme.colorScheme.error),
                if (latestVerify != null)
                  WorkPlanUi.chip(context, latestVerify.label,
                      color: latestVerify.passed ? Colors.green.shade700 : Colors.orange.shade800),
                if (contract != null && contract.requirementIds.isNotEmpty)
                  WorkPlanUi.chip(context, contract.requirementIds.join(' '), icon: Icons.checklist),
                if (wpBlockers.isNotEmpty)
                  WorkPlanUi.chip(
                    context,
                    openWpBlockers > 0
                        ? '${wpBlockers.length} blocker(s), $openWpBlockers open'
                        : '${wpBlockers.length} blocker(s)',
                    color: openWpBlockers > 0 ? Colors.amber.shade800 : Colors.grey,
                    icon: Icons.checklist_rtl,
                  ),
              ],
            ),
            childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (wp.goal.isNotEmpty) _kv(context, 'Goal', wp.goal),
              if (wp.deliverable.isNotEmpty) _kv(context, 'Deliverable', wp.deliverable),
              if (wp.files.isNotEmpty) _chipList(context, 'Files', wp.files),
              if (wp.hubFiles.isNotEmpty)
                _chipList(context, 'Hub files (additive)', wp.hubFiles, color: Colors.blueGrey),
              const SizedBox(height: 8),
              Text(contract == null ? 'Contract (derived from v1 text — no v2 contract)' : 'Contract',
                  style: theme.textTheme.labelLarge),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceVariant.withOpacity(0.4),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: SelectableText(
                  effective.toPromptBlock(),
                  style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace', height: 1.35),
                ),
              ),
              if (wpBlockers.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('Blockers of this WP ($openWpBlockers open)', style: theme.textTheme.labelLarge),
                const SizedBox(height: 4),
                for (final t in wpBlockers)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      '• ${t.projectName.trim().isEmpty ? '' : '${t.projectName.trim()} · '}${t.title} · ${t.status.label}'
                      '${t.command.trim().isEmpty ? '' : ' · `${t.command.trim()}`'}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: widget.onOpenBlockers,
                    icon: const Icon(Icons.checklist_rtl, size: 18),
                    label: const Text('Open blockers'),
                  ),
                ),
              ],
              if (wp.details.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('Details', style: theme.textTheme.labelLarge),
                const SizedBox(height: 4),
                MarkdownRender(markdown: wp.details),
              ],
              if (wp.executionSummary.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('Execution summary', style: theme.textTheme.labelLarge),
                const SizedBox(height: 4),
                MarkdownRender(markdown: wp.executionSummary),
              ],
              if (gates.isNotEmpty || verifies.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('Rounds (${gates.length} gate run(s), ${verifies.length} verify)',
                    style: theme.textTheme.labelLarge),
                for (final g in gates)
                  ExpansionTile(
                    dense: true,
                    tilePadding: EdgeInsets.zero,
                    leading: Icon(g.ok ? Icons.check_circle : Icons.error_outline,
                        size: 18, color: g.ok ? Colors.green.shade700 : theme.colorScheme.error),
                    title: Text('gate · attempt ${g.attempt} · ${g.label}', style: theme.textTheme.bodySmall),
                    subtitle: Text(g.projectRoot,
                        style: theme.textTheme.bodySmall, overflow: TextOverflow.ellipsis),
                    children: [
                      if (g.tail.trim().isNotEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(8),
                          color: theme.colorScheme.surfaceVariant.withOpacity(0.4),
                          child: SelectableText(g.tail,
                              style:
                                  theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace', fontSize: 11)),
                        ),
                    ],
                  ),
                for (final v in verifies)
                  ExpansionTile(
                    dense: true,
                    tilePadding: EdgeInsets.zero,
                    leading: Icon(v.passed ? Icons.verified : Icons.report_problem,
                        size: 18, color: v.passed ? Colors.green.shade700 : Colors.orange.shade800),
                    title: Text('verify · ${v.label}', style: theme.textTheme.bodySmall),
                    children: [MarkdownRender(markdown: microVerifyMarkdown(v))],
                  ),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (hasOutput)
                    ElevatedButton.icon(
                      onPressed: _localBusy ? null : () => _openFiles(wp.index),
                      icon: const Icon(Icons.folder_open, size: 18),
                      label: const Text('Open generated files (v1 viewer)'),
                    ),
                  OutlinedButton.icon(
                    onPressed: () => _previewContext(wp),
                    icon: const Icon(Icons.visibility_outlined, size: 18),
                    label: const Text('Preview context…'),
                  ),
                  if (hasOutput)
                    TextButton.icon(
                      onPressed: () => _calibrate(wp.index),
                      icon: const Icon(Icons.science_outlined, size: 18),
                      label: const Text('Verify stored output…'),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------------------
  // Shared small widgets
  // ---------------------------------------------------------------------

  Widget _card(BuildContext context, String title, {required Widget child, IconData? icon}) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (icon != null) ...[Icon(icon, size: 18), const SizedBox(width: 8)],
                Expanded(child: Text(title, style: Theme.of(context).textTheme.titleSmall)),
              ],
            ),
            const SizedBox(height: 8),
            child,
          ],
        ),
      ),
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
          SelectableText(v.trim().isEmpty ? '(none)' : v.trim(), style: theme.textTheme.bodyMedium),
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
}

/// "Assets (n missing / m)" — the door into the v1 Assets tab.
class _AssetsButton extends StatelessWidget {
  const _AssetsButton({required this.plan, required this.onOpen});

  final WorkPlan plan;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    if (plan.assetManifest.isEmpty) return const SizedBox.shrink();
    return FutureBuilder<Map<String, bool>>(
      future: WorkPlanAssetService.instance.existence(plan),
      builder: (context, snap) {
        final exists = snap.data;
        final missing =
            exists == null ? null : plan.assetManifest.where((a) => exists[a.path] != true).length;
        return OutlinedButton.icon(
          onPressed: onOpen,
          icon: Icon(Icons.image_outlined,
              size: 18, color: missing == null || missing == 0 ? null : Colors.amber.shade800),
          label: Text(missing == null
              ? 'Assets (${plan.assetManifest.length})'
              : 'Assets ($missing missing / ${plan.assetManifest.length})'),
        );
      },
    );
  }
}

/// Persisted markdown reports of the plan's `micro/` folder: review_*.md,
/// run_*.md, plan_*.md, spec_*.md and wp_NN_round_k.md — newest first.
class _ReportsTab extends StatefulWidget {
  const _ReportsTab({required this.rootPath, required this.planId, required this.updatedAt});

  final String rootPath;
  final String planId;
  final DateTime updatedAt;

  @override
  State<_ReportsTab> createState() => _ReportsTabState();
}

class _Report {
  final String name;
  final String content;
  const _Report(this.name, this.content);

  String get kind {
    final idx = name.indexOf('_');
    return idx == -1 ? name : name.substring(0, idx);
  }
}

class _ReportsTabState extends State<_ReportsTab> {
  Future<List<_Report>>? _future;
  String? _key;

  Future<List<_Report>> _load() async {
    final out = <_Report>[];
    try {
      final dir = Directory(
          WorkPlanStore.instance.absPathFor(widget.rootPath, MicroPlanStore.microDirRel(widget.planId)));
      if (!await dir.exists()) return out;
      await for (final e in dir.list(recursive: false, followLinks: false)) {
        if (e is! File) continue;
        final name = e.path.replaceAll('\\', '/').split('/').last;
        if (!name.endsWith('.md')) continue;
        try {
          out.add(_Report(name, await e.readAsString()));
        } catch (_) {}
      }
    } catch (_) {}
    out.sort((a, b) => b.name.compareTo(a.name));
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final key = '${widget.planId}|${widget.updatedAt.toIso8601String()}';
    if (key != _key) {
      _key = key;
      _future = _load();
    }

    return FutureBuilder<List<_Report>>(
      future: _future,
      builder: (context, snap) {
        final reports = snap.data;
        if (reports == null) return const Center(child: CircularProgressIndicator());

        return ListView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 40),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Everything v2 persisted for this plan (${reports.length} report(s)): reviews, run summaries, plan/spec reports, per-WP rounds. Follow-ups a review proposed are appended as pending WPs — run them with Next WP / Continue run.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh',
                  icon: const Icon(Icons.refresh),
                  onPressed: () => setState(() {
                    _key = null;
                  }),
                ),
              ],
            ),
            if (reports.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text('No reports yet.', style: theme.textTheme.bodyMedium),
              ),
            for (final r in reports)
              Card(
                margin: const EdgeInsets.only(top: 8),
                child: ExpansionTile(
                  leading: Icon(_iconFor(r.kind)),
                  title: Text(r.name, style: theme.textTheme.bodyMedium),
                  subtitle: Text(r.content.split('\n').first.replaceAll('#', '').trim(),
                      style: theme.textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                  initiallyExpanded: r.kind == 'review' && r == reports.first,
                  childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [MarkdownRender(markdown: r.content)],
                ),
              ),
          ],
        );
      },
    );
  }

  IconData _iconFor(String kind) {
    switch (kind) {
      case 'review':
        return Icons.fact_check_outlined;
      case 'run':
        return Icons.flag_outlined;
      case 'plan':
        return Icons.architecture;
      case 'spec':
        return Icons.account_tree_outlined;
      case 'wp':
        return Icons.build_circle_outlined;
      default:
        return Icons.description_outlined;
    }
  }
}

/// Calls & cost of the plan from `micro/v2_calls.jsonl`.
class _CallsTab extends StatefulWidget {
  const _CallsTab({required this.rootPath, required this.planId, required this.updatedAt});

  final String rootPath;
  final String planId;
  final DateTime updatedAt;

  @override
  State<_CallsTab> createState() => _CallsTabState();
}

class _CallsTabState extends State<_CallsTab> {
  Future<List<StageLogEntry>>? _future;
  String? _key;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final key = '${widget.planId}|${widget.updatedAt.toIso8601String()}';
    if (key != _key) {
      _key = key;
      _future = MicroCallLog.read(widget.rootPath, widget.planId);
    }

    return FutureBuilder<List<StageLogEntry>>(
      future: _future,
      builder: (context, snap) {
        final entries = snap.data;
        if (entries == null) return const Center(child: CircularProgressIndicator());
        final stats = MicroCallStats.from(entries);

        return ListView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 40),
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                WorkPlanUi.chip(context, '${stats.calls} call(s)', icon: Icons.call_made),
                WorkPlanUi.chip(context, 'AI time ${ModelPricing.formatDuration(stats.totalDuration)}',
                    icon: Icons.timer_outlined),
                WorkPlanUi.chip(context, stats.total.tokensLabel, icon: Icons.data_usage),
                WorkPlanUi.chip(context, stats.costLabel, color: Colors.teal, icon: Icons.payments_outlined),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Prices from the hardcoded ModelPricing map (Lyceum model ids included) — verify them. The provider column is the ROUTED provider of each call, not the global v1 picker.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            if (stats.calls > 0) MarkdownRender(markdown: stats.toMarkdown()),
            const SizedBox(height: 12),
            Text('Calls (newest first)', style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            if (entries.isEmpty) Text('No calls logged yet.', style: theme.textTheme.bodySmall),
            for (final e in entries.reversed)
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  '${WorkPlanUi.fmtDateTime(e.at)} · ${e.label} · ${e.contextMode} · '
                  '${e.fullFiles} full / ${e.surfaceFiles} surface · '
                  '${_k(e.inputTokens)}/${_k(e.outputTokens)} tok · ${ModelPricing.formatDuration(e.duration)}'
                  '${e.retries > 0 ? ' · ${e.retries} retry' : ''}',
                  style: theme.textTheme.bodySmall,
                ),
              ),
          ],
        );
      },
    );
  }

  static String _k(int n) => n >= 1000 ? '${(n / 1000).toStringAsFixed(1)}k' : '$n';
}
