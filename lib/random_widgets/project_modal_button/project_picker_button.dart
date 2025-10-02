import 'package:ai_project_shaper/constants.dart';
import 'package:flutter/material.dart';

//TODO implement project picker button in a modal view just like AiShowfeaturesButton2 does for features picking from the aiProjectsFolderpath
//TODO On project picked it should trigger the state update to set the selcted project
//TODO Create proper project model containing primarily the project folder name (usually lower case and _) and the project summary in markdown.
//TODO create extract project summary from summary.md file in selected project root.

final aiProjectsFolderpath = kAiProjectsFolderPath;

class ProjectPickerButton extends StatelessWidget {
  const ProjectPickerButton({
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton.filledTonal(
      onPressed: () {},
      icon: Icon(Icons.change_circle_outlined),
    );
  }
}
