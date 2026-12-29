import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/work_plan_store.dart';
import 'package:flutter/material.dart';

/// Fullscreen picker over all saved work plans of a project. Pops the plan id.
class WorkPlanPickerModal extends StatefulWidget {
  const WorkPlanPickerModal({super.key, required this.rootPath});

  final String rootPath;

  static Future<String?> show(BuildContext context, String rootPath) {
    return showDialog<String>(
      context: context,
      useSafeArea: false,
      builder: (_) => Dialog.fullscreen(child: WorkPlanPickerModal(rootPath: rootPath)),
    );
  }

  @override
  State<WorkPlanPickerModal> createState() => _WorkPlanPickerModalState();
}

class _WorkPlanPickerModalState extends State<WorkPlanPickerModal> {
  List<WorkPlan> _all = const [];
  List<WorkPlan> _filtered = const [];
  bool _loading = true;
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(_onSearch);
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final plans = await WorkPlanStore.instance.list(widget.rootPath);
    if (!mounted) return;
    setState(() {
      _all = plans;
      _loading = false;
    });
    _onSearch();
  }

  void _onSearch() {
    final q = _searchCtrl.text.toLowerCase().trim();
    setState(() {
      _filtered = q.isEmpty
          ? _all
          : _all.where((p) {
              if (p.name.toLowerCase().contains(q)) return true;
              if (p.goal.toLowerCase().contains(q)) return true;
              if (p.valueMoment.toLowerCase().contains(q)) return true;
              return p.workPackages.any((w) => w.title.toLowerCase().contains(q));
            }).toList(growable: false);
    });
  }

  Future<void> _delete(WorkPlan plan) async {
    final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text('Delete plan "${plan.name}"?'),
            content:
                const Text('Deletes the plan and its WP outputs from the meta store. Applied code stays.'),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
              ElevatedButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Delete')),
            ],
          ),
        ) ??
        false;
    if (!ok) return;

    await WorkPlanStore.instance.delete(widget.rootPath, plan.id);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final active = WorkPlanStore.instance.activePlan;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Load Work Plan'),
        leading: IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.of(context).pop()),
        actions: [
          IconButton(tooltip: 'Refresh', icon: const Icon(Icons.refresh), onPressed: _load),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: TextField(
              controller: _searchCtrl,
              decoration: const InputDecoration(
                labelText: 'Search plans…',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _filtered.isEmpty
                    ? const Center(child: Text('No work plans found for this project.'))
                    : ListView.separated(
                        itemCount: _filtered.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (ctx, i) {
                          final p = _filtered[i];
                          final isActive = active?.id == p.id;
                          final goal = p.goal.trim().split('\n').first;

                          return ListTile(
                            leading: Icon(isActive ? Icons.check_circle : Icons.architecture,
                                color: isActive ? Theme.of(context).colorScheme.primary : null),
                            title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 4),
                                Text(
                                  '${p.status.name} · ${p.progressLabel} · ${p.openAssumptionCount} open assumption(s) · '
                                  'config ${p.configName} · updated ${_fmt(p.updatedAt)}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  goal,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.grey),
                                ),
                              ],
                            ),
                            trailing: IconButton(
                              tooltip: 'Delete plan',
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () => _delete(p),
                            ),
                            onTap: () => Navigator.of(context).pop(p.id),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  String _fmt(DateTime dt) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)} ${two(dt.hour)}:${two(dt.minute)}';
  }
}
