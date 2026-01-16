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
//TODO Update `WorkflowOrchestrator.runAutoPlanCycle` to invoke `onVisualReview` with `reviewContext` and use the returned list if not null.
//TODO Update `GlobalJobStarter.runPlanWorkflowAuto` `onVisualReview` callback signature to `Future<List<ContextImage>?> Function(List<ContextImage>)?`.
//TODO Update `AiCodeAssistantPage` `_onVisualReviewRequest` to match the new signature and call `VisualReviewDialog.show` with arguments.
