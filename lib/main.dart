import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/code_assistant_page.dart';
import 'package:flutter/material.dart';

//PLAN How to update the git flow and viewer. Remove the name branch dialog and just use the timestamp naming variant right away. The git tool page, wastes too much space for the branch colum. Visually highlight (former) branches and merges. When selecting a merge commit, show all files added to the target branch in that merge compared to the last commit originally branched from to show the total delta for all updated files. The file viewer is dark and the rest of the page bright that must be unified.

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
//TODO In `lib/modules/git/ui/widgets/diff_view.dart`, remove the hardcoded `Colors.black87` background and `Colors.white` text color. Instead, use `Theme.of(context).colorScheme.surfaceContainerLow` (or similar) for the container background and `Theme.of(context).textTheme.bodyMedium` (monospace) for the text to match the app's light/thematic style.
//TODO In `lib/modules/git/ui/widgets/diff_view.dart`, remove the hardcoded `Colors.black87` background and `Colors.white` text color. Instead, use `Theme.of(context).colorScheme.surfaceContainerLow` (or similar) for the container background and `Theme.of(context).textTheme.bodyMedium` (monospace) for the text to match the app's light/thematic style.
