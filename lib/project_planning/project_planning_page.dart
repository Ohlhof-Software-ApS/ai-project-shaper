import 'package:ai_project_shaper/main.dart';
import 'package:ai_project_shaper/project_planning/generated/ai_data_source_2.dart';
import 'package:ai_project_shaper/project_planning/generated/openai_data_source.dart';
import 'package:flutter/material.dart';

class ProjectPlanningPage extends StatefulWidget {
  const ProjectPlanningPage({super.key});

  @override
  State<ProjectPlanningPage> createState() => _ProjectPlanningPageState();
}

class _ProjectPlanningPageState extends State<ProjectPlanningPage> {
  final List<Map<String, String>> _chatHistory = [];
  final List<Map<String, String>> _features = [];
  String _projectDescription = '';
  final TextEditingController _chatController = TextEditingController();
  final TextEditingController _descController = TextEditingController();
  final TextEditingController _featureNameController = TextEditingController();
  final TextEditingController _featureDescController = TextEditingController();

  void _askForWebSearch() {}

  void _sendMessage() async {
    final prompt = _chatController.text.trim();
    if (prompt.isEmpty) return;
    addPromptToChat(prompt);
    final AiDataSource openAiDatasource = OpenAiDataSource(apiKey: kOpenAiApiKey);
    addAiAnswerToChat('Ok, first let me see what we currently have here ...');
    final ratingResult = await openAiDatasource.rateInput(prompt);
    addAiAnswerToChat('I checked your input. I give it a completion rating of ${ratingResult.score}');
    addAiAnswerToChat('Reason:${ratingResult.reasoning}');
    String feedbackListAsString = '';
    for (int i = 0; i < ratingResult.feedback.length; i++) {
      feedbackListAsString += '${i + 1}. ${ratingResult.feedback[i]}\n\n';
    }
    addAiAnswerToChat('Feedback from what I can see: $feedbackListAsString');
    String questionListAsString = '';
    for (int i = 0; i < ratingResult.questions.length; i++) {
      questionListAsString += '${i + 1}. ${ratingResult.questions[i]}\n\n';
    }
    addAiAnswerToChat('Answering these additional questions might help: $questionListAsString');
    await wait();
    // addAiAnswerToChat('Now let me craft a first summary based on your input...');
    // final summaryResult = await openAiDatasource.createSummary(newPrompt: prompt);
    // addAiAnswerToChat('My summary based on just your input: ${summaryResult.optimizedDescription}');

    // String originalPromptFeedback = '';
    // for (int i = 0; i < ratingResult.feedback.length; i++) {
    //   originalPromptFeedback += '$i. ${ratingResult.feedback[i]}. ';
    // }
    // final blindFeedbackImplementationNoSearch =
    //     'I would like to see what you make of the feedback you suggest, so this what I would like to add to the project description: \n\n $originalPromptFeedback';
    // addPromptToChat(blindFeedbackImplementationNoSearch);
    // addAiAnswerToChat('Ok, let me update the summary ...');
    // final summaryResultWithFeedback = await openAiDatasource.createSummary(
    //     newPrompt: blindFeedbackImplementationNoSearch, existingSummary: summaryResult.optimizedDescription);
    // addAiAnswerToChat('This is what I got now: ${summaryResultWithFeedback.optimizedDescription}');

    // await wait();
    // addAiAnswerToChat(
    //     'Ok, now let me run a web search for additional inspiration based on the original input summarized ...');
    // final webSearchResultOnNoFeedback =
    //     await openAiDatasource.searchForInspiration(summaryResult.optimizedDescription);
    // String allWebSearchAdditionsBasedOnOriginalSummary = '';
    // for (int i = 0; i < webSearchResultOnNoFeedback.length; i++) {
    //   allWebSearchAdditionsBasedOnOriginalSummary += '$i. ${webSearchResultOnNoFeedback[i]}. ';
    // }
    // addAiAnswerToChat('Here is what I found: \n\n $allWebSearchAdditionsBasedOnOriginalSummary');
    // await wait();
    // final blindFeedbackImplementationPromptNoFeedbackPath =
    //     'I got some great inspiration I found on the web. I just add copy paste my notes in here, just incorporate them if they make sense to you:\n\n $allWebSearchAdditionsBasedOnOriginalSummary';
    // addPromptToChat(blindFeedbackImplementationPromptNoFeedbackPath);
    // await wait();
    // addAiAnswerToChat('Let me incorporate that ...');
    // final summaryResultSummaryPlusSummaryBasedWebSearch = await openAiDatasource.createSummary(
    //   newPrompt: blindFeedbackImplementationPromptNoFeedbackPath,
    //   existingSummary: summaryResult.optimizedDescription,
    // );

    // final webSearchResultOnFeedback =
    //     await openAiDatasource.searchForInspiration(summaryResultWithFeedback.optimizedDescription);
    // String allWebSearchAdditionsBasedOnInitialFeedbackIncorporated = '';
    // for (int i = 0; i < webSearchResultOnFeedback.length; i++) {
    //   allWebSearchAdditionsBasedOnInitialFeedbackIncorporated += '$i. ${webSearchResultOnFeedback[i]}. ';
    // }

    // final blindFeedbackImplementationPromptFeedbackPath =
    //     'I got some great inspiration I found on the web. I just add copy paste my notes in here, just incorporate them if they make sense to you:\n\n $allWebSearchAdditionsBasedOnInitialFeedbackIncorporated';
    // // final result = await openAiDatasource.getInitialProjectDraft(text);

    // final summaryResultSummaryPlusOriginalBasedWebSearch = await openAiDatasource.createSummary(
    //   newPrompt: blindFeedbackImplementationPromptFeedbackPath,
    //   existingSummary: summaryResult.optimizedDescription,
    // );
    // final summaryResultOriginalPlusOriginalBasedWebSearch = await openAiDatasource.createSummary(
    //   newPrompt: blindFeedbackImplementationPromptFeedbackPath,
    //   existingSummary: prompt,
    // );
    // final summaryResultOriginalPlusSummaryBasedWebSearch = await openAiDatasource.createSummary(
    //   newPrompt: blindFeedbackImplementationPromptNoFeedbackPath,
    //   existingSummary: prompt,
    // );
  }

  Future<void> wait() async {
    await Future.delayed(Durations.medium4);
  }

  void addPromptToChat(String text) {
    setState(() {
      _chatHistory.add({'role': 'user', 'message': text});
      // // Simulate bot response
      // addBotResponse(text);
    });
    _chatController.clear();
  }

  void addAiAnswerToChat(String text) async {
    await Future.delayed(Durations.extralong4);
    setState(() {
      _chatHistory.add({'role': 'bot', 'message': text});
    });
  }

  void _addFeature() {
    final name = _featureNameController.text.trim();
    final desc = _featureDescController.text.trim();
    if (name.isNotEmpty) {
      setState(() {
        _features.add({'name': name, 'desc': desc});
      });
      _featureNameController.clear();
      _featureDescController.clear();
    }
  }

  void _deleteFeature(int index) {
    setState(() {
      _features.removeAt(index);
    });
  }

  @override
  void dispose() {
    _chatController.dispose();
    _descController.dispose();
    _featureNameController.dispose();
    _featureDescController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width > 900;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Project Planning'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: isWide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _buildChatSection()),
                  const SizedBox(width: 32),
                  SizedBox(
                    width: 400,
                    child: _buildProjectSection(),
                  ),
                ],
              )
            : Column(
                children: [
                  Expanded(child: _buildChatSection()),
                  const Divider(),
                  _buildProjectSection(),
                ],
              ),
      ),
    );
  }

  Widget _buildChatSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Chat Bot', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              border: Border.all(color: Colors.grey.shade300),
              borderRadius: BorderRadius.circular(8),
            ),
            child: ListView.builder(
              itemCount: _chatHistory.length,
              itemBuilder: (context, index) {
                final chat = _chatHistory[index];
                final isUser = chat['role'] == 'user';
                return Align(
                  alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isUser ? Colors.blue.shade100 : Colors.grey.shade200,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(chat['message'] ?? ''),
                  ),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _chatController,
                decoration: const InputDecoration(
                  hintText: 'Type your message...',
                  border: OutlineInputBorder(),
                ),
                onSubmitted: (_) => _sendMessage(),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: _sendMessage,
              child: const Text('Send'),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: _askForWebSearch,
              child: const Text('Web Search'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildProjectSection() {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Project Description', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          TextField(
            controller: _descController..text = _projectDescription,
            maxLines: 3,
            decoration: const InputDecoration(
              hintText: 'Describe your project...',
              border: OutlineInputBorder(),
            ),
            onChanged: (val) => setState(() => _projectDescription = val),
          ),
          const SizedBox(height: 24),
          const Text('Feature List', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          ..._features.asMap().entries.map((entry) {
            final idx = entry.key;
            final feature = entry.value;
            return Card(
              margin: const EdgeInsets.symmetric(vertical: 4),
              child: ListTile(
                title: Text(feature['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: feature['desc']?.isNotEmpty == true ? Text(feature['desc']!) : null,
                trailing: IconButton(
                  icon: const Icon(Icons.delete, color: Colors.red),
                  onPressed: () => _deleteFeature(idx),
                ),
              ),
            );
          }),
          const SizedBox(height: 12),
          const Text('Add Feature', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          TextField(
            controller: _featureNameController,
            decoration: const InputDecoration(
              labelText: 'Feature Name',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _featureDescController,
            decoration: const InputDecoration(
              labelText: 'Feature Description (optional)',
              border: OutlineInputBorder(),
            ),
            maxLines: 2,
          ),
          const SizedBox(height: 8),
          ElevatedButton(
            onPressed: _addFeature,
            child: const Text('Add Feature'),
          ),
        ],
      ),
    );
  }
}
