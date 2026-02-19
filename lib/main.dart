//PLAN Update the overall git capabilities by introducing squashing of commits. All orchestrated flows (plan implementation, Run Update Tests and Run Tests) should squash commits around the merge into dev. That also implies run update tests and run test need to add merging into dev when they're done, as well as implementing making sure they are currently on the dev branch before even creating the current temporary qa branch. Plan implementation does it currently right, so both qa flows need to adapt to how plan implementation handles git branching on that matter. That also refers to deleting the temporary qa branch after merging into back into dev. Goals are A) advance and adapt the git handling qa flows to the slightly more advanced and proven way plan implementation already does it. B) All 3 flows squash the commits into on so after the merge there is just the 'merge' commit to see what changed in total when running a flow but not necessariliy all the steps in between that got reviewed.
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
