//PLAN Update the 'Grant access to project' checkbox for the 'Ask Generic Assistant' Button (and underlying functionality), by instead replacing it with a file picker button (which must be configured to pick a single folder) which upon finishing the modal folder picking, stores the file path to the folder in a runtime variable and updates the label next to it showing the new relative folder (name). When clicking 'Ask Generic Assistant' it then takes the whole content (including all subfolders) from the picked folder under the same rules (allowed file extensions from config) as it does in the current state with the core project folder. All the folder selection does change is the path from where the snapshot is taken instead of taking it just from the core folder. Give the label showing the current path a small x to remove the pick. When the pick is removed (and in it's initial state logically) it shows the core project folder from the config it naturally uses now when 'grant access to project' is selected. When the project config get's edited this new label must update as well, when there's no current folder selected otherwise the pick is still valid. Also add a checkbox 'override core project folder name' (label may be shorter to fit the ui) above the plan from prompt/comments buttons, which upon checked tells the whole orchestration workflow to use the picked folder path instead of the one from the config instead, but only if checked (default is false). The picked folder (and override box) must reset upon changing project. Context for better understanding: Concrete use case for this change is having e.g. a local package inside the project root on the same level as the core project folder and questions are about that or update plans are about that local package instead (to not mixup any defined themes, state managements, patterns, domain languages etc.) or when a project has many modules and AI should not take in unnecessary scope to update files when half of it is simply irrelevant to the current planned update. MINIMUM Acceptance criteria: 1) must use existing file picker feature 2) all existing logic regarding configurations of said file picker must still work the same way 3) unless 'override project core folder' is checked (defaulting to false) the plan from prompt and from comment as well as all orchestrated calls use the same method of attaching the full project snapshot as they do now (everything from core folder) 4) When override project core folder is checked, the whole plan orchestration flow uses the picked folder INSTEAD of going for the lib folder (this includes passing the updated folder to the data source so it get's used as the variable to put into the instructions)
import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/code_assistant_page.dart';
import 'package:flutter/material.dart';

void main() {
  final keyIsUnknown = kOpenAiApiKey.contains(kUnknown);
  print('open ai key is know: ${!keyIsUnknown}');
  final geminiKeyIsUnknown = kGeminiApiKey.contains(kUnknown);
  print('gemini key is know: ${!geminiKeyIsUnknown}');
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AI Project Shaper',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
      home: const AiCodeAssistantPage(),
    );
  }
}
