import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/code_assistant_page.dart';
import 'package:flutter/material.dart';

//PLAN add a button for each plan, question, todo and 'all 3' comments which remove the chosen type of comments from all files

void main() {
  final keyIsUnknown = kOpenAiApiKey.contains(kUnknown);
  print('key is know: ${!keyIsUnknown}');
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
      // home: const ProjectPlanningPage(),
      home: AiCodeAssistantPage(),
    );
  }
}
//TODO Polish: ensure user feedback is clear. - File: lib/modules/code_assistant_page/code_assistant_page.dart - In the confirmation dialog text, mention: • Markers affected (TODO / QUESTION / PLAN) • File types included (.dart, .md, .yaml, .yml, .json) • Exclusions (e.g., build/, .git/, node_modules/, etc.) - In the SnackBar summary, include: files modified count and removed lines per marker. - Minor: guard re-entrancy by disabling the menu while a cleanup is in progress (local boolean state _cleanupBusy).
