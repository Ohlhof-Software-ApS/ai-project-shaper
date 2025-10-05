import 'package:ai_project_shaper/modules/code_assistant_page/code_assistant_page.dart';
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
