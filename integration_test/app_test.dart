import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:ai_project_shaper/main.dart' as app;
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/growing_multiline_field.dart';
import 'helper/visual_check.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final visualCheck = VisualCheck(binding);
  WidgetsFlutterBinding.ensureInitialized();

  testWidgets('QA Flow: Generic Assistant', (WidgetTester tester) async {
    // 1. Start App
    app.main();
    await tester.pumpAndSettle();

    // 2. Input Text
    // Find the TextField inside GrowingMultilineField
    final inputFieldFinder = find.descendant(
      of: find.byType(GrowingMultilineField),
      matching: find.byType(TextField),
    );

    // Ensure we found it
    expect(inputFieldFinder, findsOneWidget);

    await tester.enterText(inputFieldFinder, 'Explain how AI works in detail for a general (non ai) software engineer audience');
    await tester.pump();

    // 3. Visual Check 1
    await visualCheck.capture(
      '01_text_entered',
      reviewInstruction: 'Verify the text "Explain how AI works..." is correctly displayed in the main text input field.',
    );

    // 4. Wait
    await tester.pump(const Duration(seconds: 5));

    // 5. Trigger Action
    final buttonFinder = find.widgetWithText(ElevatedButton, 'Ask Generic Assistant');
    expect(buttonFinder, findsOneWidget);
    await tester.tap(buttonFinder);
    await tester.pump();

    // 6. Wait & Check Job Start
    await tester.pump(const Duration(milliseconds: 300));
    await visualCheck.capture(
      '02_job_started',
      reviewInstruction: 'Verify a new job tile appeared in the list. It should display a "Working..." state, potentially showing a dog working on a laptop animation/image.',
    );

    // 7. Wait for Completion
    // Poll until check circle appears
    final successIconFinder = find.byIcon(Icons.check_circle);

    // Give it up to 90 seconds
    final end = DateTime.now().add(const Duration(seconds: 90));
    bool isFinished = false;

    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(seconds: 1));
      if (successIconFinder.evaluate().isNotEmpty) {
        isFinished = true;
        break;
      }
    }

    expect(isFinished, isTrue, reason: 'Job did not finish successfully within timeout.');

    // 8. Visual Check 3
    await visualCheck.capture(
      '03_job_finished',
      reviewInstruction: 'Verify the job tile now indicates success (e.g., green checkmark) and is no longer in a loading state.',
    );

    // 9. View Results
    // Tap the finished job tile (the success icon is a good target or the list tile).
    // Assuming fresh start so the first one found is the correct one.
    await tester.tap(successIconFinder.first);
    await tester.pumpAndSettle();

    // 10. Visual Check 4
    await visualCheck.capture(
      '04_result_viewer',
      reviewInstruction: 'Verify the Result Viewer page is open and displays markdown text content that appears to answer the question about how AI works.',
    );
  });
}
//TODO Update the review instruction for the visual check '02_job_started'. Change the text to explicitly require checking for the 'dog working on a laptop image' animation (which corresponds to the 'working.gif' in the implementation) instead of 'potentially showing'. Ensure the instruction aligns strictly with the specific QA requirement: 'displays a dog working on a laptop image'.
