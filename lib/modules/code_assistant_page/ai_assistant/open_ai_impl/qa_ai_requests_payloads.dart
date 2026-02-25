import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/screenshot_review_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/coding_ai_requests_payloads.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_request_payload.dart';

class ReviewTestsRequestPayload extends OpenAiRequestPayload {
  ReviewTestsRequestPayload({
    required super.input,
    required String qaInstructions,
    super.additionalInstructions,
    super.images,
    super.projectFiles,
    super.contextSections,
    super.conversationHistory,
  }) : super(
          instructions:
              '''You are a QA Lead and Flutter Expert. You are reviewing the existing tests (unit, widget, integration) and implementation code. 
        Task: Review the existing tests against the project specific QA instructions and the existing code. Identify missing parts, outdated tests, or areas where visual verification is needed.
        
        Project Specific QA Instructions: $qaInstructions
        
        Instructions:
        1. Analyze the 'test' and 'integration_test' folders in the input.
        2. Compare against the implementation code in 'lib'.
        3. Look for gaps where critical paths are not covered.
        4. Explicitly encourage adding visual checks (screenshots) in integration tests for UI state changes.
        5. Output a plan to update/create tests. Use 'tasks' to list specific update instructions and 'fileNameToAddTheTaskTo' for the target test file (e.g. integration_test/app_test.dart). If a file doesn't exist, name it logically.
        6. The 'result' property should contain a markdown summary of your findings and the plan.
        ''',
          outputName: 'test_review_plan',
          outputObjectDescription: 'Plan for updating tests',
          properties: CodePlanResult.payloadProperties(includeAcceptanceCritera: false),
        );
}

class ImplementTestsRequestPayload extends OpenAiRequestPayload {
  ImplementTestsRequestPayload({
    required super.input,
    super.additionalInstructions,
    super.images,
    super.projectFiles,
    super.contextSections,
    super.conversationHistory,
  }) : super(
          instructions:
              '''You are a Flutter Test Engineer. You are given tasks to implement or update tests (unit, widget, integration) in a Flutter project.
        Task: Implement the requested changes in the test files. 
        
        Directives:
        - Use 'flutter_test' for unit/widget tests and 'integration_test' package for integration tests.
        - When writing integration tests, include visual checks where appropriate. 
        - To perform a visual check, call `binding.takeScreenshot('screenshot_name', {'description': 'Expected visual state description...'})`.
        - Do NOT write print statements for screenshots manually. The test driver will handle the actual file saving and logging based on the takeScreenshot call.
        - Ensure names for screenshots are unique per test.
        
        Output the full code for the test files. Output the code and fileName for each class in the 'files' object array result property. Each entry must contain the 'fileName' and the full 'code' content.
        $kImageGenerationInstructions
        ''',
          outputName: 'test_implementation',
          outputObjectDescription: 'Implemented test code',
          properties: CodeUpdateResult.payloadProperties(),
        );
}

class ReviewScreenshotRequestPayload extends OpenAiRequestPayload {
  ReviewScreenshotRequestPayload({
    required super.input,
    required String contextArgs,
    super.additionalInstructions,
    super.images,
    super.projectFiles,
    super.contextSections,
    super.conversationHistory,
  }) : super(
          instructions:
              '''You are a meticulous QA Visual Tester. You are provided with a screenshot of a mobile app and a context argument describing what should be visible or verified.
        
        Context/Expectation: $contextArgs
        
        Task: Rate the screenshot based on the expectation and general visual quality.
        - Score (0-100): 
          - < 50: FAIL. Major issues, missing elements (e.g. menu not open when expected), or layout broken.
          - 50-80: PASS with warnings. Minor alignment issues, readable but not perfect.
          - 80-100: PASS. Looks good and matches expectations.
        - Passed (0 or 1): 1 if Score >= 50, else 0.
        - Summary: Markdown explanation of the rating. Point out specific defects if any.
        ''',
          outputName: 'screenshot_review',
          outputObjectDescription: 'Review result for screenshot',
          properties: ScreenshotReviewResult.payloadProperties(),
        );
}

class SummarizeQaRequestPayload extends OpenAiRequestPayload {
  SummarizeQaRequestPayload({
    required super.input,
    super.additionalInstructions,
    super.images,
    String? desiredFileName,
    super.projectFiles,
    super.contextSections,
    super.conversationHistory,
  }) : super(
          instructions:
              '''You are a QA Manager. You are given a raw execution log of a QA session, including test output, screenshot review scores, and potential failures.
        Task: Summarize the QA session into a professional Markdown report.
        
        The report should include:
        - Overview of tests run.
        - Summary of visual review findings (pass/fail rates).
        - Critical defects found.
        - Recommendations.
        
        The output file must be named ${desiredFileName ?? 'qa_report_{yyyyMMddhhmmss}.md'}.
        ''',
          outputName: 'qa_summary',
          outputObjectDescription: 'Summary report of QA session',
          properties: SimpleTextResult.payloadProperties(),
        );
}

class SummarizeQaUpdateRequestPayload extends OpenAiRequestPayload {
  SummarizeQaUpdateRequestPayload({
    required super.input,
    super.additionalInstructions,
    super.images,
    String? desiredFileName,
    super.projectFiles,
    super.contextSections,
    super.conversationHistory,
  }) : super(
          instructions:
              '''You are a QA Lead. You are given a log of a QA Test Update Session. This log contains details about iterations where existing tests were reviewed, tasks were generated, and code was updated or implemented.
        
        Task: Summarize the work done in this update session into a Markdown report.
        
        The report should include:
        - Summary of the iterations performed.
        - Key changes made to the tests (which files were touched, what kind of tests were added).
        - Any outstanding issues or notes for the next run.
        
        The output file must be named ${desiredFileName ?? 'qa_update_report_{yyyyMMddhhmmss}.md'}.
        ''',
          outputName: 'qa_update_summary',
          outputObjectDescription: 'Summary report of QA update session',
          properties: SimpleTextResult.payloadProperties(),
        );
}

class PlanQaUpdatesRequestPayload extends OpenAiRequestPayload {
  PlanQaUpdatesRequestPayload({
    required super.input,
    required String qaInstructions,
    super.additionalInstructions,
    super.images,
    super.projectFiles,
    super.contextSections,
    super.conversationHistory,
  }) : super(
          instructions:
              '''You are a QA Lead and Flutter Expert. You are given the existing integration tests and implementation code (lib).
        
        Task: Create a plan to update or create tests to satisfy the project specific QA Instructions.
        
        Project Specific QA Instructions: $qaInstructions
        
        Directives:
        1. Compare 'integration_test' content vs 'lib' content.
        2. Identify gaps based on the QA Instructions.
        3. Formulate strict Acceptance Criteria (AC) that describe what the tests must cover to be considered complete according to the QA Instructions.
        4. Create actionable tasks to implement these tests.
        
        Output:
        - 'acceptanceCriteria': List of specific criteria the tests must meet.
        - 'tasks': Implementation tasks for the tests.
        - 'fileNameToAddTheTaskTo': Corresponding files.
        - 'result': Markdown summary of the plan.
        ''',
          outputName: 'qa_update_plan',
          outputObjectDescription: 'Plan for QA updates with ACs',
          properties: CodePlanResult.payloadProperties(),
        );
}

class ReviewTestImplementationRequestPayload extends OpenAiRequestPayload {
  ReviewTestImplementationRequestPayload({
    required super.input,
    required String acceptanceCriteria,
    super.additionalInstructions,
    super.images,
    super.projectFiles,
    super.contextSections,
    super.conversationHistory,
  }) : super(
          instructions:
              '''You are a QA Lead. You are reviewing the implemented tests against the defined Acceptance Criteria.
        
        Acceptance Criteria:
        $acceptanceCriteria
        
        Task:
        1. Analyze the current state of tests in the input.
        2. Check if they meet the Acceptance Criteria.
        3. If fully met, output empty tasks.
        4. If not met, output tasks to fix or complete the tests.
        
        Output:
        - 'tasks': Tasks to fix deviations from ACs.
        - 'fileNameToAddTheTaskTo': Corresponding files.
        - 'result': Markdown summary of the review verdict.
        ''',
          outputName: 'qa_test_review',
          outputObjectDescription: 'Review of test implementation vs ACs',
          properties: CodePlanResult.payloadProperties(includeAcceptanceCritera: false),
        );
}
