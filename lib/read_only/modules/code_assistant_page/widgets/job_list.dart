import 'package:flutter/material.dart';

import '../utils/job_manager.dart';
import '../utils/job_models.dart';
import 'job_result_viewer.dart';
import 'package:ai_project_shaper/read_only/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/read_only/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/read_only/modules/code_assistant_page/utils/global_job_starter.dart';
import 'job_tile.dart';

// Added: ability to view results of finished jobs (Markdown and Dart code)
class JobList extends StatelessWidget {
  const JobList({super.key, required this.manager, this.onRespondToResult});

  final AiCodeJobManager manager;
  final ValueChanged<GenerationJob>? onRespondToResult;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: manager,
      builder: (context, _) {
        final jobs = manager.jobs;
        if (jobs.isEmpty) {
          return const SizedBox.shrink();
        }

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
                    if (manager.jobs.any((j) => j.status == JobStatus.success || j.status == JobStatus.error))
                      TextButton.icon(
                        onPressed: manager.clearFinished,
                        icon: const Icon(Icons.clear_all),
                        label: const Text('Clear finished'),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                // Scrollable list inside the card
                Flexible(
                  child: ListView.separated(
                    itemCount: jobs.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final j = jobs[index];

                      final hasResult = j.result is PersistableResult || j.result is ImageResult;
                      final canOpen = hasResult &&
                          (j.status == JobStatus.success ||
                              (j.status == JobStatus.error && j.result is PersistableResult));

                      // Build navigation list of finished jobs with viewable results
                      final navigableJobs = jobs
                          .where((e) =>
                              (e.status == JobStatus.success ||
                                  (e.status == JobStatus.error && e.result is PersistableResult)) &&
                              (e.result is PersistableResult || e.result is ImageResult))
                          .toList();

                      return Padding(
                        padding: index == 0 ? const EdgeInsets.only(top: 40.0) : EdgeInsets.zero,
                        child: JobTile(
                          job: j,
                          onRemove: () => manager.removeJob(j.id),
                          onRerun: () {
                            final newJob = manager.rerunJob(j);
                            GlobalJobStarter.instance.watchAndMaybeResume(newJob);
                          },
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
