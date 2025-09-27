import 'dart:convert';

import 'package:http/http.dart' as http;

abstract class AiDataSource {
  final String apiKey;
  final String aiUrl;

  AiDataSource({required this.aiUrl, required this.apiKey});

  Future<String> getInitialProjectDraft(String initialPrompt);
  Future<String> giveFeedback(String feedbackPrompt);
  Future<void> approveDocument();
}

class OpenAiDatasource extends AiDataSource {
  final String systemSettingsFeedback =
      '''Revise a project description. Be critical, honest but also encouraging and advising. Take the input from the user + the already existing project description and implement the feedback and rewrite it to be precise and understandable. Make sure it is complete in terms of what the user wants.''';
  final String systemSettingsRateInput =
      '''Revise a project description. Be critical, honest but also encouraging and advising. Give it a rating from 0 to 10, where 10 is a absolute perfect, rich project description that needs no further input and 0 being basically nothing. 5 is a solid project description which needs some tweaking and additional refinement but is okay.
      Formulate concrete questions and ask explictly for input that would give it a higher score in form of tasks to do.
      output in a json format with the properties (types): rating (double), rating_short_reasoning (string, max 3 sentences), questions_for_user (list of Strings), additional_tasks_for_user (list of strings), ''';
  final String systemSettingsWebSearchPreparation =
      '''You're a software project advisor and should prepare a research to help the user find ideas for their software project. Take the input and formulate 10 questions you propose to search the web for. the questions should a''';
  final String systemSettignsWebSearchExecution =
      '''You're a software project advisor, keep it neutral and professional, no sugar coating, be critical. Your task is to do a web research asking the input question. The general goal is to generate inspiration for the user's software project in terms of features. Output as a String of maximum 3 sentences naming the feature inspiration''';
  OpenAiDatasource({
    super.aiUrl = 'https://api.openai.com/v1/responses',
    required super.apiKey,
  });

  @override
  Future<void> approveDocument() async {
    // TODO: implement approveDocument
  }

  @override
  Future<String> getInitialProjectDraft(String initialPrompt) async {
    final ratingBody = jsonEncode({
      'model': 'gpt-5',
      'instructions': systemSettingsRateInput,
      'input': initialPrompt,
    });
    final ratingAndResoning = await _apiCall(jsonBody: ratingBody);
    print('ratingAndResoning: $ratingAndResoning');
    final webSearchBody = jsonEncode({
      'model': 'gpt-5',
      'input': initialPrompt,
      'tools': [
        {'type': 'web_search'}
      ],
      // Optional: only if you need tuning; omit otherwise.
      // 'web_search_options': { /* see docs for fields */ }
    });
    final webSearchResult = await _apiCall(
      jsonBody: webSearchBody,
    );

    print('webSearchResult: $webSearchResult');
    return '';
  }

  Future<String> _apiCall({required String jsonBody}) async {
    final httpClient = http.Client();
    var uri = Uri.parse(aiUrl);
    final result = await httpClient.post(
      uri,
      headers: {
        'Authorization': 'Bearer $apiKey',
        'Content-Type': 'application/json',
      },
      body: jsonBody,
    );
    return result.body;
  }

  @override
  Future<String> giveFeedback(String feedbackPrompt) async {
    // TODO: implement giveFeedback
    throw UnimplementedError();
  }
}


// curl "https://api.openai.com/v1/responses" \
//     -H "Content-Type: application/json" \
//     -H "Authorization: Bearer $OPENAI_API_KEY" \
//     -d '{
//         "model": "gpt-5",
//         "tools": [{"type": "web_search"}],
//         "input": "what was a positive news story from today?"
//     }'
// curl https://api.openai.com/v1/responses \
//   -H "Content-Type: application/json" \
//   -H "Authorization: Bearer $OPENAI_API_KEY" \
//   -d '{
//     "model": "gpt-4.1",
//     "input": "Tell me a three sentence bedtime story about a unicorn."
//   }'

// curl https://api.openai.com/v1/responses \
//   -H "Content-Type: application/json" \
//   -H "Authorization: Bearer $OPENAI_API_KEY" \
//   -d '{
//     "model": "gpt-4.1",
//     "tools": [{ "type": "web_search_preview" }],
//     "input": "What was a positive news story from today?"
//   }'

