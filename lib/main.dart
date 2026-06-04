import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/code_assistant_page.dart';
import 'package:ai_project_shaper/local_server/local_server.dart';
import 'package:flutter/material.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final keyIsUnknown = kOpenAiApiKey.contains(kUnknown);
  print('open ai key is know: ${!keyIsUnknown}');
  final geminiKeyIsUnknown = kGeminiApiKey.contains(kUnknown);
  print('gemini key is know: ${!geminiKeyIsUnknown}');
  await LocalServer.instance.start();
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
//TODO Move the attachment of AiCodeJobManager to GlobalJobStarter out of AiCodeAssistantPage and into main. Add `GlobalJobStarter.instance.attach(AiCodeJobManager.instance);` to the `main` function before `runApp()`. Furthermore, remove the `attach` call from `initState` and `detach` call from `dispose` inside `/Users/frankohlhof/Development/internal/ai_project_shaper/lib/modules/code_assistant_page/code_assistant_page.dart`.
