import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/code_assistant_page.dart';
import 'package:flutter/material.dart';

//PLAN update the git based flow by showing a non dismissable dialog in case the dev branch already exists and is ahead of the main/master (depending on project) saying 'warning dev is about to be deleted...' and offering to merge dev into main/master. This should make sure no progress is accidentally lost and the actual up to date state is taken before starting to code.
//PLAN 2 create a feature rich git tool, inspired by existing tools like 'Fork', which basically shows all branches (local + corresponding remotes), commit history, visualizes merges, shows changes/diffs for commits allows to create branches of another branch, allows to select individual commits/heads. The git page should be available as a fullscreen page via a button in the actions button list in the app bar of the AiCodeAssistantPage.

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
//TODO Create `lib/modules/git/ui/widgets/diff_view.dart`: A widget that takes a `GitCommit` (or diff data). Displays a list of changed files. Clicking a file shows the text diff in a scrollable area.
