import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/markdown_util.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/work_plan_view_support.dart';
import 'package:ai_project_shaper/v2/models/micro_plan.dart';
import 'package:ai_project_shaper/v2/services/micro_results.dart';
import 'package:flutter/material.dart';

/// Micro Shaper v2: the requirement × work-package matrix — the "did we drop
/// 20 % of the points" question made visible.
///
/// Rows come from [MicroPlan.ledgerMatrix]; a cell is grey (WP does not touch
/// the requirement), outlined (planned, no verify yet), blue (in progress /
/// verifier did not rule), green (satisfied with citation) or red (missing).
/// Tapping a cell opens that WP's latest verify verdict.
class LedgerMatrixView extends StatelessWidget {
  const LedgerMatrixView({super.key, required this.plan, required this.micro});

  final WorkPlan plan;
  final MicroPlan micro;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (micro.requirements.isEmpty) {
      return Text(
          'No requirements ledger — this plan has no v2 spec (v1-crafted plan, or spec craft did not run).',
          style: theme.textTheme.bodySmall);
    }

    final rows = micro.ledgerMatrix();
    final wpIndexes = <int>{};
    for (final r in rows) {
      wpIndexes.addAll(r.cells.keys);
    }
    final wps = wpIndexes.toList()..sort();
    final warnings = micro.coverageWarnings();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            WorkPlanUi.chip(context, '${micro.satisfiedCount}/${micro.requirements.length} satisfied',
                color: Colors.green.shade700, icon: Icons.check),
            WorkPlanUi.chip(context, '${micro.openMustCount} must open',
                color: micro.openMustCount == 0 ? Colors.green.shade700 : Colors.orange.shade800),
            _legend(context, LedgerCell.planned, 'planned'),
            _legend(context, LedgerCell.inProgress, 'in progress / not ruled'),
            _legend(context, LedgerCell.satisfied, 'satisfied (cited)'),
            _legend(context, LedgerCell.missing, 'missing'),
          ],
        ),
        if (warnings.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.amber.withOpacity(0.10),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.amber.shade700.withOpacity(0.5)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Coverage warnings (plan defects, not code defects)',
                    style: theme.textTheme.labelLarge?.copyWith(color: Colors.amber.shade900)),
                for (final w in warnings) Text('• $w', style: theme.textTheme.bodySmall),
              ],
            ),
          ),
        ],
        const SizedBox(height: 10),
        Table(
          columnWidths: {
            0: const FixedColumnWidth(60),
            1: const FlexColumnWidth(),
            for (var i = 0; i < wps.length; i++) i + 2: const FixedColumnWidth(46),
          },
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          border: TableBorder.symmetric(
              inside: BorderSide(color: theme.colorScheme.outlineVariant.withOpacity(0.6))),
          children: [
            TableRow(
              decoration: BoxDecoration(color: theme.colorScheme.surfaceVariant.withOpacity(0.5)),
              children: [
                _head(context, 'R'),
                _head(context, 'Requirement'),
                for (final w in wps) _head(context, 'WP $w', center: true),
              ],
            ),
            for (final row in rows)
              TableRow(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(6),
                    child: WorkPlanUi.chip(context, row.requirement.id, color: _reqColor(row.requirement)),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                    child: Tooltip(
                      message: row.requirement.citations.isEmpty
                          ? '${row.requirement.priority.name} · ${row.requirement.status.name} · no citations yet'
                          : 'cites: ${row.requirement.citations.join(', ')}',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(row.requirement.text,
                              style: theme.textTheme.bodySmall, maxLines: 3, overflow: TextOverflow.ellipsis),
                          Text(
                            '${row.requirement.priority.name} · ${row.requirement.status.name}'
                            '${row.requirement.citations.isEmpty ? '' : ' · ${row.requirement.citations.length} citation(s)'}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  for (final w in wps) _cell(context, row, w),
                ],
              ),
          ],
        ),
      ],
    );
  }

  Widget _head(BuildContext context, String text, {bool center = false}) {
    return Padding(
      padding: const EdgeInsets.all(6),
      child: Text(text,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w700),
          textAlign: center ? TextAlign.center : TextAlign.start),
    );
  }

  Widget _cell(BuildContext context, LedgerRow row, int wpIndex) {
    final cell = row.cells[wpIndex] ?? LedgerCell.none;
    final (color, icon) = _style(context, cell);
    return InkWell(
      onTap: cell == LedgerCell.none ? null : () => _showCell(context, row.requirement, wpIndex),
      child: SizedBox(
        height: 40,
        child: Center(child: Icon(icon, size: 18, color: color)),
      ),
    );
  }

  Widget _legend(BuildContext context, LedgerCell cell, String label) {
    final (color, icon) = _style(context, cell);
    return WorkPlanUi.chip(context, label, color: color, icon: icon);
  }

  (Color, IconData) _style(BuildContext context, LedgerCell cell) {
    final theme = Theme.of(context);
    switch (cell) {
      case LedgerCell.none:
        return (theme.colorScheme.outlineVariant, Icons.remove);
      case LedgerCell.planned:
        return (theme.colorScheme.onSurfaceVariant, Icons.radio_button_unchecked);
      case LedgerCell.inProgress:
        return (Colors.blue.shade700, Icons.hourglass_bottom);
      case LedgerCell.satisfied:
        return (Colors.green.shade700, Icons.check_circle);
      case LedgerCell.missing:
        return (theme.colorScheme.error, Icons.cancel);
    }
  }

  Color _reqColor(Requirement q) {
    switch (q.status) {
      case RequirementStatus.satisfied:
        return Colors.green.shade700;
      case RequirementStatus.missing:
        return Colors.red.shade700;
      case RequirementStatus.inProgress:
        return Colors.blue.shade700;
      case RequirementStatus.deferred:
        return Colors.grey;
      case RequirementStatus.open:
        return q.isMust ? Colors.orange.shade800 : Colors.blueGrey;
    }
  }

  Future<void> _showCell(BuildContext context, Requirement q, int wpIndex) async {
    final wp = plan.wpByIndex(wpIndex);
    final verify = micro.latestVerify(wpIndex);
    final contract = micro.contractFor(wpIndex);
    final theme = Theme.of(context);

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${q.id} × WP $wpIndex${wp == null ? '' : ' — ${wp.title}'}'),
        content: SizedBox(
          width: 820,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText('${q.id} [${q.priority.name}] ${q.text}', style: theme.textTheme.bodyMedium),
                if (q.citations.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text('Citations on the ledger: ${q.citations.join(', ')}',
                      style: theme.textTheme.bodySmall),
                ],
                if (contract != null && contract.acceptanceCriteria.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text('Contract criteria of WP $wpIndex', style: theme.textTheme.labelLarge),
                  for (final c in contract.acceptanceCriteria) Text('• $c', style: theme.textTheme.bodySmall),
                ],
                const SizedBox(height: 12),
                Text('Latest verify of WP $wpIndex', style: theme.textTheme.labelLarge),
                const SizedBox(height: 4),
                if (verify == null)
                  Text('Not verified yet — the cell is "planned".', style: theme.textTheme.bodySmall)
                else
                  MarkdownRender(markdown: microVerifyMarkdown(verify)),
              ],
            ),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close'))],
      ),
    );
  }
}
