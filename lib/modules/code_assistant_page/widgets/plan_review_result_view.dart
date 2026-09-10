import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/plan_review_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/services/work_plan_service.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/work_plan_store.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/markdown_util.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/work_plan_view_support.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Shaper 2.0 / WP5: the review verdict with follow-up work packages that can
/// be appended to the plan (manual mode — assumption 4: one review round,
/// follow-ups appended as pending, never auto-executed).
class PlanReviewResultView extends StatefulWidget {
  const PlanReviewResultView({super.key, required this.result, required this.projectRoot});

  final PlanReviewResult result;
  final String projectRoot;

  @override
  State<PlanReviewResultView> createState() => _PlanReviewResultViewState();
}

class _PlanReviewResultViewState extends State<PlanReviewResultView> {
  final WorkPlanService _service = WorkPlanService.instance;

  WorkPlan? _plan;
  bool _busy = false;

  PlanReviewResult get _result => widget.result;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await WorkPlanStore.instance.load(widget.projectRoot, _result.planId);
    if (!mounted) return;
    setState(() => _plan = p);
  }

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

  bool get _hasAppendable =>
      _result.output.followUpWorkPackages.isNotEmpty || _result.output.manualTasksToVerify.isNotEmpty;

  Future<void> _append() => _guard(() async {
        final plan = _plan;
        if (plan == null) throw const WorkPlanServiceException('Plan not loaded — cannot append.');
        _plan = await _service.appendFollowUps(plan: plan, result: _result);
        _snack(
          '${_result.output.followUpWorkPackages.length} follow-up WP(s) appended, '
          '${_result.output.manualTasksToVerify.length} manual task(s) parked.',
        );
      });

  Future<void> _runNext() => _guard(() async {
        await _load();
        final plan = _plan;
        if (plan == null) throw const WorkPlanServiceException('Plan not loaded.');

        final next = plan.nextPendingWp;
        if (next == null) throw const WorkPlanServiceException('No pending work package left.');

        final hint = await WorkPlanUi.promptText(
          context,
          title: 'Run WP ${next.index} — ${next.title}',
          description: 'Optional note for the executor. Leave empty for none.',
          minLines: 3,
          confirmLabel: 'Run',
        );
        if (hint == null) return;

        final handle = await _service.executeWp(
          plan: plan,
          index: next.index,
          hint: hint.trim().isEmpty ? null : hint.trim(),
        );
        if (handle == null) return;
        _snack('WP ${next.index} running — watch the job list.');
        if (mounted) Navigator.of(context).maybePop();
      });

  Future<void> _copyVerdict() async {
    await Clipboard.setData(ClipboardData(text: _result.verdictMarkdown()));
    _snack('Verdict copied.');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final passed = _result.passed;
    final color = passed ? Colors.green.shade700 : theme.colorScheme.error;
    final plan = _plan;
    final next = plan?.nextPendingWp;
    final appended = _result.followUpsAppended;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: color.withOpacity(0.08),
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(passed ? Icons.verified : Icons.report_problem, color: color),
                  const SizedBox(width: 8),
                  Text(passed ? 'PASSED' : 'NOT PASSED',
                      style:
                          theme.textTheme.titleMedium?.copyWith(color: color, fontWeight: FontWeight.w700)),
                  const SizedBox(width: 16),
                  Expanded(
                      child: Text(_result.planName,
                          style: theme.textTheme.titleMedium, overflow: TextOverflow.ellipsis)),
                  IconButton(
                      tooltip: 'Copy verdict', icon: const Icon(Icons.copy_all), onPressed: _copyVerdict),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Focus: ${_result.focus.trim().isEmpty ? '(default — value moment + all deliverables)' : _result.focus.trim()}',
                style: theme.textTheme.bodySmall,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ElevatedButton.icon(
                    onPressed: _busy || appended || !_hasAppendable || plan == null ? null : _append,
                    icon: const Icon(Icons.playlist_add, size: 18),
                    label: Text(appended
                        ? 'Follow-ups appended'
                        : !_hasAppendable
                            ? 'Nothing to append'
                            : 'Append ${_result.output.followUpWorkPackages.length} follow-up WP(s)'
                                '${_result.output.manualTasksToVerify.isNotEmpty ? ' + ${_result.output.manualTasksToVerify.length} task(s)' : ''}'),
                  ),
                  if (appended && next != null)
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _runNext,
                      icon: const Icon(Icons.play_arrow, size: 18),
                      label: Text('Run WP ${next.index}'),
                    ),
                  if (plan != null) WorkPlanUi.chip(context, plan.progressLabel),
                  if (plan == null)
                    WorkPlanUi.chip(context, 'plan not found in meta store', color: theme.colorScheme.error),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(40, 20, 40, 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                MarkdownRender(
                    markdown:
                        _result.output.verdict.trim().isEmpty ? '_(empty verdict)_' : _result.output.verdict),
                if (_result.output.followUpWorkPackages.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Text('Proposed follow-up work packages (${_result.output.followUpWorkPackages.length})',
                      style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  for (final w in _result.output.followUpWorkPackages) _followUpCard(context, w),
                ],
                if (_result.output.manualTasksToVerify.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Text('Manual tasks to verify (${_result.output.manualTasksToVerify.length})',
                      style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  for (final t in _result.output.manualTasksToVerify) Text('• $t'),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _followUpCard(BuildContext context, WorkPackage w) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ExpansionTile(
        leading: const Icon(Icons.add_task),
        title: Text(w.title, style: theme.textTheme.titleSmall),
        subtitle: Text(w.goal.isEmpty ? w.deliverable : w.goal,
            maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall),
        childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (w.deliverable.isNotEmpty)
            Text('Deliverable: ${w.deliverable}', style: theme.textTheme.bodyMedium),
          if (w.files.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
                spacing: 6,
                runSpacing: 6,
                children: w.files.map((f) => WorkPlanUi.chip(context, f)).toList()),
          ],
          if (w.hubFiles.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
                spacing: 6,
                runSpacing: 6,
                children:
                    w.hubFiles.map((f) => WorkPlanUi.chip(context, f, color: Colors.blueGrey)).toList()),
          ],
          if (w.details.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            MarkdownRender(markdown: w.details),
          ],
          if (w.manualTasks.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('Manual tasks', style: theme.textTheme.labelLarge),
            for (final t in w.manualTasks) Text('• $t', style: theme.textTheme.bodySmall),
          ],
        ],
      ),
    );
  }
}
