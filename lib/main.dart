import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/code_assistant_page.dart';
import 'package:flutter/material.dart';

//PLAN Create artwork pipeline feature. The feature takes in a vague (or concrete) direction prompt like 'Artworks for a fantasy medival warcraft/dark souls whatever insprired card game rts hybrid' + information from two dropdown like buttons 'number of images per scene/characters' (default 3, options 1,2,3,4,5) and number of scenes/characters (default 20, selection options from 1 to 100, single steps). Additionally we need to rework the Artwork context selection and ditch everything there and create two new presets, one being called HD cell-shaded somber fantasy, which should have information about making artworks look like hand painted but also draw inspiration from Zelda Breath of the Wild and Hollow Knight in Terms of look and feel. The other is just default no specific style. But unlike now the art style is not added to the prompt input, instead it is passed to a new function of the AiDataSource (OpenAIDataSource will receive am implementation, Black Forest not) which is called createBfArtworkPrompt. This function should be build like the other OpenAI call implementations (in terms of using a Payload and result class, as well as job type). Like ReviewImplementationRequestPayload does with acceptanceCriteria this one will take the artwork preset into the instructions and the prompt as the user input. The instruction should be a) to imagine a character and/or scene based on the input and add more random creativity the more vague the input is and give the artwork a name (output in a result property) and b) to create an artwork prompt specifically for using it with the Black Forest AI so it produces outputs like the example below. The artwork prompt result will then be taken to the create image job we have right now and start n jobs right away where x is the selected number of images per scene/character. Then it will repeat this process m times where m is the selected total number of scenes. Like with the Plan implementation and n loop nested job this type of job needs to be nested as well and all the output images need to be named as the name property from the corresponding api call says plus using the reverse datetime as suffix.
/*EXAMPLE RESULT:HD cel-shaded × hand-painted somber fantasy. Agile courier in light mail and cloak, coin satchel slung across chest, one hand gripping a sealed coin chest, mid-stride running pose. Steel, leather and muted gold tones, faint green glimmer from coin seams suggesting protection magic. Character-first portrait, bright key + soft fill, warm rim; lifted midtones, crisp speculars. Background muted and desaturated with shallow DOF and light mist, clear negative space, crisp silhouette, painterly brushes, no border. */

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
      // home: const ProjectPlanningPage(),
      home: AiCodeAssistantPage(),
    );
  }
}
