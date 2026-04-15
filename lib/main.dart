//PLAN Create a plan to a bunch of convenience and quality of life changes: 1) Next to the Add Image add quick add latest (time wise) screenshot from the dedicated screenshot folder. The button or interaction element should show a preview of what the current latest screenshot ist and should constantly listen to new screenshots being added to the directory to display the latest. When adding an image from the screenshot folder it should be moved to a subfolder of the screenshot folder named old_{current_month_3_letters_code}. When the image is removed from the current call and is not successfully used on a call (clicking project discussion or general Assistant clears the list, but this explicitly refers only on what happes on click the X or clear all) it must be moved back to the screenshot folder (making it potentially again the latest). This is expected to automatically lead to situations where adding the latest screenshot via the new button/interactive element automatically the second latest screenshots gets the now latest and rapid clicking can quickly add the last x Screenshots. Also this should lead to the screenshot folder being clean up automatically. If either goal is not implicitly met with the desired update, make it happen. If anything around this could compromise the user experience add around to make this update a true quality of life addition. 2) Enlarge mode for selected images in general. Currently the list of images only shows a small preview, which is often fine, but can be hard to tell screenshots showing a white page with different text apart. The enlarge function should show seemless animated enlarging like a kind of modal where each image is shown very large the text can be added underneath and the next image can be horizontally scrolled through. Also images can be individually removed here. Closing the enlarge must lead to the text in the main view page to update. Ideally they share the same state management single source of truth. 3) The overlay allowing to view and edit the current acceptance criteria should only show as long as the corresponding orchestrated flow is running. Once it finished the overlay should be gone as well. 4) The current view conversation feature (small icon) is too small. Change it from small icon to text 'view conversation'.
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
