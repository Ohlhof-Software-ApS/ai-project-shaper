import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/code_assistant_page.dart';
import 'package:flutter/material.dart';

//PLAN add dropdown for general data source selection to choose between open ai and gemini. This should not affect explicit BlackForestAi data source usages. Set gemini as default.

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
//TODO In lib/modules/code_assistant_page/code_assistant_page.dart: Make the update flow honor selection. Replace the direct new GeminiDataSource(apiKey: kGeminiApiKey) in _updateCodeGenerator with AiSourceFactory.preferred() so the dropdown choice applies to this path as well.
//TODO Audit explicit BlackForest flows (createImage, finetune, etc.) to ensure they remain explicitly using BlackForestDatasourceImpl and are not switched to AiSourceFactory. No code changes if they already call BlackForestDatasourceImpl directly (they do).
//TODO Light refactor/utility: In AiSourceFactory add small helpers like String providerLabel(AiProvider p) for UI display (optional). Document behavior with comments near preferred() to clarify fallback logic and default Gemini behavior.
//TODO Manual test: Run app with both keys set and ensure default shows Gemini; switch to OpenAI and verify code actions route to OpenAI; remove one key and verify selection prevents unavailable provider; ensure image generation still goes through BlackForest and is unaffected.
