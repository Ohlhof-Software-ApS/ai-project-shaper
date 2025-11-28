import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/code_assistant_page.dart';
import 'package:flutter/material.dart';

//PLAN I want to advance the plan implementation job (Jobtype.plan) as implemented on the button 'Plan implementation' on AiCodeAssistantPage and the job result viewer with auto-loop. First of all it needs a check box on the AiCodeAssistantPage labeled 'always auto-run' which is checked by default and when checked the auto-loop with 10 max iterations is executed automatically when the initial code plan result is done. Then currently the whole auto-run fails when a job in the chain fails. That can happen as sometimes the API call returns an 500ish error or the output does not match the desired json structure or something else entirely. Point is, when it fails it should a) retry up to 3 times before stopping. Sometimes the API is down or refuses to work due to insufficient fundings so waiting a little sometimes is enough and for those cases when tapping the re-run button the whole infinite loop must re-start from that point. Like assuming Implementation API call number 3 failed and we re-run it and it succeeds it must be followed by another review call and in case acceptance criteria of the original Plan (so we need that reference still there) are still not met the chain goes on like it normally would have if the one job did not fail.
//PLAN Then we introduce an optional config file assumed to be in the project root directory (re-use the existing variable) the config file is a json and every job reads the file before executing. The json (if present, if file not found continue without all extra properties are nullable / have a default) always contains a property 'additionalAiInstructions' which needs to be forwarded until it can get added to the constructor of the various Payload requests using their constructor's additionalInstructions property. Besides that the config json also may contain a list of allowedFileExtensions. These list (if not presented the logic behind is omitted and done like now) is used by the saveToDisk function of the persistableResult when a job finishes to make sure only files of this extensions are added to the project folder. This is important for every result that contains file names as property (plan and code results). .md files must be globally allowed in all projects no matter if it's on the list or not.
//PLAN Third major update is start utilizing git around the plan implementation loop. After selecting files and right before the first Plan job starts (after clicking on the Plan implementation button) the page should show a dialog asking for a branch name then utilize the git_client.dart file to execute the needed git commands to create, checkout and switch to the newly created branch for the currently selected project. CodeUpdateResult, CodeResult and CodePlanResult all have a so far unused commitMessage property. When a job finishes make sure (as a fail safe) we are still on the chosen branch then save all the files like we currently do, but then afterwards right before the job would be done now, we execute git commands to check in all modified files and use the commitMessage propery as the commit message. If the chosen branch is empty or the dialog clicked away (so it's null) do not change branch and stay on the current one.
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
