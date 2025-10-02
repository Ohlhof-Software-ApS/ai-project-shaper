import 'package:flutter/material.dart';

import '../models/project_info.dart';
import 'projects_list_view.dart';

class ProjectsListPage extends StatelessWidget {
  const ProjectsListPage({
    super.key,
    required this.rootPath,
    this.title = 'Available Projects',
  });

  final String rootPath;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: ProjectsListView(
          rootPath: rootPath,
          title: title,
          showHeader: false,
        ),
      ),
    );
  }
}
