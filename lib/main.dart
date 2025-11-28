import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/code_assistant_page.dart';
import 'package:flutter/material.dart';

//PLAN When a plan job chain finishes, we need add an extra summarizing job, which presents the changes in total the current multi loop iteration has produced. Therefore we need update the branch creation. Before creating the new branch, we nee to run a few git commands via the Process.run like e.g. # you are on 'main' and about to create the AI branch BASE_BRANCH=$(git rev-parse --abbrev-ref HEAD)     # e.g. "main" BASE_COMMIT=$(git rev-parse HEAD)                 # e.g. "abc1234..." git checkout -b ai/feature-xyz. Goal is to store base branch name and base commit hash alongside the newly created branch name before running the loop. Besides that, the name new branch dialog functionality must be changed to prefix all new branches with ai/ to group them and make sure the name is valid for git (so only lowercase letters, numbers and -). In case the name dialog is returned empty or null name it in reverse date yyyyMMddhhmmss. When the summary job is run at the end, it then compares the current head of the current branch (logically the one we created for the loop) against the stored commit and run all sorts of useful git comparisons like git log --oneline <baseCommit>..HEAD to summarize the commit messages, use git rev-list --count <baseCommit>..HEAD to say 'x commits since base' and ultimately create a diff list, so we have each changed file compared to the base commit we branched from with a command like e.g. git diff --name-status <baseCommit>..HEAD. And ultimately run a diff for each file changed and take the output of each and store it in a list so all the gathered git infos can be displayed in this new 'summary job result' which needs it's own class etc.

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
      home: const AiCodeAssistantPage(),
    );
  }
}
