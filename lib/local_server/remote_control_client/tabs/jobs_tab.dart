import 'dart:convert';
import 'package:ai_project_shaper/local_server/remote_control_client/client_models/local_api_responses.dart';
import 'package:ai_project_shaper/local_server/remote_control_client/data/local_server_data_source.dart';
import 'package:flutter/material.dart';

class JobsTab extends StatelessWidget {
  final LocalServerDataSource? dataSource;
  final List<RemoteJob> jobs;

  const JobsTab({super.key, required this.dataSource, required this.jobs});

  void _viewResult(BuildContext context, String jobId) async {
    if (dataSource == null) return;
    try {
      final res = await dataSource!.getJobResult(jobId);
      if (!context.mounted) return;

      showDialog(
          context: context,
          builder: (_) => AlertDialog(
                title: const Text('Job Result'),
                content: SingleChildScrollView(
                  child: SelectableText(const JsonEncoder.withIndent('  ').convert(res)),
                ),
                actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
              ));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  void _resolveHumanReview(BuildContext context, String jobId) async {
    // In the future, you could open a picker here to send mobile photos to the review
    await dataSource?.resolveHumanReview(jobId, []);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Review bypassed.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (jobs.isEmpty) {
      return const Center(child: Text('No active jobs.'));
    }

    return ListView.builder(
      itemCount: jobs.length,
      itemBuilder: (context, index) {
        final job = jobs[index];
        final isWaiting = job.status == 'waiting';
        final isDone = job.status == 'success' || job.status == 'finished';

        return Card(
          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: ListTile(
            leading: isDone
                ? const Icon(Icons.check_circle, color: Colors.green)
                : const CircularProgressIndicator(),
            title: Text(job.type, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text('${job.status.toUpperCase()} \n${job.prompt}', maxLines: 2),
            trailing: isWaiting
                ? ElevatedButton(
                    onPressed: () => _resolveHumanReview(context, job.id),
                    child: const Text('Resolve Review'),
                  )
                : isDone
                    ? IconButton(
                        icon: const Icon(Icons.remove_red_eye),
                        onPressed: () => _viewResult(context, job.id),
                      )
                    : null,
          ),
        );
      },
    );
  }
}
//TODO In `_viewResult`, instead of showing a raw JSON `AlertDialog`, call `RemoteJobResultViewer.show(context, res)` with the fetched job result map. Ensure you import the new `remote_job_result_viewer.dart` file.
