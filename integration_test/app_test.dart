import 'package:ai_project_shaper/main.dart' as app;
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/growing_multiline_field.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/job_result_viewer.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/job_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'helper/visual_check.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('full app flow generic assistant', (WidgetTester tester) async {
    final visualCheck = VisualCheck(binding);

    // 3. Call app.main() and wait for settlement
    app.main();
    await tester.pumpAndSettle();

    // 4. Find the TextField (descendant of GrowingMultilineField) and enter text
    final inputFinder = find.byType(TextField).descendantOf(find.byType(GrowingMultilineField));
    
    expect(inputFinder, findsOneWidget, reason: 'Main text input field not found');
    const promptText = 'Explain how AI works in detail for a general (non ai) software engineer audience';
    await tester.enterText(inputFinder, promptText);
    await tester.pump();

    // 6. Call visualCheck.capture('01_text_input')
    await visualCheck.capture('01_text_input',
        reviewInstruction:
            'Verify the main text field contains the text "Explain how AI works..." and the layout is correct.');

    // 7. Wait 5 seconds as requested
    await Future.delayed(const Duration(seconds: 5));
    await tester.pump();

    // 8. Find button with text 'Ask Generic Assistant' and tap it
    final buttonFinder = find.widgetWithText(ElevatedButton, 'Ask Generic Assistant');
    expect(buttonFinder, findsOneWidget, reason: 'Ask Generic Assistant button not found');
    
    await tester.tap(buttonFinder);
    
    // 9. Wait 300ms and pump
    await Future.delayed(const Duration(milliseconds: 300));
    await tester.pump();

    // 10. Call visualCheck.capture('02_job_started')
    await visualCheck.capture('02_job_started',
        reviewInstruction:
            'Verify a new job tile has appeared in the list. It should display a "Working..." status and an animation (dog on laptop).');

    // 11. Implement a polling loop to wait for the job to finish
    const int pollingIntervalMs = 1000;
    const int timeoutSeconds = 120;
    final int maxSteps = (timeoutSeconds * 1000) ~/ pollingIntervalMs;
    bool foundSuccess = false;

    for (int i = 0; i < maxSteps; i++) {
      await tester.pump(const Duration(milliseconds: pollingIntervalMs));
      
      // Check for a JobTile that has the Success Icon
      final jobTileFinder = find.byType(JobTile);
      final successIconFinder = find.byIcon(Icons.check_circle).descendantOf(jobTileFinder);
      
      if (successIconFinder.evaluate().isNotEmpty) {
        foundSuccess = true;
        break;
      }
    }

    if (!foundSuccess) {
      fail('Job did not finish within $timeoutSeconds seconds. Success icon not found.');
    }

    // 12. Once success icon is found, await tester.pumpAndSettle()
    await tester.pumpAndSettle();

    // 13. Call visualCheck.capture('03_job_finished')
    await visualCheck.capture('03_job_finished',
        reviewInstruction:
            'Verify the job tile now displays a success state (green checkmark) and the loading animation is gone.');

    // 14. Tap the finished job tile (assuming first/newest)
    final finishedJobTileFinder = find.byType(JobTile).first;
    await tester.tap(finishedJobTileFinder);

    // 15. await tester.pumpAndSettle() to wait for navigation
    await tester.pumpAndSettle();

    // 16. Call visualCheck.capture('04_result_viewer')
    expect(find.byType(JobResultViewer), findsOneWidget, reason: 'JobResultViewer did not open');
    await visualCheck.capture('04_result_viewer',
        reviewInstruction:
            'Verify the result viewer has opened and displays markdown content that answers the question about AI works.');
  });
}
