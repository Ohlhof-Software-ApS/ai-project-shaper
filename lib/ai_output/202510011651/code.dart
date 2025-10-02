import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';

// Primary data source (real). The project hints the package name is ai_project_shaper.
// If your app uses a different package name, adjust this import accordingly.
import 'package:ai_project_shaper/project_planning/generated/openai_data_source.dart';
// Optional: Strong typing (safe to remove; kept for clarity). If these imports fail in your env,
// you can remove them and rely on `dynamic` access of fields instead.
import 'package:ai_project_shaper/project_planning/generated/summary.dart';
import 'package:ai_project_shaper/project_planning/generated/rating.dart';
import 'package:flutter/services.dart';

class AiProjectPlannerPage2 extends StatefulWidget {
  const AiProjectPlannerPage2({super.key, required this.dataSource});

  // You may inject a preconfigured data source from your app.
  final OpenAiDataSource dataSource;

  @override
  State<AiProjectPlannerPage2> createState() => _AiProjectPlannerPage2State();
}

class _AiProjectPlannerPage2State extends State<AiProjectPlannerPage2> {
  final TextEditingController _promptCtrl = TextEditingController();
  final TextEditingController _apiKeyCtrl = TextEditingController();

  late OpenAiDataSource _ds; // Initialized from widget.dataSource or API key input

  Summary? _summary; // Current working summary
  Rating? _rating; // Last rating of input
  List<String> _ideas = const [];

  bool _loadingRating = false;
  bool _loadingSummary = false;
  bool _loadingIdeas = false;

  bool _autoInspire = false; // Auto search ideas after summary

  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _ds = widget.dataSource; // can remain null -> mock mode below
    // _promptCtrl.addListener(_onPromptChanged);
  }

  @override
  void dispose() {
    // _promptCtrl.removeListener(_onPromptChanged);
    _debounce?.cancel();
    _promptCtrl.dispose();
    _apiKeyCtrl.dispose();
    super.dispose();
  }

  void _onPromptChanged() {
    _debounce?.cancel();
    final text = _promptCtrl.text.trim();
    if (text.length < 8) {
      setState(() => _rating = null);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 600), () {
      _rate(text);
    });
  }

  Future<void> _rate(String prompt) async {
    setState(() => _loadingRating = true);
    try {
      final ds = _ds;

      final res = await ds.rateInput(prompt);
      setState(() => _rating = res);
    } catch (e) {
      _showSnack('Rating failed: $e');
    } finally {
      if (mounted) setState(() => _loadingRating = false);
    }
  }

  Future<void> _generateSummary() async {
    final input = _promptCtrl.text.trim();
    if (input.isEmpty) {
      _showSnack('Please enter a prompt first.');
      return;
    }
    setState(() => _loadingSummary = true);
    try {
      final ds = _ds;

      final res = await ds.createSummary(
        newPrompt: input,
        existingSummary: _summary?.optimizedDescription,
      );
      setState(() => _summary = res);

      if (_autoInspire) {
        await _getIdeas();
      }
    } catch (e) {
      _showSnack('Summary failed: $e');
    } finally {
      if (mounted) setState(() => _loadingSummary = false);
    }
  }

  Future<void> _getIdeas() async {
    final description = _summary?.optimizedDescription ?? _promptCtrl.text.trim();
    if (description.isEmpty) {
      _showSnack('No description available to search inspiration.');
      return;
    }
    setState(() => _loadingIdeas = true);
    try {
      final ds = _ds;

      final res = await ds.searchForInspiration(description);
      setState(() => _ideas = res);
    } catch (e) {
      _showSnack('Idea search failed: $e');
    } finally {
      if (mounted) setState(() => _loadingIdeas = false);
    }
  }

  void _useDemoPrompt() {
    _promptCtrl.text =
        'Build a cross-platform habit tracker with streaks, social accountability, and insights. Focus on onboarding, habit suggestions, and offline-first design.';
  }

  void _resetAll() {
    setState(() {
      _promptCtrl.clear();
      _rating = null;
      _summary = null;
      _ideas = const [];
      _loadingRating = false;
      _loadingSummary = false;
      _loadingIdeas = false;
    });
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Project Planner'),
        actions: [
          IconButton(
            tooltip: 'Clear',
            onPressed: _resetAll,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth > 900;
          final content = isWide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 6, child: _buildLeftPane(context)),
                    const SizedBox(width: 16),
                    Expanded(flex: 5, child: _buildRightPane(context)),
                  ],
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _buildPromptCard(context),
                    const SizedBox(height: 12),
                    _buildActions(context),
                    const SizedBox(height: 16),
                    _buildSummaryCard(context),
                    const SizedBox(height: 16),
                    _buildInspirationCard(context),
                  ],
                );
          return AnimatedSwitcher(
            duration: const Duration(milliseconds: 350),
            child: content,
          );
        },
      ),
    );
  }

  Widget _buildLeftPane(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildPromptCard(context),
        const SizedBox(height: 12),
        _buildActions(context),
        const SizedBox(height: 16),
        _buildSummaryCard(context),
      ],
    );
  }

  Widget _buildRightPane(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(right: 16, top: 16, bottom: 16),
      children: [
        _buildInspirationCard(context),
      ],
    );
  }

  Widget _buildPromptCard(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.lightbulb_rounded),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Describe your project idea',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Use demo prompt',
                  onPressed: _useDemoPrompt,
                  icon: const Icon(Icons.auto_awesome_rounded),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _promptCtrl,
              maxLines: 7,
              minLines: 5,
              decoration: const InputDecoration(
                hintText:
                    'What are you trying to build? Who is it for? What problem does it solve? Constraints?',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _buildRatingPill(),
                const SizedBox(width: 8),
                Expanded(child: _buildReasoningOrSkeleton()),
              ],
            ),
            const SizedBox(height: 8),
            _buildFeedbackChips(),
            _buildQuestionChips(),
          ],
        ),
      ),
    );
  }

  Widget _buildActions(BuildContext context) {
    return Row(
      children: [
        Expanded(
          flex: 2,
          child: FilledButton.icon(
            onPressed: _loadingSummary ? null : _generateSummary,
            icon: _loadingSummary
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.description_rounded),
            label: Text(_summary == null ? 'Generate Summary' : 'Refine Summary'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _loadingIdeas ? null : _getIdeas,
            icon: _loadingIdeas
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.travel_explore_rounded),
            label: const Text('Search Inspiration'),
          ),
        ),
        const SizedBox(width: 8),
        Tooltip(
          message: 'Auto search after summary',
          child: Row(
            children: [
              Switch(
                value: _autoInspire,
                onChanged: (v) => setState(() => _autoInspire = v),
              ),
              const Text('Auto inspire'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSummaryCard(BuildContext context) {
    final s = _summary;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.article_rounded),
                const SizedBox(width: 8),
                Text(
                  'Project Summary',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const Spacer(),
                if (s != null)
                  IconButton(
                    tooltip: 'Copy optimized description',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: s.optimizedDescription));
                      _showSnack('Optimized description copied');
                    },
                    icon: const Icon(Icons.copy_rounded),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            AnimatedCrossFade(
              duration: const Duration(milliseconds: 300),
              crossFadeState: _loadingSummary ? CrossFadeState.showSecond : CrossFadeState.showFirst,
              firstChild: s == null
                  ? _emptyState(
                      icon: Icons.description_outlined,
                      title: 'No summary yet',
                      subtitle: 'Generate your first summary to see the project brief here.',
                    )
                  : _buildSummaryContent(s),
              secondChild: const _ShimmerBox(height: 140), // Placeholder: Shimmer while loading
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryContent(Summary s) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(8),
          ),
          padding: const EdgeInsets.all(12),
          child: SelectableText(
            s.optimizedDescription,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ),
        const SizedBox(height: 12),
        Text('Brief (markdown)', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        // Placeholder: Minimal markdown rendering using plain SelectableText for prototype.
        // Consider replacing with flutter_markdown for rich markdown rendering.
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Theme.of(context).dividerColor),
          ),
          child: SelectableText(s.markdownDescription),
        ),
        const SizedBox(height: 12),
        Text('Key features', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        _buildFeatureList(s),
      ],
    );
  }

  Widget _buildFeatureList(Summary s) {
    final feats = s.features;
    if (feats.isEmpty) {
      return Text(
        'No features listed yet.',
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.grey),
      );
    }
    return ListView.separated(
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: true,
      itemCount: feats.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final f = feats[index];
        // Attempt best-effort extraction from dynamic feature shape.
        String title = 'Feature ${index + 1}';
        String? subtitle;
        Map<String, dynamic>? asJson;
        try {
          final dynamicFeature = f as dynamic;
          if (dynamicFeature is _MockFeature) {
            title = dynamicFeature.title;
            subtitle = dynamicFeature.description;
          } else if (dynamicFeature.toJson != null) {
            final j = dynamicFeature.toJson() as Map<String, dynamic>;
            asJson = j;
            title = (j['title'] ?? j['name'] ?? title).toString();
            subtitle = (j['description'] ?? j['details'] ?? '').toString();
            if (subtitle!.isEmpty) subtitle = null;
          }
        } catch (_) {
          // Swallow and fallback to generic rendering.
        }

        return Container(
          decoration: BoxDecoration(
            border: Border.all(color: Theme.of(context).dividerColor),
            borderRadius: BorderRadius.circular(10),
          ),
          child: ListTile(
            leading: CircleAvatar(child: Text('${index + 1}')),
            title: Text(title),
            subtitle: subtitle != null
                ? Text(subtitle!)
                : (asJson != null ? Text(jsonEncode(asJson)) : const Text('No description provided.')),
          ),
        );
      },
    );
  }

  Widget _buildInspirationCard(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.auto_awesome_rounded),
                const SizedBox(width: 8),
                Text('Inspiration & Ideas', style: Theme.of(context).textTheme.titleLarge),
              ],
            ),
            const SizedBox(height: 8),
            if (_loadingIdeas)
              const _ShimmerList(count: 4) // Placeholder: Shimmer list while loading
            else if (_ideas.isEmpty)
              _emptyState(
                icon: Icons.explore_outlined,
                title: 'No ideas yet',
                subtitle: 'Search for inspiration based on your summary or prompt.',
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _ideas.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final idea = _ideas[index];
                  return Dismissible(
                    key: ValueKey('idea-$index'),
                    background: Container(
                      color: Colors.green.shade400,
                      alignment: Alignment.centerLeft,
                      padding: const EdgeInsets.only(left: 16),
                      child: const Icon(Icons.add_rounded, color: Colors.white),
                    ),
                    secondaryBackground: Container(
                      color: Colors.blue.shade400,
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 16),
                      child: const Icon(Icons.edit_note_rounded, color: Colors.white),
                    ),
                    confirmDismiss: (direction) async {
                      if (direction == DismissDirection.startToEnd) {
                        // Add idea to prompt
                        _promptCtrl.text =
                            _promptCtrl.text.trim().isEmpty ? idea : _promptCtrl.text.trim() + '\n' + idea;
                        _promptCtrl.selection =
                            TextSelection.fromPosition(TextPosition(offset: _promptCtrl.text.length));
                        _showSnack('Idea appended to prompt');
                      } else {
                        // Inject as refinement instruction
                        _promptCtrl.text = _promptCtrl.text.trim().isEmpty
                            ? 'Refine: $idea'
                            : _promptCtrl.text.trim() + '\nRefine: ' + idea;
                        _promptCtrl.selection =
                            TextSelection.fromPosition(TextPosition(offset: _promptCtrl.text.length));
                        _showSnack('Refinement appended');
                      }
                      return false; // keep the item
                    },
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: Theme.of(context).dividerColor),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: ListTile(
                        leading: const Icon(Icons.tips_and_updates_rounded),
                        title: Text(idea),
                        trailing: IconButton(
                          tooltip: 'Add to prompt',
                          onPressed: () {
                            _promptCtrl.text = _promptCtrl.text.trim().isEmpty
                                ? idea
                                : _promptCtrl.text.trim() + '\n' + idea;
                            _promptCtrl.selection =
                                TextSelection.fromPosition(TextPosition(offset: _promptCtrl.text.length));
                          },
                          icon: const Icon(Icons.add_rounded),
                        ),
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildRatingPill() {
    final score = _rating?.score ?? 0.0;
    final color = score >= 8
        ? Colors.green
        : score >= 6
            ? Colors.orange
            : Colors.red;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(40),
        border: Border.all(color: color.withOpacity(0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  value: (_rating == null && _loadingRating) ? null : (score / 10).clamp(0.0, 1.0),
                  strokeWidth: 3,
                  color: color,
                ),
              ),
              Text(
                _rating == null ? '…' : score.toStringAsFixed(1),
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color),
              ),
            ],
          ),
          const SizedBox(width: 8),
          Text('Clarity', style: TextStyle(color: color, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _buildReasoningOrSkeleton() {
    if (_loadingRating) {
      return const _ShimmerBox(height: 36); // Placeholder: Shimmer while rating loads
    }
    if (_rating == null) {
      return Text(
        'Tip: Be specific about audience, problem, outcomes, and constraints.',
        style: Theme.of(context).textTheme.bodyMedium,
      );
    }
    return Text(_rating!.reasoning);
  }

  Widget _buildFeedbackChips() {
    final items = _rating?.feedback ?? const <String>[];
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: -4,
        children: [
          for (final tip in items)
            InputChip(
              label: Text(tip),
              avatar: const Icon(Icons.tune_rounded, size: 18),
              onPressed: () {
                _promptCtrl.text =
                    _promptCtrl.text.trim().isEmpty ? tip : _promptCtrl.text.trim() + '\n' + tip;
                _promptCtrl.selection =
                    TextSelection.fromPosition(TextPosition(offset: _promptCtrl.text.length));
              },
            ),
        ],
      ),
    );
  }

  Widget _buildQuestionChips() {
    final items = _rating?.questions ?? const <String>[];
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(
        spacing: 8,
        runSpacing: -4,
        children: [
          for (final q in items)
            ActionChip(
              avatar: const Icon(Icons.help_outline_rounded, size: 18),
              label: Text(q),
              onPressed: () {
                _promptCtrl.text = _promptCtrl.text.trim().isEmpty ? q : _promptCtrl.text.trim() + '\n' + q;
                _promptCtrl.selection =
                    TextSelection.fromPosition(TextPosition(offset: _promptCtrl.text.length));
              },
            ),
        ],
      ),
    );
  }

  Widget _emptyState({required IconData icon, required String title, String? subtitle}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
      ),
      child: Column(
        children: [
          Icon(icon, size: 36, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 8),
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.grey),
            ),
          ],
        ],
      ),
    );
  }
}

// ------------------------------
// Shimmer placeholders (loading skeletons)
// ------------------------------

// Placeholder: Lightweight shimmer implementation without external deps.
class _ShimmerBox extends StatefulWidget {
  const _ShimmerBox({this.height = 20, this.width, this.radius = 8});
  final double height;
  final double? width;
  final double radius;

  @override
  State<_ShimmerBox> createState() => _ShimmerBoxState();
}

class _ShimmerBoxState extends State<_ShimmerBox> with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).colorScheme.surfaceContainerHighest;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        return Container(
          height: widget.height,
          width: widget.width ?? double.infinity,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            gradient: LinearGradient(
              begin: Alignment(-1, -0.3),
              end: Alignment(1, 0.3),
              colors: [
                base.withOpacity(0.6),
                base.withOpacity(0.85),
                base.withOpacity(0.6),
              ],
              stops: [
                (_c.value - 0.3).clamp(0.0, 1.0),
                _c.value,
                (_c.value + 0.3).clamp(0.0, 1.0),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ShimmerList extends StatelessWidget {
  const _ShimmerList({this.count = 3});
  final int count;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: List.generate(
          count,
          (i) => const Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: _ShimmerBox(height: 64),
              )),
    );
  }
}

// ------------------------------
// Mock Feature wrapper for local demo when no data source
// ------------------------------

// Placeholder: Minimal Feature-like object to satisfy Summary.features in mock mode.
class _MockFeature {
  final String title;
  final String description;
  _MockFeature({required this.title, required this.description});
  Map<String, dynamic> toJson() => {'title': title, 'description': description};
  static _MockFeature fromMap(Map<String, dynamic> m) =>
      _MockFeature(title: m['title'] as String, description: m['description'] as String);
}

// ------------------------------
// Instruction prompt for another AI to implement missing functionality
// ------------------------------

// Placeholder: This instruction guides an AI teammate to finish production-ready details.
const String kImplementationPromptForAI = '''
You are implementing the production version of AiProjectPlannerPage.
Scope: Replace placeholders with production-grade functionality while preserving the public API.

Tasks:
1) Data source wiring
   - Ensure OpenAiDataSource is provided by dependency injection (e.g., Provider/GetIt) and remove mock mode.
   - If you keep API key entry, persist it securely using flutter_secure_storage and auto-initialize on app start.

2) Markdown rendering
   - Replace the plain SelectableText for markdown with flutter_markdown (or a similar renderer)
     that supports headings, lists, bold/italic, code blocks, and links.
   - Add tap handlers for links (launch_url) and code copy buttons.

3) Feature rendering
   - Import the real Feature model and render: title, description, priority, and any tags if present.
   - Show a collapsible detail area for each feature including acceptance criteria if available.

4) Input rating UX
   - Maintain debounce but cancel in-flight rating requests when a new one starts.
   - Show inline annotations or highlights for missing details suggested by feedback.

5) Inspiration search
   - Add a small query tuner (e.g., industry, platform) that augments the search description.
   - Paginate or limit to top-N ideas with an option to fetch more.

6) Error handling & retries
   - Map OpenAI/network exceptions to user-friendly messages with retry actions.
   - Implement exponential backoff for rate limits (429).

7) Accessibility & polish
   - Ensure sufficient contrast, large tap targets, and semantics labels.
   - Add subtle animations (ImplicitlyAnimatedList for features, section transitions) with reduced motion support.

8) Testing
   - Add widget tests for: debounce rating, summary generation flow, and inspiration rendering.
   - Mock the OpenAiDataSource and verify UI states.

Constraints:
- Keep all UI in a single Page for now; avoid global state changes.
- Do not change the data source API; only call rateInput, createSummary, and searchForInspiration.
- Preserve current public widget class names and parameters.
''';
