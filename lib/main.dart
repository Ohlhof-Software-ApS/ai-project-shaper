import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/code_assistant_page.dart';
import 'package:flutter/material.dart';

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
//TODO (Optional but recommended inline in the same onPressed implementation) Build the batch summary markdown including: - Preset/style name; started timestamp; total items and total jobs; show the first 50 characters for each prompt and any per-item n. No separate file needed for this task as it resides in code_assistant_page.dart.
