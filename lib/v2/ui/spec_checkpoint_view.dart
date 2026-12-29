import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/services/work_plan_service.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/markdown_util.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/work_plan_result_view.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/work_plan_view_support.dart';
import 'package:ai_project_shaper/v2/models/micro_plan.dart';
import 'package:flutter/material.dart';

/// Micro Shaper v2: the human checkpoint — "do we mean the same thing?"
///
/// Value/money moment and core risk are read back; the system spec and the
/// requirements ledger are editable (this is the one moment the big picture
/// is cheap to correct — text, no code). Assumptions are the v1 cards on the
/// same plan (confirm / adjust / reopen via WorkPlanService).
///
/// Accept freezes spec + ledger as the truth every later stage is verified
/// against. Re-craft with notes crafts a NEW plan (the old one stays saved).
class SpecCheckpointView extends StatefulWidget {
  const SpecCheckpointView({
    super.key,
    required this.plan,
    required this.micro,
    required this.busy,
    required this.onAccept,
    required this.onAcceptAndContinue,
    required this.onRecraft,
    required this.onDiscard,
  });

  final WorkPlan plan;
  final MicroPlan micro;
  final bool busy;
  final Future<void> Function(String spec, List<Requirement> requirements) onAccept;
  final Future<void> Function(String spec, List<Requirement> requirements) onAcceptAndContinue;
  final Future<void> Function(String notes) onRecraft;
  final Future<void> Function() onDiscard;

  @override
  State<SpecCheckpointView> createState() => _SpecCheckpointViewState();
}

class _ReqDraft {
  final TextEditingController id;
  final TextEditingController text;
  RequirementPriority priority;
  final String source;
  final Requirement? original;

  _ReqDraft.fromRequirement(Requirement q)
      : id = TextEditingController(text: q.id),
        text = TextEditingController(text: q.text),
        priority = q.priority,
        source = q.source,
        original = q;

  _ReqDraft.blank(int number)
      : id = TextEditingController(text: 'R$number'),
        text = TextEditingController(),
        priority = RequirementPriority.must,
        source = 'checkpoint',
        original = null;

  Requirement toRequirement() => Requirement(
        id: id.text.trim().toUpperCase(),
        text: text.text.trim(),
        priority: priority,
        source: source,
        status: original?.status ?? RequirementStatus.open,
        citations: original?.citations ?? const <String>[],
        wpIndexes: original?.wpIndexes ?? const <int>[],
      );

  void dispose() {
    id.dispose();
    text.dispose();
  }
}

class _SpecCheckpointViewState extends State<SpecCheckpointView> {
  final TextEditingController _specCtrl = TextEditingController();
  final List<_ReqDraft> _reqs = <_ReqDraft>[];
  bool _editSpec = false;
  bool _localBusy = false;
  DateTime? _syncedAt;
  String? _syncedPlanId;

  @override
  void initState() {
    super.initState();
    _reset();
  }

  @override
  void didUpdateWidget(covariant SpecCheckpointView old) {
    super.didUpdateWidget(old);
    if (widget.micro.workPlanId != _syncedPlanId || widget.micro.updatedAt != _syncedAt) {
      _reset();
    }
  }

  @override
  void dispose() {
    _specCtrl.dispose();
    for (final r in _reqs) {
      r.dispose();
    }
    super.dispose();
  }

  void _reset() {
    _specCtrl.text = widget.micro.systemSpec;
    for (final r in _reqs) {
      r.dispose();
    }
    _reqs
      ..clear()
      ..addAll(widget.micro.requirements.map(_ReqDraft.fromRequirement));
    _syncedAt = widget.micro.updatedAt;
    _syncedPlanId = widget.micro.workPlanId;
  }

  List<String> _problems() {
    final out = <String>[];
    final seen = <String>{};
    for (var i = 0; i < _reqs.length; i++) {
      final id = _reqs[i].id.text.trim().toUpperCase();
      final text = _reqs[i].text.text.trim();
      if (id.isEmpty) out.add('Row ${i + 1}: empty id');
      if (text.isEmpty) out.add('${id.isEmpty ? 'Row ${i + 1}' : id}: empty text');
      if (id.isNotEmpty && !seen.add(id)) out.add('$id: duplicate id');
    }
    return out;
  }

  List<Requirement> _requirements() => _reqs.map((r) => r.toRequirement()).toList(growable: false);

  bool get _busy => widget.busy || _localBusy;

  Future<void> _run(Future<void> Function() action) async {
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

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    WorkPlanUi.snack(context, msg, error: error);
  }

  Future<void> _accept({required bool andContinue}) async {
    final problems = _problems();
    if (problems.isNotEmpty) {
      _snack('Fix the ledger first: ${problems.join(' · ')}', error: true);
      return;
    }
    if (_reqs.isEmpty) {
      final ok = await WorkPlanUi.confirm(
        context,
        'Accept without requirements?',
        'An empty ledger means nothing can be verified later. Accept anyway?',
        confirmLabel: 'Accept anyway',
      );
      if (!ok) return;
    }
    final spec = _specCtrl.text;
    final reqs = _requirements();
    if (andContinue) {
      await widget.onAcceptAndContinue(spec, reqs);
    } else {
      await widget.onAccept(spec, reqs);
    }
  }

  Future<void> _recraft() async {
    final notes = await WorkPlanUi.promptText(
      context,
      title: 'Re-craft the spec with your notes',
      description:
          'What the spec got wrong or missed (money moment, seams, scope, stack). A NEW plan is crafted with these notes as the highest-priority input; this plan stays saved.',
      minLines: 6,
      confirmLabel: 'Re-craft spec',
    );
    if (notes == null || notes.trim().isEmpty) return;
    await widget.onRecraft(notes.trim());
  }

  Future<void> _discard() async {
    final ok = await WorkPlanUi.confirm(
      context,
      'Discard this spec?',
      'The plan is detached from this project (still saved in the meta store). Nothing on disk changes.',
      confirmLabel: 'Detach',
    );
    if (!ok) return;
    await widget.onDiscard();
  }

  // --- assumptions (v1 service on the same plan) ---

  Future<void> _setAssumption(PlanAssumption a, AssumptionStatus status, {String? note}) => _run(() async {
        await WorkPlanService.instance.updateAssumption(widget.plan, a.id, status: status, userNote: note);
      });

  Future<void> _adjust(PlanAssumption a) async {
    final note = await WorkPlanUi.promptText(
      context,
      title: 'Adjust ${a.id}',
      description: a.text,
      hint: 'Your adjustment — plan craft reads it as a decision.',
      initial: a.userNote,
      minLines: 3,
      confirmLabel: 'Save as adjusted',
    );
    if (note == null) return;
    await _setAssumption(a, AssumptionStatus.adjusted, note: note.trim());
  }

  Future<void> _confirmAll() => _run(() async {
        await WorkPlanService.instance.confirmAllOpenAssumptions(widget.plan);
      });

  // ---------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final plan = widget.plan;
    final micro = widget.micro;
    final problems = _problems();
    final mustCount = _reqs.where((r) => r.priority == RequirementPriority.must).length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
      children: [
        Row(
          children: [
            Icon(Icons.back_hand_outlined, color: Colors.amber.shade800),
            const SizedBox(width: 8),
            Expanded(
              child: Text('Do we mean the same thing? — ${plan.name}',
                  style: theme.textTheme.titleLarge, overflow: TextOverflow.ellipsis),
            ),
            TextButton.icon(
              onPressed: () => WorkPlanResultView.open(context,
                  projectRoot: plan.projectRoot, planId: plan.id, fallbackPlan: plan),
              icon: const Icon(Icons.open_in_new, size: 16),
              label: const Text('v1 view'),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'This is the one moment the big picture is cheap to fix: text, no code. Everything below the line becomes the truth every executor and verifier is held to — edit it like you would edit a brief for a strong colleague who will never see this conversation.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        _card(
          context,
          'Value moment · money moment · core risk',
          icon: Icons.flag,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _kv(context, 'Value moment (the click that proves it works)', plan.valueMoment),
              _kv(context, 'Money moment (what makes the client pay / the visitor convert)',
                  micro.moneyMoment),
              _kv(context, 'Core risk (assumption a1)', plan.coreRisk),
              Text('To change these three, use "Re-craft spec with notes" — they anchor the whole spec.',
                  style: theme.textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
            ],
          ),
        ),
        _card(
          context,
          'System spec (module map · data model · seams · conventions · commands)',
          icon: Icons.account_tree_outlined,
          trailing: IconButton(
            tooltip: _editSpec ? 'Show rendered' : 'Edit markdown',
            icon: Icon(_editSpec ? Icons.visibility_outlined : Icons.edit_outlined, size: 20),
            onPressed: () => setState(() => _editSpec = !_editSpec),
          ),
          child: _editSpec
              ? TextField(
                  controller: _specCtrl,
                  minLines: 12,
                  maxLines: 60,
                  style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace', height: 1.4),
                  decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
                )
              : MarkdownRender(
                  markdown: _specCtrl.text.trim().isEmpty ? '_(no system spec)_' : _specCtrl.text),
        ),
        _card(
          context,
          'Requirements ledger (${_reqs.length} · $mustCount must)',
          icon: Icons.checklist,
          trailing: TextButton.icon(
            onPressed: () => setState(() => _reqs.add(_ReqDraft.blank(_reqs.length + 1))),
            icon: const Icon(Icons.add, size: 16),
            label: const Text('Add'),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Each line must be checkable by READING CODE ("clicking X posts to /y and shows Z"). Must = without it the value or money moment does not happen. The verifier marks each id satisfied/missing with a file:line citation.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < _reqs.length; i++) _reqRow(context, i),
              if (problems.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(problems.join(' · '),
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error)),
              ],
            ],
          ),
        ),
        _card(
          context,
          'Assumptions (${plan.openAssumptionCount} open)',
          icon: Icons.help_outline,
          trailing: plan.openAssumptionCount > 0
              ? TextButton.icon(
                  onPressed: _busy ? null : _confirmAll,
                  icon: const Icon(Icons.done_all, size: 16),
                  label: const Text('Confirm all open'),
                )
              : null,
          child: plan.assumptions.isEmpty
              ? Text('(none)', style: theme.textTheme.bodySmall)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                        'Confirmed/adjusted ones are decisions for plan craft; open ones mean "follow the recommendation".',
                        style: theme.textTheme.bodySmall),
                    const SizedBox(height: 8),
                    for (final a in plan.assumptions) _assumptionCard(context, a),
                  ],
                ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ElevatedButton.icon(
              onPressed: _busy ? null : () => _accept(andContinue: true),
              icon: const Icon(Icons.play_arrow, size: 18),
              label: const Text('Accept & continue run (plan → WPs → review)'),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _accept(andContinue: false),
              icon: const Icon(Icons.check, size: 18),
              label: const Text('Accept spec only'),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : _recraft,
              icon: const Icon(Icons.edit_note, size: 18),
              label: const Text('Re-craft spec with notes…'),
            ),
            TextButton.icon(
              onPressed: _busy ? null : _discard,
              icon: const Icon(Icons.delete_sweep_outlined, size: 18),
              label: const Text('Discard (detach)'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _reqRow(BuildContext context, int i) {
    final r = _reqs[i];
    final theme = Theme.of(context);
    final st = r.original?.status;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: TextField(
              controller: r.id,
              style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
              decoration: const InputDecoration(
                  isDense: true, border: OutlineInputBorder(), contentPadding: EdgeInsets.all(8)),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: r.text,
              minLines: 1,
              maxLines: 4,
              style: theme.textTheme.bodySmall,
              decoration: InputDecoration(
                isDense: true,
                border: const OutlineInputBorder(),
                contentPadding: const EdgeInsets.all(8),
                helperText: st == null || st == RequirementStatus.open ? null : 'status: ${st.name}',
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(width: 8),
          ChoiceChip(
            label: Text(r.priority.name, style: const TextStyle(fontSize: 12)),
            selected: r.priority == RequirementPriority.must,
            onSelected: (_) => setState(() {
              r.priority = r.priority == RequirementPriority.must
                  ? RequirementPriority.should
                  : RequirementPriority.must;
            }),
          ),
          IconButton(
            tooltip: 'Remove',
            icon: const Icon(Icons.close, size: 18),
            onPressed: () => setState(() => _reqs.removeAt(i).dispose()),
          ),
        ],
      ),
    );
  }

  Widget _assumptionCard(BuildContext context, PlanAssumption a) {
    final theme = Theme.of(context);
    final color = WorkPlanUi.assumptionColor(a.status);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              WorkPlanUi.chip(context, a.id, color: color),
              const SizedBox(width: 6),
              WorkPlanUi.chip(context, a.status.name, color: color),
            ],
          ),
          const SizedBox(height: 6),
          SelectableText(a.text, style: theme.textTheme.bodyMedium),
          if (a.recommendation.trim().isNotEmpty)
            Text('Recommendation: ${a.recommendation.trim()}',
                style: theme.textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
          if (a.userNote.trim().isNotEmpty)
            Text('Your note: ${a.userNote.trim()}', style: theme.textTheme.bodySmall),
          Wrap(
            spacing: 4,
            children: [
              if (a.status != AssumptionStatus.confirmed)
                TextButton.icon(
                  onPressed: _busy ? null : () => _setAssumption(a, AssumptionStatus.confirmed),
                  icon: const Icon(Icons.check, size: 16),
                  label: const Text('Confirm'),
                ),
              TextButton.icon(
                onPressed: _busy ? null : () => _adjust(a),
                icon: const Icon(Icons.edit, size: 16),
                label: Text(a.status == AssumptionStatus.adjusted ? 'Edit adjustment' : 'Adjust…'),
              ),
              if (a.status != AssumptionStatus.open)
                TextButton.icon(
                  onPressed: _busy ? null : () => _setAssumption(a, AssumptionStatus.open),
                  icon: const Icon(Icons.undo, size: 16),
                  label: const Text('Reopen'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _card(BuildContext context, String title,
      {required Widget child, IconData? icon, Widget? trailing}) {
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
                if (trailing != null) trailing,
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
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(k, style: theme.textTheme.labelLarge),
          SelectableText(v.trim().isEmpty ? '(none)' : v.trim(), style: theme.textTheme.bodyMedium),
        ],
      ),
    );
  }
}
