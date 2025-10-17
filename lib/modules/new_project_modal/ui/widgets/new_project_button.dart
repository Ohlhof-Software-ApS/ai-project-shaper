import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'package:flutter/material.dart';

import '../pages/project_initiation_page.dart';

class NewProjectButton extends StatelessWidget {
  final AiDataSource aiDataSource;
  final String projectsFolderPath; // Pass kAiProjectsFolderPath
  final String label;

  const NewProjectButton({
    super.key,
    required this.aiDataSource,
    required this.projectsFolderPath,
    this.label = 'New Project',
  });

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
      onPressed: () => _openProjectInitiation(context),
      icon: const Icon(Icons.add_circle_outline),
      label: Text(label),
    );
  }

  Future<void> _openProjectInitiation(BuildContext context) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => ProjectInitiationPage(
          aiDataSource: aiDataSource,
          projectsFolderPath: projectsFolderPath, // e.g., kAiProjectsFolderPath
        ),
      ),
    );
  }
}
