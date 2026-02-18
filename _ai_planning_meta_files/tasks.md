Create a new integration test file. Import `package:integration_test/integration_test.dart`, `package:flutter_test/flutter_test.dart`, `package:ai_project_shaper/main.dart` as app, and `helper/visual_check.dart`.

Define a `main` group with a test widget 'full app flow generic assistant'.
Inside the test:
1. Initialize `IntegrationTestWidgetsFlutterBinding.ensureInitialized()`.
2. Create an instance of `VisualCheck`.
3. Call `app.main()` and `await tester.pumpAndSettle()`.
4. Find the `TextField` (descendant of `GrowingMultilineField`) and enter the text: 'Explain how AI works in detail for a general (non ai) software engineer audience'.
5. `pump()` to reflect changes.
6. Call `visualCheck.capture('01_text_input', reviewInstruction: 'Verify the main text field contains the text "Explain how AI works..." and the layout is correct.')`.
7. Use `await Future.delayed(const Duration(seconds: 5))` to wait 5 seconds as requested, followed by `await tester.pump()`.
8. Find the button with text 'Ask Generic Assistant' and tap it.
9. Use `await Future.delayed(const Duration(milliseconds: 300))` to wait 300ms, followed by `await tester.pump()`.
10. Call `visualCheck.capture('02_job_started', reviewInstruction: 'Verify a new job tile has appeared in the list. It should display a "Working..." status and an animation (dog on laptop).')`.
11. Implement a polling loop to wait for the job to finish: check repeatedly for a `JobTile` (or ListTile) that contains the prompt text AND an `Icon(Icons.check_circle)`. Pump frames inside the loop. Set a reasonable timeout (e.g., 60-120 seconds) to fail if it takes too long.
12. Once the success icon is found, `await tester.pumpAndSettle()`.
13. Call `visualCheck.capture('03_job_finished', reviewInstruction: 'Verify the job tile now displays a success state (green checkmark) and the loading animation is gone.')`.
14. Tap the finished job tile.
15. `await tester.pumpAndSettle()` to wait for the navigation to `JobResultViewer`.
16. Call `visualCheck.capture('04_result_viewer', reviewInstruction: 'Verify the result viewer has opened and displays markdown content that answers the question about AI works.')`.