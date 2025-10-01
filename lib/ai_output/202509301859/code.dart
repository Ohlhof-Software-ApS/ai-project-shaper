import 'dart:async';
import 'package:flutter/material.dart';

// Externalized domain models and services
import 'planning_models.dart';
import 'planning_orchestrator.dart';
import 'mock_ai_data_source.dart';
import 'feature_planning_detail_page.dart';
import 'id_generator.dart';

class ProjectPlanningPage extends StatefulWidget {
  const ProjectPlanningPage({super.key});

  @override
  State<ProjectPlanningPage> createState() => _ProjectPlanningPageState();
}

class _ProjectPlanningPageState extends State<ProjectPlanningPage> {
  // Orchestrator wires the UI to the AI data source and utilities
  late final PlanningOrchestrator _orchestrator;

  // Project state
  String _projectDescription = '';

  final TextEditingController _descController = TextEditingController();
  bool _isEditingDescription = false;

  // Rating state
  RatingResult? _rating;
  bool _isRating = false;

  // Features state
  final List<FeatureItem> _features = [];

  // Add Feature form
  final TextEditingController _featureNameCtrl = TextEditingController();
  final TextEditingController _featureDescCtrl = TextEditingController();
  bool _addIsCore = true;

  // AI Panel state
  final TextEditingController _updatePromptCtrl = TextEditingController();
  final TextEditingController _autoCompletePromptCtrl = TextEditingController();

  bool _isUpdateRunning = false;
  bool _isAutoCompleteRunning = false;

  final List<Proposal> _approvalQueue = [];

  @override
  void initState() {
    super.initState();
    // In production, inject a real AiDataSource here.
    _orchestrator = PlanningOrchestrator(ai: MockAiDataSource());
  }

  @override
  void dispose() {
    _descController.dispose();
    _featureNameCtrl.dispose();
    _featureDescCtrl.dispose();
    _updatePromptCtrl.dispose();
    _autoCompletePromptCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Project Planning'),
        centerTitle: false,
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Left Column: Summary + Rating
              SizedBox(
                width: constraints.maxWidth * 0.3,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      _buildSummaryCard(theme),
                      const SizedBox(height: 16),
                      _buildRatingCard(theme),
                    ],
                  ),
                ),
              ),

              // Middle Column: Features
              SizedBox(
                width: constraints.maxWidth * 0.4,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildFeaturesCard(theme),
                    ],
                  ),
                ),
              ),

              // Right Column: AI Panel + Approval Queue
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      _buildAIPanel(theme),
                      const SizedBox(height: 16),
                      _buildApprovalQueue(theme),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  // Summary Card with editable description and clear emphasis on core
  Widget _buildSummaryCard(ThemeData theme) {
    final coreFeatures = _features.where((f) => f.isCore).toList();

    return Card(
      elevation: 2,
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // Accent bar to highlight the core focus
          Positioned.fill(
            child: Row(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 400),
                  width: 6,
                  color: theme.colorScheme.primary.withOpacity(0.9),
                ),
                Expanded(child: Container()),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.description_outlined),
                    const SizedBox(width: 8),
                    Text('Project Summary', style: theme.textTheme.titleLarge),
                    const Spacer(),
                    _isEditingDescription
                        ? Row(
                            children: [
                              TextButton.icon(
                                onPressed: () {
                                  setState(() {
                                    _isEditingDescription = false;
                                    _descController.text = _projectDescription; // revert
                                  });
                                },
                                icon: const Icon(Icons.close),
                                label: const Text('Cancel'),
                              ),
                              const SizedBox(width: 8),
                              FilledButton.icon(
                                onPressed: () {
                                  setState(() {
                                    _projectDescription = _descController.text.trim().isEmpty
                                        ? _projectDescription
                                        : _descController.text.trim();
                                    _isEditingDescription = false;
                                  });
                                },
                                icon: const Icon(Icons.check),
                                label: const Text('Confirm'),
                              ),
                            ],
                          )
                        : OutlinedButton.icon(
                            onPressed: () {
                              setState(() {
                                _descController.text = _projectDescription;
                                _isEditingDescription = true;
                              });
                            },
                            icon: const Icon(Icons.edit_outlined),
                            label: const Text('Edit'),
                          ),
                  ],
                ),
                const SizedBox(height: 12),

                // Core focus chips for quick at-a-glance
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: theme.colorScheme.primary.withOpacity(0.25)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.center_focus_strong, size: 16, color: theme.colorScheme.primary),
                          const SizedBox(width: 6),
                          Text(
                            'Core focus',
                            style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.primary),
                          ),
                        ],
                      ),
                    ),
                    ...coreFeatures.map((f) => Chip(
                          label: Text(f.name),
                          avatar: const Icon(Icons.star, size: 16),
                          backgroundColor: theme.colorScheme.secondaryContainer.withOpacity(0.6),
                        )),
                  ],
                ),
                const SizedBox(height: 12),

                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: _isEditingDescription
                      ? TextField(
                          key: const ValueKey('desc-editor'),
                          controller: _descController,
                          maxLines: 8,
                          decoration: const InputDecoration(
                              border: OutlineInputBorder(),
                              hintText: 'Describe your project goal, scope, and outcomes...'),
                        )
                      : SelectableText(
                          _projectDescription,
                          key: const ValueKey('desc-label'),
                          style: theme.textTheme.bodyLarge,
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRatingCard(ThemeData theme) {
    final score = _rating?.score;

    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.assessment_outlined),
                const SizedBox(width: 8),
                Text('Planning Quality', style: theme.textTheme.titleLarge),
                const Spacer(),
                FilledButton.icon(
                  onPressed: _isRating ? null : _onRatePlanningPressed,
                  icon: _isRating
                      ? const SizedBox(
                          width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.play_arrow_rounded),
                  label: const Text('Rate now'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer.withOpacity(0.25),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    score == null ? '—/10' : '${score.toStringAsFixed(1)}/10',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Reasoning', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 4),
                      Text(_rating?.reasoning ??
                          'No rating yet. Run "Rate now" to evaluate clarity and completeness.'),
                      const SizedBox(height: 8),
                      Text('Guidance', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 4),
                      Text(_rating?.guidance ?? 'Guidance will appear here.'),
                      if (_rating != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Updated ${_timeAgo(_rating!.timestamp)}',
                          style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFeaturesCard(ThemeData theme) {
    final core = _features.where((f) => f.isCore).toList();
    final secondary = _features.where((f) => !f.isCore).toList();

    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.view_list_outlined),
                const SizedBox(width: 8),
                Text('Features', style: theme.textTheme.titleLarge),
                const Spacer(),
                Tooltip(
                  message: 'Add a new feature',
                  child: IconButton(
                    onPressed: _showAddFeatureDialog,
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _buildFeatureSectionHeader('Core Features', core.length, theme, isCore: true),
            const SizedBox(height: 8),
            ...core.map((f) => _featureTile(f, theme)),
            if (core.isEmpty) _emptyHint('No core features yet. Add one to define immediate focus.'),
            const SizedBox(height: 16),
            _buildFeatureSectionHeader('Secondary Features', secondary.length, theme, isCore: false),
            const SizedBox(height: 8),
            ...secondary.map((f) => _featureTile(f, theme)),
            if (secondary.isEmpty)
              _emptyHint('No secondary features yet. Capture ideas and nice-to-haves here.'),
          ],
        ),
      ),
    );
  }

  Widget _buildFeatureSectionHeader(String title, int count, ThemeData theme, {required bool isCore}) {
    return Row(
      children: [
        Icon(isCore ? Icons.star : Icons.layers_outlined,
            color: isCore ? theme.colorScheme.primary : theme.hintColor),
        const SizedBox(width: 8),
        Text('$title ($count)',
            style: theme.textTheme.titleMedium?.copyWith(
              color: isCore ? theme.colorScheme.primary : null,
              fontWeight: FontWeight.w600,
            )),
        const SizedBox(width: 8),
        if (isCore)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text('High priority',
                style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.primary)),
          )
        else
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: theme.disabledColor.withOpacity(0.06),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text('Backlog', style: theme.textTheme.labelSmall?.copyWith(color: theme.hintColor)),
          ),
      ],
    );
  }

  Widget _featureTile(FeatureItem f, ThemeData theme) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border(
          left: BorderSide(
            color: f.isCore ? theme.colorScheme.primary : theme.colorScheme.outlineVariant,
            width: 4,
          ),
        ),
        color: theme.colorScheme.surface,
      ),
      child: InkWell(
        onTap: () async {
          // Navigation to Feature Planning Detail page
          try {
            await navigateToFeaturePlanningDetail(f);
          } catch (e) {
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Navigation not available: $e')),
            );
          }
        },
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                f.isCore ? Icons.star : Icons.radio_button_unchecked,
                color: f.isCore ? theme.colorScheme.primary : theme.hintColor,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      f.name,
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      f.description,
                      style: theme.textTheme.bodyMedium?.copyWith(color: theme.textTheme.bodySmall?.color),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _emptyHint(String message) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          const SizedBox(width: 28),
          Icon(Icons.info_outline, size: 18, color: Colors.grey.shade600),
          const SizedBox(width: 8),
          Expanded(child: Text(message, style: TextStyle(color: Colors.grey.shade700))),
        ],
      ),
    );
  }

  void _showAddFeatureDialog() {
    _featureNameCtrl.clear();
    _featureDescCtrl.clear();
    _addIsCore = true;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (ctx, setLocalState) => AlertDialog(
            title: const Text('Add Feature'),
            content: SizedBox(
              width: 480,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: _featureNameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Feature name',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _featureDescCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Description (optional)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Switch(
                        value: _addIsCore,
                        onChanged: (v) => setLocalState(() => _addIsCore = v),
                      ),
                      const SizedBox(width: 8),
                      const Text('Mark as core feature'),
                    ],
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  final name = _featureNameCtrl.text.trim();
                  if (name.isEmpty) return;
                  final desc = _featureDescCtrl.text.trim();
                  setState(() {
                    _features.add(FeatureItem(
                      id: IdGenerator.newId(),
                      name: name,
                      description: desc.isEmpty ? 'No description provided.' : desc,
                      isCore: _addIsCore,
                    ));
                  });
                  Navigator.of(context).pop();
                },
                child: const Text('Add'),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAIPanel(ThemeData theme) {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.smart_toy_outlined),
                const SizedBox(width: 8),
                Text('AI Control & Orchestration', style: theme.textTheme.titleLarge),
              ],
            ),
            const SizedBox(height: 12),

            // Update Project
            Text('1. Update Project', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            TextField(
              controller: _updatePromptCtrl,
              minLines: 2,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'Prompt (e.g., emphasize mobile-first and performance, clarify MVP scope)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: _isUpdateRunning ? null : _onUpdateProjectPressed,
                icon: _isUpdateRunning
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.play_arrow_rounded),
                label: const Text('Run in background'),
              ),
            ),
            const Divider(height: 32),

            // Rate Planning Progress
            Text('2. Rate Planning Progress', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Evaluates clarity and completeness. Updates rating, reasoning, and guidance (no approval required).',
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
                const SizedBox(width: 12),
                OutlinedButton.icon(
                  onPressed: _isRating ? null : _onRatePlanningPressed,
                  icon: _isRating
                      ? const SizedBox(
                          width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.analytics_outlined),
                  label: const Text('Rate now'),
                ),
              ],
            ),
            const Divider(height: 32),

            // Auto-Complete
            Text('3. Auto-Complete', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            TextField(
              controller: _autoCompletePromptCtrl,
              minLines: 2,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'Optional prompt (e.g., explore integrations and accessibility best-practices)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: _isAutoCompleteRunning ? null : _onAutoCompletePressed,
                icon: _isAutoCompleteRunning
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.play_arrow_rounded),
                label: const Text('Run in background'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildApprovalQueue(ThemeData theme) {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.inbox_outlined),
                const SizedBox(width: 8),
                Text('To be approved (${_approvalQueue.length})', style: theme.textTheme.titleLarge),
              ],
            ),
            const SizedBox(height: 12),
            if (_approvalQueue.isEmpty)
              _emptyHint('No pending updates. Run an AI function to propose changes.'),
            ..._approvalQueue.map((p) => _proposalTile(p, theme)),
          ],
        ),
      ),
    );
  }

  Widget _proposalTile(Proposal p, ThemeData theme) {
    final coreCount = p.proposedFeatures.where((f) => f.isCore).length;
    final secCount = p.proposedFeatures.length - coreCount;
    final typeLabel = p.type == ProposalType.updateProject ? 'Update Project' : 'Auto-Complete';

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Chip(
                  label: Text(typeLabel),
                  avatar: Icon(
                    p.type == ProposalType.updateProject
                        ? Icons.upgrade_outlined
                        : Icons.auto_awesome_outlined,
                    size: 16,
                  ),
                ),
                const SizedBox(width: 8),
                if ((p.fromPrompt ?? '').isNotEmpty)
                  Expanded(
                    child: Text(
                      'Prompt: ${p.fromPrompt}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(color: theme.hintColor),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              p.proposedDescription,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _countChip('${p.proposedFeatures.length} features'),
                const SizedBox(width: 8),
                _countChip('$coreCount core'),
                const SizedBox(width: 8),
                _countChip('$secCount secondary'),
                const Spacer(),
                Text(_timeAgo(p.createdAt),
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor)),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: () => _discardProposal(p.id),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Discard'),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: () => _approveProposal(p),
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text('Approve & apply'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _countChip(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.grey.shade200,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(label, style: TextStyle(color: Colors.grey.shade800)),
    );
  }

  // Actions
  Future<void> _onUpdateProjectPressed() async {
    setState(() => _isUpdateRunning = true);

    final prompt = _updatePromptCtrl.text.trim();

    try {
      final result = await _orchestrator.updateProject(
        prompt: prompt,
        existingDescription: _projectDescription,
        features: _features,
      );

      if (!mounted) return;
      setState(() {
        _approvalQueue.insert(
          0,
          Proposal(
            id: IdGenerator.newId(),
            type: ProposalType.updateProject,
            proposedDescription: result.updatedDescription,
            proposedFeatures: result.updatedFeatures,
            createdAt: DateTime.now(),
            fromPrompt: prompt.isEmpty ? null : prompt,
          ),
        );
        _isUpdateRunning = false;
        _updatePromptCtrl.clear();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isUpdateRunning = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to update project. $e')),
      );
    }
  }

  Future<void> _onRatePlanningPressed() async {
    setState(() => _isRating = true);

    try {
      final result = await _orchestrator.rateProject(
        description: _projectDescription,
        features: _features,
      );

      if (!mounted) return;
      setState(() {
        _rating = result;
        _isRating = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isRating = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Rating failed. $e')),
      );
    }
  }

  Future<void> _onAutoCompletePressed() async {
    setState(() => _isAutoCompleteRunning = true);

    final prompt = _autoCompletePromptCtrl.text.trim();

    try {
      final result = await _orchestrator.autoCompleteProject(
        prompt: prompt.isEmpty ? null : prompt,
        description: _projectDescription,
        features: _features,
        rating: _rating,
      );

      if (!mounted) return;
      setState(() {
        _approvalQueue.insert(
          0,
          Proposal(
            id: IdGenerator.newId(),
            type: ProposalType.autoComplete,
            proposedDescription: result.updatedDescription,
            proposedFeatures: result.updatedFeatures,
            createdAt: DateTime.now(),
            fromPrompt: prompt.isEmpty ? null : prompt,
          ),
        );
        _isAutoCompleteRunning = false;
        _autoCompletePromptCtrl.clear();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isAutoCompleteRunning = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Auto-complete failed. $e')),
      );
    }
  }

  void _discardProposal(String id) {
    setState(() {
      _approvalQueue.removeWhere((p) => p.id == id);
    });
  }

  void _approveProposal(Proposal p) {
    setState(() {
      _projectDescription = p.proposedDescription;
      _features
        ..clear()
        ..addAll(p.proposedFeatures);
      _approvalQueue.removeWhere((x) => x.id == p.id);
      // Reset rating since content changed
      _rating = null;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Applied changes to project.')),
    );
  }

  Future<void> navigateToFeaturePlanningDetail(FeatureItem feature) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => FeaturePlanningDetailPage(feature: feature),
      ),
    );
  }

  static String _timeAgo(DateTime time) {
    final diff = DateTime.now().difference(time);
    if (diff.inSeconds < 60) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24) return '${diff.inHours} h ago';
    return '${diff.inDays} d ago';
  }
}
