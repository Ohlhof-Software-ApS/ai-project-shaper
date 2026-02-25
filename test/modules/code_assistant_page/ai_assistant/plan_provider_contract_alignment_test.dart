import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_payloads.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/coding_ai_requests_payloads.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Cross-provider plan/review contract alignment', () {
    test('plan schemas include required core fields and commit_message', () {
      final openAiPlan = CreateImplementationPlanRequestPayload(input: 'plan');
      final openAiPlanJson = openAiPlan.toJson();
      final openAiRequired = (openAiPlanJson['text']['format']['schema']['required'] as List)
          .map((e) => e.toString())
          .toSet();

      expect(openAiRequired.contains('result'), isTrue);
      expect(openAiRequired.contains('tasks'), isTrue);
      expect(openAiRequired.contains('fileNameToAddTheTaskTo'), isTrue);
      expect(openAiRequired.contains('acceptanceCriteria'), isTrue);
      expect(openAiRequired.contains('commit_message'), isTrue);

      final (gemInstr, gemProps) = GeminiPayloads.createImplementationPlan('');
      final gemPlan = GeminiRequestPayload(
        instructions: gemInstr,
        inputText: 'plan',
        properties: gemProps,
      );
      final gemPlanJson = gemPlan.toJson();
      final gemRequired = (gemPlanJson['generationConfig']['responseJsonSchema']['required'] as List)
          .map((e) => e.toString())
          .toSet();

      expect(gemRequired.contains('result'), isTrue);
      expect(gemRequired.contains('tasks'), isTrue);
      expect(gemRequired.contains('fileNameToAddTheTaskTo'), isTrue);
      expect(gemRequired.contains('acceptanceCriteria'), isTrue);
      expect(gemRequired.contains('commit_message'), isTrue);
    });

    test('review schemas keep aligned task/file semantics and commit_message', () {
      final openAiReview = ReviewImplementationRequestPayload(
        input: 'review',
        acceptanceCriteria: 'AC',
      );
      final openAiReviewJson = openAiReview.toJson();
      final openAiRequired = (openAiReviewJson['text']['format']['schema']['required'] as List)
          .map((e) => e.toString())
          .toSet();

      expect(openAiRequired.contains('result'), isTrue);
      expect(openAiRequired.contains('tasks'), isTrue);
      expect(openAiRequired.contains('fileNameToAddTheTaskTo'), isTrue);
      expect(openAiRequired.contains('commit_message'), isTrue);
      expect(openAiRequired.contains('acceptanceCriteria'), isFalse);

      final (gemInstr, gemProps) = GeminiPayloads.reviewImplementation('', 'AC');
      final gemReview = GeminiRequestPayload(
        instructions: gemInstr,
        inputText: 'review',
        properties: gemProps,
      );
      final gemReviewJson = gemReview.toJson();
      final gemRequired = (gemReviewJson['generationConfig']['responseJsonSchema']['required'] as List)
          .map((e) => e.toString())
          .toSet();

      expect(gemRequired.contains('result'), isTrue);
      expect(gemRequired.contains('tasks'), isTrue);
      expect(gemRequired.contains('fileNameToAddTheTaskTo'), isTrue);
      expect(gemRequired.contains('commit_message'), isTrue);
      expect(gemRequired.contains('acceptanceCriteria'), isFalse);
    });

    test('both providers explicitly enforce strict index alignment language', () {
      final openAiPlan = CreateImplementationPlanRequestPayload(input: 'plan');
      final openAiReview = ReviewImplementationRequestPayload(input: 'review', acceptanceCriteria: 'AC');

      final (gemPlanInstr, _) = GeminiPayloads.createImplementationPlan('');
      final (gemReviewInstr, _) = GeminiPayloads.reviewImplementation('', 'AC');

      expect(openAiPlan.instructions.contains('index-aligned'), isTrue);
      expect(openAiPlan.instructions.contains('same length'), isTrue);

      expect(openAiReview.instructions.contains('index-aligned'), isTrue);
      expect(openAiReview.instructions.contains('identical length'), isTrue);

      expect(gemPlanInstr.contains('index-aligned'), isTrue);
      expect(gemPlanInstr.contains('same length'), isTrue);

      expect(gemReviewInstr.contains('index-aligned'), isTrue);
      expect(gemReviewInstr.contains('identical length'), isTrue);
    });
  });
}
