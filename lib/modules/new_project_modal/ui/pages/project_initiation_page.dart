import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'package:flutter/material.dart';

import '../../domain/project_initiation/project_file_system.dart';
import '../../domain/project_initiation/project_initiation_controller.dart';
import '../../domain/project_initiation/project_initiation_state.dart';
import '../widgets/markdown_utils.dart';
import '../widgets/validated_text_field.dart';

class ProjectInitiationPage extends StatefulWidget {
  final AiDataSource aiDataSource;
  final String projectsFolderPath; // Pass kAiProjectsFolderPath here

  const ProjectInitiationPage({super.key, required this.aiDataSource, required this.projectsFolderPath});

  @override
  State<ProjectInitiationPage> createState() => _ProjectInitiationPageState();
}

class _ProjectInitiationPageState extends State<ProjectInitiationPage> {
  late final ProjectInitiationController controller;
  late final TextEditingController nameCtrl;
  late final TextEditingController descCtrl;

  @override
  void initState() {
    super.initState();
    controller = ProjectInitiationController(
      ai: widget.aiDataSource,
      fs: const LocalProjectFileSystem(),
      projectsFolderPath: widget.projectsFolderPath,
    );
    nameCtrl = TextEditingController();
    descCtrl = TextEditingController();

    nameCtrl.addListener(() => controller.updateName(nameCtrl.text));
    descCtrl.addListener(() => controller.updateDescription(descCtrl.text));
  }

  @override
  void dispose() {
    nameCtrl.dispose();
    descCtrl.dispose();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final s = controller.state;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Project Initiation'),
            leading: IconButton(
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.of(context).maybePop(),
            ),
          ),
          body: SafeArea(
            child: _buildBodyForState(s),
          ),
        );
      },
    );
  }

  Widget _buildBodyForState(ProjectInitiationState s) {
    switch (s.step) {
      case ProjectInitiationStep.input:
        return _buildInputStep(s);
      case ProjectInitiationStep.feedback:
        return _buildFeedbackStep(s);
      case ProjectInitiationStep.summaryReview:
        return _buildSummaryReviewStep(s);
      case ProjectInitiationStep.creating:
        return _buildCreatingStep();
      case ProjectInitiationStep.success:
        return _buildSuccessStep(s);
      case ProjectInitiationStep.error:
        return _buildErrorStep(s);
    }
  }

  Widget _buildInputStep(ProjectInitiationState s) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Describe your new project', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          ValidatedTextField(
            controller: nameCtrl,
            label: 'Project name (lowercase_with_underscores)',
            hint: 'e.g. my_cool_game',
            errorText: _nameErrorText(nameCtrl.text),
          ),
          const SizedBox(height: 12),
          ValidatedTextField(
            controller: descCtrl,
            label: 'Initial description',
            hint: 'What will this project do? Goals, constraints, target platform, etc.',
            maxLines: 8,
          ),
          const Spacer(),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: s.isBusy ? null : () => controller.submitInitialInput(),
                  icon: const Icon(Icons.send),
                  label: s.isBusy ? const Text('Submitting...') : const Text('Rate and draft summary'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFeedbackStep(ProjectInitiationState s) {
    final rating = s.rating;
    // if (s.summary != null) descCtrl.text = s.summary!.markdownDescription;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Improve your description', style: Theme.of(context).textTheme.titleLarge),
          if (rating != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Chip(label: Text('Score: ${rating.score.toStringAsFixed(1)}')),
                const SizedBox(width: 8),
                Expanded(child: Text(rating.reasoning)),
              ],
            ),
            const SizedBox(height: 12),
            Text('Feedback', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            ...rating.feedback.map((f) => Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('• '),
                    Expanded(
                        child: Text(
                      f.trim(),
                      maxLines: 1,
                    )),
                  ],
                )),
            const SizedBox(height: 12),
            if (rating.questions.isNotEmpty) ...[
              Text('Questions', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              ...rating.questions.map((q) => Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('• '),
                      Expanded(child: Text(q)),
                    ],
                  )),
            ],
            const SizedBox(height: 12),
          ],
          ValidatedTextField(
            controller: descCtrl,
            label: 'Update description',
            hint: 'Edit based on feedback and answer questions above.',
            maxLines: 10,
          ),
          const Spacer(),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: s.isBusy ? null : () => controller.reRateAndMaybeSummarize(),
                  icon: const Icon(Icons.refresh),
                  label: s.isBusy
                      ? const Text('Re-rating...')
                      : const Text('Re-rate and regenerate summary if >= 4.0'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryReviewStep(ProjectInitiationState s) {
    final summary = s.summary;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Review summary and modules', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (summary != null) ...[
                    MarkdownRender(markdown: summary.markdownDescription),
                    const SizedBox(height: 16),
                    Text('Modules', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    ...summary.modules.map((m) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(m.title),
                          leading: Text(m.id),
                          subtitle: Text('${m.description} || acceptanceCriteria: ${m.acceptanceCriteria}'),
                          trailing: Text(m.priority),
                        )),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: s.isBusy ? null : controller.reviseFromSummary,
                  icon: const Icon(Icons.edit),
                  label: const Text('Revise description'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: s.isBusy ? null : () => controller.approveAndCreateProject(),
                  icon: const Icon(Icons.check_circle),
                  label: s.isBusy ? const Text('Creating...') : const Text('Approve and create project'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCreatingStep() {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 12),
          Text('Creating project...'),
        ],
      ),
    );
  }

  Widget _buildSuccessStep(ProjectInitiationState s) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const SizedBox(height: 24),
          const Icon(Icons.check_circle, color: Colors.green, size: 64),
          const SizedBox(height: 12),
          const Text('Project created successfully!'),
          if (s.errorMessage != null) ...[
            const SizedBox(height: 8),
            SelectableText(s.errorMessage!),
          ],
          const Spacer(),
          FilledButton.icon(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.close),
            label: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorStep(ProjectInitiationState s) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 16),
          Row(
            children: [
              const Icon(Icons.error, color: Colors.red),
              const SizedBox(width: 8),
              Expanded(child: Text(s.errorMessage ?? 'Unknown error')),
            ],
          ),
          const Spacer(),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.close),
                  label: const Text('Close'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String? _nameErrorText(String value) {
    final v = value.trim();
    if (v.isEmpty) return null;
    final valid = RegExp(r'^[a-z0-9_]+$').hasMatch(v);
    return valid ? null : 'Only lowercase letters, numbers, and underscores are allowed';
  }
}
