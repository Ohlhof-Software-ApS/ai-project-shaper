import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/services/work_plan_service.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/work_plan_store.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/manual_tasks_sheet.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/markdown_util.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/work_plan_picker_modal.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/work_plan_result_view.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/wp_execution_result_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Shaper 2.0 / WP4+WP5: the Build panel.
///
/// Reads the prompt field as: intent (Craft) · notes/CRs (Revise) · hint
/// (Next WP) · focus (Review / Auto-run review). Every started action
/// consumes the prompt + context images via [onPromptConsumed].
///
/// "View plan" opens the live [WorkPlanResultView]; generated/applied WPs open
/// their persisted files in [WpExecutionResultView] — also after a restart.
class WorkPlanPanel extends StatefulWidget {
  const WorkPlanPanel({
    super.key,
    required this.rootPath,
    required this.promptController,
    required this.contextImagesProvider,
    required this.selectedConversationIdProvider,
    required this.preflight,
    required this.onPreflightRequest,
    required this.onPromptConsumed,
  });

  final String rootPath;
  final TextEditingController promptController;
  final List<ContextImage> Function() contextImagesProvider;
  final String? Function() selectedConversationIdProvider;
  final bool preflight;
  final Future<bool> Function(String) onPreflightRequest;
  final VoidCallback onPromptConsumed;

  @override
  State<WorkPlanPanel> createState() => _WorkPlanPanelState();
}

class _WorkPlanPanelState extends State<WorkPlanPanel> {
  final WorkPlanStore _store = WorkPlanStore.instance;
  final WorkPlanService _service = WorkPlanService.instance;

  bool _commitPerWp = true;
  bool _busy = false;
  bool _showWps = false;

  String get _prompt => widget.promptController.text.trim();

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

  Future<void> _craft(WorkPlan? current) => _guard(() async {
        final intent = _prompt;
        if (intent.isEmpty) {
          throw const WorkPlanServiceException(
            'Type what you want to build (or select the conversation that discussed it) before crafting a plan.',
          );
        }

        if (current != null && current.status != WorkPlanStatus.done) {
          final ok = await _confirm(
            'Craft a new plan?',
            'The current plan "${current.name}" stays saved and can be loaded again, but the new plan becomes the active one.',
            confirmLabel: 'Craft new plan',
          );
          if (!ok) return;
        }

        final job = await _service.craft(
          rootPath: widget.rootPath,
          intent: intent,
          conversationId: widget.selectedConversationIdProvider(),
          contextImages: widget.contextImagesProvider(),
          preflight: widget.preflight,
          onPreflight: widget.onPreflightRequest,
        );

        if (job != null) {
          widget.onPromptConsumed();
          _snack('Crafting plan… it becomes active when the job finishes.');
        }
      });

  Future<void> _revise(WorkPlan plan) => _guard(() async {
        final notes = _prompt;
        if (notes.isEmpty) {
          final ok = await _confirm(
            'Revise without notes?',
            'The prompt field is empty. The AI will re-check the plan against the current code without your answers/CRs.',
            confirmLabel: 'Revise anyway',
          );
          if (!ok) return;
        }

        final job = await _service.revise(
          plan: plan,
          notes: notes,
          contextImages: widget.contextImagesProvider(),
          preflight: widget.preflight,
          onPreflight: widget.onPreflightRequest,
        );

        if (job != null) {
          widget.onPromptConsumed();
          _snack('Revising plan…');
        }
      });

  Future<void> _nextWp(WorkPlan plan) => _guard(() async {
        final next = plan.nextPendingWp;
        if (next == null) {
          throw const WorkPlanServiceException('No pending work package left. Review or revise the plan.');
        }

        final hint = _prompt;
        WpExecutionHandle? handle;

        if (plan.openAssumptionCount > 0) {
          final ok = await _confirm(
            '${plan.openAssumptionCount} assumption(s) still open',
            'Accept all recommendations and run WP ${next.index} "${next.title}"?\n\n'
                'If you want to answer them differently, cancel and use Revise with your notes.',
            confirmLabel: 'Accept all & run WP ${next.index}',
          );
          if (!ok) return;

          handle = await _service.confirmAllAndRunNext(
            plan: plan,
            hint: hint.isEmpty ? null : hint,
            preflight: widget.preflight,
            onPreflight: widget.onPreflightRequest,
          );
        } else {
          handle = await _service.executeWp(
            plan: plan,
            index: next.index,
            hint: hint.isEmpty ? null : hint,
            preflight: widget.preflight,
            onPreflight: widget.onPreflightRequest,
          );
        }

        _afterWpStart(handle, next.index);
      });

  Future<void> _runWp(WorkPlan plan, int index, {bool force = false}) => _guard(() async {
        final hint = _prompt;
        final handle = await _service.executeWp(
          plan: plan,
          index: index,
          hint: hint.isEmpty ? null : hint,
          force: force,
          preflight: widget.preflight,
          onPreflight: widget.onPreflightRequest,
        );
        _afterWpStart(handle, index);
      });

  void _afterWpStart(WpExecutionHandle? handle, int index) {
    if (handle == null) return;
    widget.onPromptConsumed();
    _snack('WP $index running…');
    handle.completion.then((_) {}, onError: (e) => _snack('WP $index tracking failed: $e', error: true));
  }

  Future<void> _autoRun(WorkPlan plan) => _guard(() async {
        if (plan.pendingCount == 0) {
          throw const WorkPlanServiceException('No pending work package left for auto-run.');
        }

        final ok = await _confirm(
          'Auto-run ${plan.pendingCount} pending WP(s)?',
          'Each WP is executed and applied automatically'
              '${_commitPerWp ? ', committed per WP' : ''}, then one review runs. '
              'Open assumptions are treated as "follow the recommendation". '
              '${_prompt.isEmpty ? 'No review focus given.' : 'Review focus: your prompt text.'}',
          confirmLabel: 'Start auto-run',
        );
        if (!ok) return;

        final focus = _prompt;
        final images = widget.contextImagesProvider();
        widget.onPromptConsumed();

        final summary = await _service.autoRun(
          plan: plan,
          commitPerWp: _commitPerWp,
          runReview: true,
          reviewFocus: focus,
          contextImages: images,
          preflight: widget.preflight,
          onPreflight: widget.onPreflightRequest,
        );

        if (!mounted) return;
        await _showMarkdownDialog('Auto-run finished', summary.toMarkdown());
      });

  Future<void> _review(WorkPlan plan) => _guard(() async {
        final focus = _prompt;
        final job = await _service.review(
          plan: plan,
          focus: focus,
          contextImages: widget.contextImagesProvider(),
          preflight: widget.preflight,
          onPreflight: widget.onPreflightRequest,
        );

        if (job != null) {
          widget.onPromptConsumed();
          _snack('Reviewing plan…');
        }
      });

  Future<void> _skipWp(WorkPlan plan, int index) => _guard(() async {
        await _service.skipWp(plan: plan, index: index);
        _snack('WP $index skipped.');
      });

  Future<void> _discardWp(WorkPlan plan, int index) => _guard(() async {
        await _service.discardWpOutput(plan: plan, index: index);
        _snack('WP $index output discarded — back to pending.');
      });

  Future<void> _openWpFiles(WorkPlan plan, int index) => _guard(() async {
        final ok = await WpExecutionResultView.openFromStore(
          context,
          projectRoot: widget.rootPath,
          plan: plan,
          wpIndex: index,
        );
        if (!ok) _snack('No generated output stored for WP $index.', error: true);
      });

  Future<void> _loadPlan() => _guard(() async {
        final id = await WorkPlanPickerModal.show(context, widget.rootPath);
        if (id == null) return;
        await _store.setActive(widget.rootPath, id);
      });

  Future<void> _detachPlan(WorkPlan plan) => _guard(() async {
        await _store.setActive(widget.rootPath, null);
        _snack('Plan "${plan.name}" detached (still saved).');
      });

  Future<void> _deletePlan(WorkPlan plan) => _guard(() async {
        final ok = await _confirm(
          'Delete plan "${plan.name}"?',
          'Deletes the plan and all its WP outputs/reviews from the meta store. Applied code stays untouched.',
          confirmLabel: 'Delete',
        );
        if (!ok) return;
        await _store.delete(widget.rootPath, plan.id);
        _snack('Plan deleted.');
      });

  Future<void> _openPlanView(WorkPlan plan) {
    return WorkPlanResultView.open(
      context,
      projectRoot: widget.rootPath,
      planId: plan.id,
      fallbackPlan: plan,
    );
  }

  // ---------------------------------------------------------------------
  // Dialog helpers
  // ---------------------------------------------------------------------

  Future<bool> _confirm(String title, String body, {String confirmLabel = 'OK'}) async {
    if (!mounted) return false;
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(title),
            content: SizedBox(width: 520, child: Text(body)),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
              ElevatedButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(confirmLabel)),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _showMarkdownDialog(String title, String markdown) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      useSafeArea: false,
      builder: (ctx) => Dialog.fullscreen(
        child: Scaffold(
          appBar: AppBar(
            title: Text(title),
            leading: IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.of(ctx).pop()),
            actions: [
              IconButton(
                tooltip: 'Copy markdown',
                icon: const Icon(Icons.copy_all),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: markdown));
                  _snack('Copied to clipboard.');
                },
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(50, 25, 50, 30),
            child: MarkdownRender(markdown: markdown),
          ),
        ),
      ),
    );
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    final cs = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: error ? cs.error : null,
        content: Text(msg, style: error ? TextStyle(color: cs.onError) : null),
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<WorkPlan?>(
      valueListenable: _store.activePlanNotifier,
      builder: (context, plan, _) {
        return ValueListenableBuilder<AutoRunProgress?>(
          valueListenable: _service.autoRunNotifier,
          builder: (context, progress, __) {
            final autoRunning = progress?.isActive ?? false;

            return Container(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.25),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
              ),
              padding: const EdgeInsets.all(12),
              child: plan == null
                  ? _buildEmpty(context)
                  : _buildPlan(context, plan, progress, autoRunning: autoRunning),
            );
          },
        );
      },
    );
  }

  Widget _buildEmpty(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.architecture, size: 20),
            const SizedBox(width: 8),
            Text('Build', style: Theme.of(context).textTheme.titleSmall),
            const Spacer(),
            TextButton.icon(
              onPressed: _busy ? null : _loadPlan,
              icon: const Icon(Icons.folder_open, size: 18),
              label: const Text('Load plan'),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'No active work plan for this project. Describe what to build (or discuss it first and select the conversation), then craft a plan.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 10),
        ElevatedButton.icon(
          onPressed: _busy ? null : () => _craft(null),
          icon: const Icon(Icons.architecture),
          label: const Text('Craft Plan (prompt + selected conversation)'),
        ),
      ],
    );
  }

  Widget _buildPlan(BuildContext context, WorkPlan plan, AutoRunProgress? progress,
      {required bool autoRunning}) {
    final theme = Theme.of(context);
    final disabled = _busy || autoRunning || plan.hasRunningWp;
    final next = plan.nextPendingWp;
    final stale = plan.generatedNotApplied;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.architecture, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                plan.name,
                style: theme.textTheme.titleSmall,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            IconButton(
              tooltip: 'View plan',
              icon: const Icon(Icons.visibility_outlined, size: 20),
              onPressed: () => _openPlanView(plan),
            ),
            PopupMenuButton<String>(
              tooltip: 'Plan actions',
              enabled: !disabled,
              onSelected: (v) {
                switch (v) {
                  case 'load':
                    _loadPlan();
                    break;
                  case 'new':
                    _craft(plan);
                    break;
                  case 'detach':
                    _detachPlan(plan);
                    break;
                  case 'delete':
                    _deletePlan(plan);
                    break;
                }
              },
              itemBuilder: (ctx) => const [
                PopupMenuItem(value: 'load', child: Text('Load another plan')),
                PopupMenuItem(value: 'new', child: Text('Craft new plan from prompt')),
                PopupMenuItem(value: 'detach', child: Text('Detach (keep saved)')),
                PopupMenuItem(value: 'delete', child: Text('Delete plan')),
              ],
            ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _chip(context, plan.status.name, color: _statusColor(plan.status)),
            _chip(context, plan.progressLabel),
            if (plan.openAssumptionCount > 0)
              _chip(context, '${plan.openAssumptionCount} assumption(s) open', color: Colors.orange),
            if (plan.openManualTaskCount > 0) _chip(context, '${plan.openManualTaskCount} manual task(s)'),
            if (stale != null)
              _chip(context, 'WP ${stale.index} generated, not applied', color: Colors.amber),
            if (plan.hasRunningWp) _chip(context, 'WP running', color: theme.colorScheme.primary),
          ],
        ),
        _ConfigDriftHint(plan: plan, rootPath: widget.rootPath),
        if (plan.valueMoment.trim().isNotEmpty) ...[
          const SizedBox(height: 6),
          Text('Value moment: ${plan.valueMoment.trim()}',
              style: theme.textTheme.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
        ],
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ElevatedButton.icon(
              onPressed: disabled ? null : () => _revise(plan),
              icon: const Icon(Icons.edit_note, size: 18),
              label: const Text('Revise Plan'),
            ),
            ElevatedButton.icon(
              onPressed: disabled || next == null ? null : () => _nextWp(plan),
              icon: const Icon(Icons.play_arrow, size: 18),
              label: Text(next == null
                  ? 'No pending WP'
                  : plan.openAssumptionCount > 0
                      ? 'Accept all → WP ${next.index}'
                      : 'Next WP (${next.index})'),
            ),
            if (stale != null)
              ElevatedButton.icon(
                onPressed: _busy || autoRunning ? null : () => _openWpFiles(plan, stale.index),
                icon: const Icon(Icons.folder_open, size: 18),
                label: Text('Apply WP ${stale.index} files'),
              ),
            ElevatedButton.icon(
              onPressed: disabled || next == null ? null : () => _autoRun(plan),
              icon: const Icon(Icons.fast_forward, size: 18),
              label: Text('Auto-run ${plan.pendingCount} WP(s)'),
            ),
            ElevatedButton.icon(
              onPressed: disabled ? null : () => _review(plan),
              icon: const Icon(Icons.fact_check_outlined, size: 18),
              label: const Text('Review'),
            ),
            OutlinedButton.icon(
              onPressed: () => ManualTasksSheet.show(context, plan),
              icon: const Icon(Icons.checklist, size: 18),
              label: Text('Manual tasks (${plan.openManualTaskCount})'),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Checkbox(
                  value: _commitPerWp,
                  onChanged: autoRunning ? null : (v) => setState(() => _commitPerWp = v ?? true),
                ),
                Text('commit per WP (auto-run)', style: theme.textTheme.bodySmall),
              ],
            ),
          ],
        ),
        if (progress != null && (progress.isActive || progress.phase == AutoRunPhase.done)) ...[
          const SizedBox(height: 10),
          _buildAutoRunRow(context, progress),
        ],
        const SizedBox(height: 8),
        InkWell(
          onTap: () => setState(() => _showWps = !_showWps),
          child: Row(
            children: [
              Icon(_showWps ? Icons.expand_less : Icons.expand_more, size: 20),
              const SizedBox(width: 4),
              Text('Work packages (${plan.workPackages.length})', style: theme.textTheme.labelLarge),
            ],
          ),
        ),
        if (_showWps) ...[
          const SizedBox(height: 4),
          ...plan.workPackages.map((wp) => _buildWpRow(context, plan, wp, disabled: disabled)),
        ],
      ],
    );
  }

  Widget _buildAutoRunRow(BuildContext context, AutoRunProgress progress) {
    final active = progress.isActive;
    return Row(
      children: [
        if (active)
          const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
        else
          const Icon(Icons.check_circle_outline, size: 18),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '${progress.phase.name}${progress.currentWpIndex != null ? ' · WP ${progress.currentWpIndex}' : ''} — ${progress.message}',
            style: Theme.of(context).textTheme.bodySmall,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (active)
          TextButton.icon(
            onPressed: () {
              _service.cancelAutoRun();
              _snack('Auto-run cancel requested — stops after the current WP.');
            },
            icon: const Icon(Icons.stop, size: 18),
            label: const Text('Cancel'),
          ),
      ],
    );
  }

  Widget _buildWpRow(BuildContext context, WorkPlan plan, WorkPackage wp, {required bool disabled}) {
    final theme = Theme.of(context);
    final s = wp.status;

    final hasOutput = wp.outputFile != null || s == WorkPackageStatus.generated;
    final canRun = s == WorkPackageStatus.pending || s == WorkPackageStatus.failed;
    final canRerun = s == WorkPackageStatus.applied || s == WorkPackageStatus.skipped;
    final canSkip =
        s == WorkPackageStatus.pending || s == WorkPackageStatus.generated || s == WorkPackageStatus.failed;
    final canDiscard = s == WorkPackageStatus.generated || s == WorkPackageStatus.failed;

    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: _wpStatusIcon(s, theme),
      title: Text('WP ${wp.index} · ${wp.title}', overflow: TextOverflow.ellipsis),
      subtitle: Text(
        s == WorkPackageStatus.generated
            ? '${s.label} — open generated files to apply'
            : '${s.label}${wp.deliverable.isNotEmpty ? ' — ${wp.deliverable}' : ''}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodySmall,
      ),
      onTap: hasOutput ? () => _openWpFiles(plan, wp.index) : null,
      trailing: PopupMenuButton<String>(
        enabled: !disabled,
        onSelected: (v) {
          switch (v) {
            case 'files':
              _openWpFiles(plan, wp.index);
              break;
            case 'run':
              _runWp(plan, wp.index);
              break;
            case 'rerun':
              _runWp(plan, wp.index, force: true);
              break;
            case 'skip':
              _skipWp(plan, wp.index);
              break;
            case 'discard':
              _discardWp(plan, wp.index);
              break;
          }
        },
        itemBuilder: (ctx) => [
          if (hasOutput) const PopupMenuItem(value: 'files', child: Text('Open generated files (apply)')),
          if (canRun) const PopupMenuItem(value: 'run', child: Text('Run this WP (prompt = hint)')),
          if (canRerun) const PopupMenuItem(value: 'rerun', child: Text('Re-run (force)')),
          if (canSkip) const PopupMenuItem(value: 'skip', child: Text('Skip')),
          if (canDiscard) const PopupMenuItem(value: 'discard', child: Text('Discard output → pending')),
        ],
      ),
    );
  }

  Widget _wpStatusIcon(WorkPackageStatus s, ThemeData theme) {
    switch (s) {
      case WorkPackageStatus.pending:
        return const Icon(Icons.radio_button_unchecked, size: 18);
      case WorkPackageStatus.running:
        return const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2));
      case WorkPackageStatus.generated:
        return const Icon(Icons.hourglass_bottom, size: 18, color: Colors.amber);
      case WorkPackageStatus.applied:
        return Icon(Icons.check_circle, size: 18, color: theme.colorScheme.primary);
      case WorkPackageStatus.failed:
        return Icon(Icons.error_outline, size: 18, color: theme.colorScheme.error);
      case WorkPackageStatus.skipped:
        return const Icon(Icons.remove_circle_outline, size: 18, color: Colors.grey);
    }
  }

  Color _statusColor(WorkPlanStatus s) {
    switch (s) {
      case WorkPlanStatus.planned:
        return Colors.blueGrey;
      case WorkPlanStatus.executing:
        return Colors.blue;
      case WorkPlanStatus.done:
        return Colors.green;
    }
  }

  Widget _chip(BuildContext context, String text, {Color? color}) {
    final c = color ?? Theme.of(context).colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: c.withOpacity(0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: c.withOpacity(0.4)),
      ),
      child: Text(text, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: c)),
    );
  }
}

/// Amber hint when the active config differs from the one the plan was built on.
class _ConfigDriftHint extends StatefulWidget {
  const _ConfigDriftHint({required this.plan, required this.rootPath});

  final WorkPlan plan;
  final String rootPath;

  @override
  State<_ConfigDriftHint> createState() => _ConfigDriftHintState();
}

class _ConfigDriftHintState extends State<_ConfigDriftHint> {
  String? _key;
  Future<String?>? _future;

  Future<String?> _compute() async {
    try {
      final snapshot = await ProjectConfigProvider.resolveActiveConfigSnapshot(widget.rootPath);
      return widget.plan.configDriftHint(snapshot);
    } catch (e) {
      return 'active config could not be resolved: $e';
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: ProjectConfigProvider.activeConfigStateNotifier,
      builder: (context, version, _) {
        final key =
            '${widget.plan.id}|${widget.plan.configName}|${widget.plan.scopeRelPaths.join(',')}|$version|${widget.rootPath}';
        if (key != _key) {
          _key = key;
          _future = _compute();
        }

        return FutureBuilder<String?>(
          future: _future,
          builder: (context, snapshot) {
            final hint = snapshot.data;
            if (hint == null || hint.isEmpty) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber, size: 16, color: Colors.amber),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Config differs from plan: $hint',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.amber.shade900),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
