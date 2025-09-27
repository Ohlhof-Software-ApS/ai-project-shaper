import 'package:ai_project_shaper/project_planning/project_planning_page.dart';
import 'package:flutter/material.dart';

const kUnknown = 'unknown';
const kOpenAiApiKey = String.fromEnvironment('OPEN_AI_KEY', defaultValue: kUnknown);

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
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      home: const ProjectPlanningPage(),
    );
  }
}
