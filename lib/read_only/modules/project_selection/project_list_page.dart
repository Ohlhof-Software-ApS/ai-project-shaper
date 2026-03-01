import 'package:ai_project_shaper/read_only/modules/project_selection/project_info.dart';
import 'package:flutter/material.dart';

import 'project_list_view.dart';

class ProjectListPage extends StatelessWidget {
  const ProjectListPage({
    super.key,
    required this.rootPath,
    this.title = 'Select Project',
    this.onSelected,
    this.selectedProjectPath,
  });

  final String rootPath;
  final String title;
  final ValueChanged<ProjectInfo>? onSelected;
  final String? selectedProjectPath;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
      ),
      body: SafeArea(
        child: ProjectListView(
          rootPath: rootPath,
          title: title,
          showHeader: false,
          onSelected: onSelected,
          selectedProjectPath: selectedProjectPath,
        ),
      ),
    );
  }
}
