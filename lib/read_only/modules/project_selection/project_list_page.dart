import 'package:ai_project_shaper/modules/new_project_modal/ui/widgets/new_project_button.dart';
import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/main.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart';
import 'package:ai_project_shaper/random_widgets/project_modal_button/project_info.dart';
import 'package:flutter/material.dart';

import 'project_list_view.dart';
import '../../modules/code_assistant_page/ai_assistant/ai_source_factory.dart';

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
        actions: [
          NewProjectButton(
              aiDataSource: AiSourceFactory.preferred(),
              projectsFolderPath: kAiProjectsFolderPath),
          SizedBox(
            width: 10,
          )
        ],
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
