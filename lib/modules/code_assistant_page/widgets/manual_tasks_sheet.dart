import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/services/work_plan_service.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/work_plan_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The parking list: manual tasks the AI wanted done mid-WP (env vars, server,
/// assets, pub get, testing). Done after the last WP and before testing.
class ManualTasksSheet extends StatefulWidget {
  const ManualTasksSheet({super.key, required this.plan});

  final WorkPlan plan;

  static Future<void> show(BuildContext context, WorkPlan plan) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => FractionallySizedBox(heightFactor: 0.75, child: ManualTasksSheet(plan: plan)),
    );
  }

  @override
  State<ManualTasksSheet> createState() => _ManualTasksSheetState();
}

class _ManualTasksSheetState extends State<ManualTasksSheet> {
  final TextEditingController _addCtrl = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _addCtrl.dispose();
    super.dispose();
  }

  Future<void> _toggle(WorkPlan plan, int position, bool done) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await WorkPlanService.instance.setManualTaskDone(plan, position, done);
    } catch (e) {
      _snack('$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _add(WorkPlan plan) async {
    final text = _addCtrl.text.trim();
    if (text.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      await WorkPlanService.instance.addManualTask(plan, text);
      _addCtrl.clear();
    } catch (e) {
      _snack('$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copyOpen(WorkPlan plan) async {
    final open = plan.manualTasks.where((m) => !m.done).toList();
    if (open.isEmpty) {
      _snack('No open manual tasks.');
      return;
    }
    final text =
        open.map((m) => '- [ ] ${m.text}${m.wpIndex == null ? '' : ' (WP ${m.wpIndex})'}').join('\n');
    await Clipboard.setData(ClipboardData(text: text));
    _snack('Copied ${open.length} open task(s).');
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<WorkPlan?>(
      valueListenable: WorkPlanStore.instance.activePlanNotifier,
      builder: (context, active, _) {
        final plan = (active != null && active.id == widget.plan.id) ? active : widget.plan;
        final tasks = plan.manualTasks;

        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.checklist),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Manual tasks — ${plan.name} (${plan.openManualTaskCount} open)',
                      style: Theme.of(context).textTheme.titleMedium,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => _copyOpen(plan),
                    icon: const Icon(Icons.copy, size: 18),
                    label: const Text('Copy open'),
                  ),
                  IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.of(context).pop()),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Parked by the AI during planning/execution. Do them after the last WP, before testing.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              Expanded(
                child: tasks.isEmpty
                    ? const Center(child: Text('No manual tasks parked.'))
                    : ListView.separated(
                        itemCount: tasks.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (ctx, i) {
                          final t = tasks[i];
                          return CheckboxListTile(
                            dense: true,
                            value: t.done,
                            controlAffinity: ListTileControlAffinity.leading,
                            onChanged: _busy ? null : (v) => _toggle(plan, i, v ?? false),
                            title: Text(
                              t.text,
                              style: t.done
                                  ? const TextStyle(
                                      decoration: TextDecoration.lineThrough, color: Colors.grey)
                                  : null,
                            ),
                            secondary: t.wpIndex == null
                                ? null
                                : Text('WP ${t.wpIndex}', style: Theme.of(context).textTheme.bodySmall),
                          );
                        },
                      ),
              ),
              const Divider(height: 1),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _addCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Add a manual task',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onSubmitted: (_) => _add(plan),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: _busy ? null : () => _add(plan),
                    icon: const Icon(Icons.add),
                    label: const Text('Add'),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
