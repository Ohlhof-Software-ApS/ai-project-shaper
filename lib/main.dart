//PLAN Introduce a whole new orchestracted workflow for AI calls (must work independently from the current plan implementation both logic and code wise) which receives a selected list of code files (via file picker, just like plan implementation kicks it's plan off) and then calls a new function from the preferred AI data source (must work for both Gemini and OpenAI) called 'planTestImplementation' or similar, whose payload works in similar fashion like CreateImplementationPlanRequestPayload, but here the instruction tasks the AI to review to the selected code files + all existing tests and formulate a plan and //TODO tasks, acceptance criteria to implement/update the tests to (after functionality was added/changed) . (requires adding multiple test parameter to the .ai_shaper.json /project_config.dart so we can pick the right directories like for Flutter we have e.g. test and integration_test and we also ne config parameters to give some free text addition testing strategy notes specific to the project where things like used web testing framework or specific aspects to focus on for the AI instruction to include, like we have for general project instruction for other calls)

//PLAN Introduce an TDD mode for the Plan implementation flow which, if toggled includes a new orchestrated loop before the currently existing implementation flow to write / update tests in the project aimed to have existing tests

//PLAN Introduce a QA orchestrated flow. At the beginning this flow is just available for Flutter projects and skipped on all other (e.g. web) (we can check if .dart is the allowed file extension and lib is the core folder in the project_config.dart / .ai_shaper.json). The first step of this flow is to run the current existing tests and see if a) all still compile and b) still pass as sort of status quo check.

//PLAN the .ai_shaper.json file (and thus the project_config.dart) receives a some new properties to called generalProjectAcceptanceCriteria. This field allows to formulate and create meta and general acceptance criteria to be added to the list of acceptance criteria used in the current plan implementation loop flow in the review job. When joining/merging freshCriteria and the generalProjectAcceptanceCriteria

//PLAN add a new QualityAssurance QA end to end orchestrated flow which starts by running a code review AI call on both the lib(implementation) and test/integration_test(all the tests) files (the feature is only available for Flutter projects, can be checked by reading main folder and accepted file extenstions from the config. So we know how the test folders are called and where they are and how different test work and look like etc. we can be very concretely tailored to Flutter right now), but uses persistantly defined qa instructions from the config file (means .ai_shaper.json and project_config.dart needs a new String List property). The general AI instruction (which uses the mentioned project specific instructions as appending parameter like e.g. the instructions for the review implementation calls do with $acceptanceCriteria) task the ai to review the existing tests (all) against the project specific review instructions considering the existing code (the existing code is generally expected to be intended the way it is). This is expected to reveal missing parts or outdated parts in the existing tests (can of course also be all good, but as the code changes tests become outdated quite fast). Just like the plan implementation flow, this ai call result must contain file names and tasks to update the tests which then get applied to the files by this programm and then we run another AI data source function continueTestImplementation (which works much like continueCode in terms of reading in all the files both code and tests, but is tasked to only update things in the test folders and is implemented separately to be able to maintain both independently) to have all the found missing parts added/updated to the test files and then reviews again if it now makes sense from the test perspective and adds more tasks, followed by more reviews until the tests actually meet the defined instructions. Once the tests are considered matching the instructions
//
// The review is expected to reveal discrepancies in the matching of code vs available tests based on the acceptance criteria (as that's the intention of running it). The discrepancies can go either way, if the AI notices the implementations violate the qa AC (like qa ) Just like the plan implementation orchestration flow, this flow is tasked to create a similar plan to update the tests.

//
//Checks the tests + code so see if the tests actually still match the acceptance criteria from the config and adapts the tests to again meet the requirements (like it finds some new fields added in the last plan implementation flow and adds them to the integration test). Must report all anomalies both visually and bug/code error wise as a list of defects and pass them in a single line //PLAN comment in the main file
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
