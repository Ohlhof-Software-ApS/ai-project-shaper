//PLAN I want to ehance the conversation feature, by adding a load conversation feature. load conversation is a new kind of file picker 'conversationPicker'. I works similar as the file picker system we habe in the app already (accpetance critereia: but is technically 100% independent, is must be a new component) but only shows the conversations from the meta files folder. Selecting a conversation closes the modal like clicking the 'respond' button for a Generic Assistant job result for that conversation. The new selecing page should be fullscreen modal and show some preview information about the conversation so it's easier to get what the conversation is about. Also should show a conversation named label (if given else 'unnamed conversation', see below feature update). The picker page also needs a prominent search field which searches all conversation (all fields of the json) like a sophisticated search in e.g. a code editor. Besides the load converation feature we also change the way the already existing 'ConversationsSelector' widget works. Right now it shows just which conversations are selected and how many answers and prompts are in this conversation. Both turned out to be useless in practice. Number of prompts and answers are removed and from now on only one conversation may be selected. Must Acceptance criteria: selected conversation is no longer a list, only one may be selected. The new widget in the code assistant page serves primarly as an indicator to show a conversation is currently selected and shows the name, next to an edit icon to edit the conversation name label showing a dialog to rename it (must be added to the saved file for persistance, also for picking a conversation later on, see above). next to the edit label button, we have a view conversation, which opens the conversation as modal fullscreen showing the conversation in chronological order (top oldest, bottom newest) including all meta information present in the json like prompt vs answer (visualize like a chat does with left/right and different colors, but designed for very long answers in markdown format) or which ai answered ("label") (the id is irrelevant for the user). The view conversation modal page should also feature a text field + the following, same options to interact as are present on the code assistant for conversation interactions: pick scope foler, use Google Search (if available), project discussion, general assistant, Add Images (plus Context image overview). When the user contributes to the conversation in the modal page it stays open and just creates the job (adds it to the job list normally like from the code assistant page) but the modal page listens to the job's result change and updates once it finishes with some smooth animations and 'new answer added' floating feedback indication vanishing after a few (do not build a simple snackbar, create a unique animation inspired by how video games do this) to add the newest result (answer) to the view at the bottom. Must Acceptance Criteria: The modal page must listen to the job's result and update once done with unique animations.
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
