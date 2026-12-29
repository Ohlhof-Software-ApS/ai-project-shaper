import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:flutter/material.dart';

import '../utils/job_manager.dart';
import '../utils/job_models.dart';
import 'job_result_viewer.dart';
import 'job_tile.dart';

/// The job list card: progress UI for all asks, image jobs and build stages.
class JobList extends StatelessWidget {
  const JobList({super.key, required this.manager, this.onRespondToResult});

  final AiCodeJobManager manager;
  final ValueChanged<GenerationJob>? onRespondToResult;

  bool _canOpen(GenerationJob j) {
    return j.result is PersistableResult && (j.status == JobStatus.success || j.status == JobStatus.error);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: manager,
      builder: (context, _) {
        final jobs = manager.jobs;
        if (jobs.isEmpty) return const SizedBox.shrink();

        final navigableJobs = jobs.where(_canOpen).toList(growable: false);

        return Card(
          elevation: 2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.history),
                    const SizedBox(width: 8),
                    Text('Generation jobs', style: Theme.of(context).textTheme.titleMedium),
                    const Spacer(),
                    if (jobs.any((j) => j.isTerminal))
                      TextButton.icon(
                        onPressed: manager.clearFinished,
                        icon: const Icon(Icons.clear_all),
                        label: const Text('Clear finished'),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: ListView.separated(
                    itemCount: jobs.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final j = jobs[index];
                      final canOpen = _canOpen(j);

                      return Padding(
                        padding: index == 0 ? const EdgeInsets.only(top: 40.0) : EdgeInsets.zero,
                        child: JobTile(
                          job: j,
                          onRemove: () => manager.removeJob(j.id),
                          onRerun: () => manager.rerunJob(j),
                          onOpenResults: canOpen
                              ? () => JobResultViewer.open(
                                    context: context,
                                    job: j,
                                    allJobs: navigableJobs,
                                    onRespondToResult: onRespondToResult,
                                  )
                              : null,
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
