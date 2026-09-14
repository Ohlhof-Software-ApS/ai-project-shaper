import 'dart:convert';

import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/work_plan_store.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/markdown_util.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/work_plan_view_support.dart';
import 'package:ai_project_shaper/v2/context/context_selector.dart';
import 'package:ai_project_shaper/v2/models/micro_plan.dart';
import 'package:ai_project_shaper/v2/models/v2_json.dart';
import 'package:ai_project_shaper/v2/models/wp_contract.dart';
import 'package:ai_project_shaper/v2/routing/stage_router.dart';
import 'package:ai_project_shaper/v2/routing/v2_config.dart';
import 'package:ai_project_shaper/v2/services/micro_plan_service.dart';
import 'package:ai_project_shaper/v2/stages/v2_stages.dart';
import 'package:ai_project_shaper/v2/store/micro_plan_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// ---------------------------------------------------------------------------
// Context preview — "what will the executor see" for one WP, free (no AI)
// ---------------------------------------------------------------------------

class _Preview {
  final RouteTarget target;
  final WpContract contract;
  final ContextSelection selection;
  final String input;
  final List<String> sections;
  final int surfaceFiles;

  const _Preview({
    required this.target,
    required this.contract,
    required this.selection,
    required this.input,
    required this.sections,
    required this.surfaceFiles,
  });
}

/// Micro Shaper v2: the deterministic context selection of a WP as the
/// executor would get it right now — mode, files in full, surface map,
/// dropped files, the assembled prompt. Builds a fresh snapshot from disk.
class ContextPreviewDialog extends StatefulWidget {
  const ContextPreviewDialog({
    super.key,
    required this.rootPath,
    required this.plan,
    required this.micro,
    required this.wp,
  });

  final String rootPath;
  final WorkPlan plan;
  final MicroPlan micro;
  final WorkPackage wp;

  static Future<void> show(
    BuildContext context, {
    required String rootPath,
    required WorkPlan plan,
    required MicroPlan micro,
    required WorkPackage wp,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => ContextPreviewDialog(rootPath: rootPath, plan: plan, micro: micro, wp: wp),
      ),
    );
  }

  @override
  State<ContextPreviewDialog> createState() => _ContextPreviewDialogState();
}

class _ContextPreviewDialogState extends State<ContextPreviewDialog> {
  late final Future<_Preview> _future = _build();

  Future<_Preview> _build() async {
    final ctx = await MicroRunContext.build(widget.rootPath);
    final config = await V2ConfigStore.load();
    final table = await StageRouter.instance.load();
    final target = table.targetFor(V2Stage.wpExecute);
    final contract = widget.micro.contractFor(widget.wp.index) ?? WpContract.fromLegacy(widget.wp);

    final selection = ContextSelector.select(
      snapshot: ctx.files,
      map: ctx.map,
      mode: target.contextMode,
      wp: widget.wp,
      contract: contract,
      budgetTokens: config.contextBudgetTokens,
    );

    final input = MicroWpExecutePart.buildInput(
      plan: widget.plan,
      micro: widget.micro,
      wp: widget.wp,
      contract: contract,
      selection: selection,
    );

    return _Preview(
      target: target,
      contract: contract,
      selection: selection,
      input: input,
      sections: ctx.sections,
      surfaceFiles: ctx.surfaceFileCount(selection),
    );
  }

  static String _cap(String s, [int max = 60000]) =>
      s.length <= max ? s : '${s.substring(0, max)}\n\n… (${s.length - max} more characters not shown)';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final wp = widget.wp;

    return Scaffold(
      appBar: AppBar(
        title: Text('Context preview — WP ${wp.index} · ${wp.title}'),
        actions: [
          FutureBuilder<_Preview>(
            future: _future,
            builder: (context, snap) => IconButton(
              tooltip: 'Copy executor prompt',
              icon: const Icon(Icons.copy_all),
              onPressed: snap.data == null
                  ? null
                  : () async {
                      await Clipboard.setData(ClipboardData(text: snap.data!.input));
                      if (context.mounted) WorkPlanUi.snack(context, 'Prompt copied.');
                    },
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: FutureBuilder<_Preview>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
                child:
                    Padding(padding: const EdgeInsets.all(24), child: Text('Preview failed: ${snap.error}')));
          }
          final p = snap.data;
          if (p == null) return const Center(child: CircularProgressIndicator());
          final sel = p.selection;
          final mono = theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace', height: 1.35);

          return ListView(
            padding: const EdgeInsets.fromLTRB(32, 16, 32, 40),
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  WorkPlanUi.chip(context, 'execute → ${p.target.label}', icon: Icons.alt_route),
                  WorkPlanUi.chip(context, '${sel.fullFiles.length} file(s) in full'),
                  WorkPlanUi.chip(context, '${p.surfaceFiles} file(s) as surface map'),
                  WorkPlanUi.chip(context,
                      '≈ ${_k(sel.estimatedTokens)} tokens of code context (+ prompt, spec, ledger, sections)'),
                  if (sel.dropped.isNotEmpty)
                    WorkPlanUi.chip(context, '${sel.dropped.length} dropped (over budget)',
                        color: Colors.amber.shade800),
                ],
              ),
              const SizedBox(height: 12),
              Text('Selection', style: theme.textTheme.titleSmall),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.all(10),
                color: theme.colorScheme.surfaceVariant.withOpacity(0.4),
                child: SelectableText(sel.explanation, style: mono),
              ),
              const SizedBox(height: 12),
              Text('Files attached in full', style: theme.textTheme.titleSmall),
              const SizedBox(height: 4),
              Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: sel.fullPaths.map((f) => WorkPlanUi.chip(context, f)).toList()),
              const SizedBox(height: 12),
              ExpansionTile(
                title: Text('Contract the executor is held to', style: theme.textTheme.titleSmall),
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    color: theme.colorScheme.surfaceVariant.withOpacity(0.4),
                    child: SelectableText(p.contract.toPromptBlock(), style: mono),
                  ),
                ],
              ),
              ExpansionTile(
                title: Text('Executor prompt (input text, ${_k(p.input.length ~/ 4)} tokens)',
                    style: theme.textTheme.titleSmall),
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    color: theme.colorScheme.surfaceVariant.withOpacity(0.4),
                    child: SelectableText(_cap(p.input), style: mono),
                  ),
                ],
              ),
              ExpansionTile(
                title: Text('Surface map section (${_k(sel.surfaceSection.length ~/ 4)} tokens)',
                    style: theme.textTheme.titleSmall),
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    color: theme.colorScheme.surfaceVariant.withOpacity(0.4),
                    child: SelectableText(
                        sel.hasSurface ? _cap(sel.surfaceSection) : '(no surface map in this mode)',
                        style: mono),
                  ),
                ],
              ),
              ExpansionTile(
                title: Text('Scope policy & asset sections (${p.sections.length})',
                    style: theme.textTheme.titleSmall),
                children: [
                  for (final s in p.sections)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      color: theme.colorScheme.surfaceVariant.withOpacity(0.4),
                      child: SelectableText(_cap(s, 20000), style: mono),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  static String _k(int n) => n >= 1000 ? '${(n / 1000).toStringAsFixed(1)}k' : '$n';
}

// ---------------------------------------------------------------------------
// Verify stored output — the verifier calibration (mutation test)
// ---------------------------------------------------------------------------

/// Micro Shaper v2: runs the routed `wp_verify` model against a STORED
/// `wp_NN_output.json` of any plan of the project — the ledger is never
/// touched. Mutate the stored output by hand between runs and check whether
/// the verifier catches it with a citation.
class VerifyStoredOutputDialog extends StatefulWidget {
  const VerifyStoredOutputDialog({super.key, required this.rootPath, this.plan, this.wpIndex});

  final String rootPath;
  final WorkPlan? plan;
  final int? wpIndex;

  static Future<void> show(BuildContext context, {required String rootPath, WorkPlan? plan, int? wpIndex}) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => VerifyStoredOutputDialog(rootPath: rootPath, plan: plan, wpIndex: wpIndex),
      ),
    );
  }

  @override
  State<VerifyStoredOutputDialog> createState() => _VerifyStoredOutputDialogState();
}

class _VerifyStoredOutputDialogState extends State<VerifyStoredOutputDialog> {
  final TextEditingController _contractCtrl = TextEditingController();

  List<WorkPlan> _plans = const <WorkPlan>[];
  WorkPlan? _plan;
  int? _wpIndex;
  bool _override = false;
  bool _loading = true;
  bool _running = false;
  WpVerifyResult? _result;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _contractCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final plans = await WorkPlanStore.instance.list(widget.rootPath);
    if (!mounted) return;
    WorkPlan? selected;
    if (widget.plan != null) {
      selected = plans.where((p) => p.id == widget.plan!.id).isNotEmpty
          ? plans.firstWhere((p) => p.id == widget.plan!.id)
          : widget.plan;
    } else if (plans.isNotEmpty) {
      selected = plans.first;
    }
    setState(() {
      _plans = plans;
      _plan = selected;
      _loading = false;
    });
    if (selected != null) {
      final wps = _wpsWithOutput(selected);
      final idx = widget.wpIndex != null && wps.any((w) => w.index == widget.wpIndex)
          ? widget.wpIndex
          : (wps.isEmpty ? null : wps.first.index);
      await _selectWp(idx);
    }
  }

  List<WorkPackage> _wpsWithOutput(WorkPlan plan) => plan.workPackages
      .where((w) =>
          w.outputFile != null ||
          w.status == WorkPackageStatus.applied ||
          w.status == WorkPackageStatus.generated)
      .toList(growable: false);

  Future<void> _selectPlan(WorkPlan? plan) async {
    setState(() {
      _plan = plan;
      _wpIndex = null;
      _result = null;
      _error = null;
    });
    if (plan == null) return;
    final wps = _wpsWithOutput(plan);
    await _selectWp(wps.isEmpty ? null : wps.first.index);
  }

  Future<void> _selectWp(int? index) async {
    final plan = _plan;
    setState(() {
      _wpIndex = index;
      _result = null;
      _error = null;
    });
    if (plan == null || index == null) {
      _contractCtrl.text = '';
      return;
    }
    final wp = plan.wpByIndex(index);
    if (wp == null) return;
    final micro = await MicroPlanStore.instance.load(plan.projectRoot, plan.id);
    final contract = micro?.contractFor(index) ?? WpContract.fromLegacy(wp);
    if (!mounted) return;
    setState(() => _contractCtrl.text = v2Pretty.convert(contract.toJson()));
  }

  Future<void> _run() async {
    final plan = _plan;
    final index = _wpIndex;
    if (plan == null || index == null) return;

    final unavailable = StageRouter.instance.unavailableProviders();
    final target = StageRouter.instance.targetFor(V2Stage.wpVerify);
    if (unavailable.contains(target.provider)) {
      setState(() => _error = 'wp_verify is routed to ${target.provider.label} without credentials.');
      return;
    }

    WpContract? contract;
    if (_override) {
      try {
        final decoded = jsonDecode(_contractCtrl.text);
        if (decoded is! Map) throw const FormatException('contract JSON must be an object');
        contract = WpContract.fromJson(Map<String, dynamic>.from(decoded), fallbackIndex: index)
            .copyWith(wpIndex: index);
      } catch (e) {
        setState(() => _error = 'Contract override is not valid JSON: $e');
        return;
      }
    }

    setState(() {
      _running = true;
      _result = null;
      _error = null;
    });
    try {
      final result =
          await MicroPlanService.instance.verifyStoredOutput(plan: plan, wpIndex: index, contract: contract);
      if (!mounted) return;
      setState(() => _result = result);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final plan = _plan;
    final wps = plan == null ? const <WorkPackage>[] : _wpsWithOutput(plan);
    final target = StageRouter.instance.targetFor(V2Stage.wpVerify);
    final mono = theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace', height: 1.35);

    return Scaffold(
      appBar: AppBar(title: const Text('Verify stored output — verifier calibration')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(32, 16, 32, 40),
              children: [
                Text(
                  'Protocol: back up the WP\'s wp_NN_output.json · verify the unchanged output (expect cited passes) · mutate ONE implementation inside a files[].code value (keep the button/type, drop the handler/mapping) · verify again (expect a fail/unclear naming the omission with an honest citation) · restore · repeat 5× across two plans. Target ≥4/5 caught, 0 false passes. If Flash fails, route wp_verify to a stronger model and repeat. The ledger is never touched here.',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 420,
                      child: DropdownButtonFormField<String>(
                        value: plan?.id,
                        isExpanded: true,
                        decoration: const InputDecoration(
                            labelText: 'Plan', border: OutlineInputBorder(), isDense: true),
                        items: [
                          for (final p in _plans)
                            DropdownMenuItem(
                              value: p.id,
                              child: Text(
                                  '${p.name} · ${p.progressLabel} · ${WorkPlanUi.fmtDateTime(p.updatedAt)}',
                                  overflow: TextOverflow.ellipsis),
                            ),
                        ],
                        onChanged: (id) =>
                            _selectPlan(id == null ? null : _plans.firstWhere((p) => p.id == id)),
                      ),
                    ),
                    SizedBox(
                      width: 360,
                      child: DropdownButtonFormField<int>(
                        value: wps.any((w) => w.index == _wpIndex) ? _wpIndex : null,
                        isExpanded: true,
                        decoration: const InputDecoration(
                            labelText: 'Work package with stored output',
                            border: OutlineInputBorder(),
                            isDense: true),
                        items: [
                          for (final w in wps)
                            DropdownMenuItem(
                                value: w.index,
                                child: Text('WP ${w.index} · ${w.title}', overflow: TextOverflow.ellipsis))
                        ],
                        onChanged: _selectWp,
                      ),
                    ),
                    WorkPlanUi.chip(context, 'wp_verify → ${target.label}', icon: Icons.alt_route),
                  ],
                ),
                if (plan != null && wps.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('This plan has no WP with a stored output.',
                        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error)),
                  ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Checkbox(value: _override, onChanged: (v) => setState(() => _override = v ?? false)),
                    Expanded(
                      child: Text(
                        'Override the contract for this verification only (edit the JSON below — sharpen vague criteria into code-level checks, add requirementIds)',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
                TextField(
                  controller: _contractCtrl,
                  enabled: _override,
                  minLines: 8,
                  maxLines: 30,
                  style: mono,
                  decoration: const InputDecoration(
                      border: OutlineInputBorder(), isDense: true, labelText: 'Contract (JSON)'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    ElevatedButton.icon(
                      onPressed: _running || plan == null || _wpIndex == null ? null : _run,
                      icon: _running
                          ? const SizedBox(
                              width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.science_outlined, size: 18),
                      label: Text(_running ? 'Verifying…' : 'Verify stored output'),
                    ),
                    const SizedBox(width: 12),
                    if (_result != null)
                      TextButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: microVerifyMarkdown(_result!)));
                          if (context.mounted) WorkPlanUi.snack(context, 'Verdict copied.');
                        },
                        icon: const Icon(Icons.copy, size: 16),
                        label: const Text('Copy verdict'),
                      ),
                  ],
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(_error!, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error)),
                ],
                if (_result != null) ...[
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Icon(_result!.passed ? Icons.verified : Icons.report_problem,
                          color: _result!.passed ? Colors.green.shade700 : Colors.orange.shade800),
                      const SizedBox(width: 8),
                      Text(_result!.passed ? 'PASSED' : 'NOT PASSED',
                          style: theme.textTheme.titleMedium?.copyWith(
                              color: _result!.passed ? Colors.green.shade700 : Colors.orange.shade800,
                              fontWeight: FontWeight.w700)),
                      const SizedBox(width: 12),
                      Text(
                          '${_result!.passCount}/${_result!.criteria.length} criteria · ${_result!.failCount} fail',
                          style: theme.textTheme.bodySmall),
                    ],
                  ),
                  const SizedBox(height: 8),
                  MarkdownRender(markdown: microVerifyMarkdown(_result!)),
                  const SizedBox(height: 8),
                  Text(
                      'Persisted as micro/wp_NN_verify_calibration_<ts>.md|json in the plan\'s meta folder; also in the job list.',
                      style: theme.textTheme.bodySmall),
                ],
              ],
            ),
    );
  }
}
