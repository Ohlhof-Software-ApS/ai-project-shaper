//PLAN Implement Google Search Capabilities for Gemini Data Source usages (update the declarations in abstract AiDataSource, but make others not respond to the parameter yet). Implement it end to end. Add a checkbox (default false) next to the grant access to project Toggle. To start with the Ask Generic Assistant button and the functionality behind it, is the only ai usage that makes use of the new 'use Google' toggle. Attached to this you'll find two screenshot from the up to date Gemini API documentation, refert to what you see in the screenshots, as well what is already implemented here in the project (Endpoint, payload and response json handling in the project are proven correct). DO NOT CHANGE the used Gemini model, that is correct as it is (ignore that part of the screenshot and take the model parameter that is already implemented here). The Ask Generic Assistant flow must include the grounding chunks in the answer.md from the simple text result with clickable links (to open in default browser) listed at the bottom of the markdown in a very simple list with clickable links and descriptive names of the websites. Adding the Google Search capacity has influence of the json parsing in the data source, as well creating the simple text result from the json.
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
