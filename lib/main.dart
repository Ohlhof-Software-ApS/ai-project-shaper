import 'package:ai_project_shaper/ai_output/202509301558/project_dashboard_page.dart';
import 'package:ai_project_shaper/project_planning/code_assistant_page.dart';
import 'package:ai_project_shaper/project_planning/project_planning_page.dart' as old_approach;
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
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
      // home: const ProjectPlanningPage(),
      home: AiCodeAssistantPage(),
    );
  }
}

class NavigationPage extends StatefulWidget {
  const NavigationPage({
    super.key,
  });

  @override
  State<NavigationPage> createState() => _NavigationPageState();
}

class _NavigationPageState extends State<NavigationPage> {
  int currentIndex = 0;
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: currentIndex == 0 ? ProjectPlanningPage() : AiCodeAssistantPage(),
      bottomNavigationBar: BottomBar(
        callBack: (int newIndex) {
          setState(() {
            currentIndex = newIndex;
          });
        },
      ),
    );
  }
}

class BottomBar extends StatefulWidget {
  final void Function(int newIndex) callBack;
  const BottomBar({
    super.key,
    required this.callBack,
  });

  @override
  State<BottomBar> createState() => _BottomBarState();
}

class _BottomBarState extends State<BottomBar> {
  int currentIndex = 0;
  @override
  Widget build(BuildContext context) {
    return BottomNavigationBar(
      currentIndex: currentIndex,
      onTap: (value) {
        setState(() {
          currentIndex = value;
        });
        widget.callBack(currentIndex);
      },
      selectedItemColor: Colors.teal,
      unselectedItemColor: Colors.white,
      selectedFontSize: 16,
      backgroundColor: Colors.grey[900],
      items: [
        BottomNavigationBarItem(
            // backgroundColor: Colors.red,
            icon: Icon(
              Icons.edit_document,
            ),
            label: 'planning'),
        BottomNavigationBarItem(
            // backgroundColor: Colors.yellow,

            icon: Icon(
              Icons.code_rounded,
            ),
            label: 'coding'),
      ],
    );
  }
}
