import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';

class ProjectPlanningPage extends StatefulWidget {
  const ProjectPlanningPage({super.key});

  @override
  State<ProjectPlanningPage> createState() => _ProjectPlanningPageState();
}

class _ProjectPlanningPageState extends State<ProjectPlanningPage> {
  // Project state
  String _projectDescription =
      'This project aims to create a delightful, responsive application that helps teams plan, track, and deliver features efficiently.';

  final TextEditingController _descController = TextEditingController();
  bool _isEditingDescription = false;

  // Rating state
  RatingResult? _rating;
  bool _isRating = false;

  // Features state
  final List<FeatureItem> _features = [
    FeatureItem(
      id: _id(),
      name: 'Authentication',
      description: 'Secure sign up/sign in and passwordless magic links for a smooth onboarding.',
      isCore: true,
    ),
    FeatureItem(
      id: _id(),
      name: 'Project Board',
      description: 'Kanban-style board to organize tasks, prioritize work, and visualize progress.',
      isCore: true,
    ),
    FeatureItem(
      id: _id(),
      name: 'Notifications',
      description: 'Email and in-app alerts to keep stakeholders in the loop.',
      isCore: false,
    ),
  ];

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
          // Call placeholder function safely and keep prototype working
          try {
            await navigateToFeaturePlanningDetail(f); // TODO: real navigation to feature planning detail page
          } on UnimplementedError catch (_) {
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                  content: Text(
                      'Feature planning detail not implemented yet for "${f.name}".')), // mocked handling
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
        return AlertDialog(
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
                      onChanged: (v) => setState(() => _addIsCore = v),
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
                    id: _id(),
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

    // MOCKED content: simulating async AI update of project
    // In production, use: await updateProject(prompt, _projectDescription, _features)
    final prompt = _updatePromptCtrl.text.trim();
    final result = await simulateUpdateProject(
      prompt: prompt,
      existingDescription: _projectDescription,
      existingFeatures: _features,
    );

    if (!mounted) return;
    setState(() {
      _approvalQueue.insert(
          0,
          Proposal(
            id: _id(),
            type: ProposalType.updateProject,
            proposedDescription: result.updatedDescription,
            proposedFeatures: result.updatedFeatures,
            createdAt: DateTime.now(),
            fromPrompt: prompt.isEmpty ? null : prompt,
          ));
      _isUpdateRunning = false;
      _updatePromptCtrl.clear();
    });
  }

  Future<void> _onRatePlanningPressed() async {
    setState(() => _isRating = true);

    // MOCKED content: simulating async rating
    // In production, use: await rateProject(_projectDescription, _features)
    final result = await simulateRatePlanning(
      description: _projectDescription,
      features: _features,
    );

    if (!mounted) return;
    setState(() {
      _rating = result;
      _isRating = false;
    });
  }

  Future<void> _onAutoCompletePressed() async {
    setState(() => _isAutoCompleteRunning = true);

    // MOCKED content: simulating async auto-complete using web search
    // In production, use: await autoCompleteProject(prompt, _projectDescription, _features, _rating)
    final prompt = _autoCompletePromptCtrl.text.trim();
    final result = await simulateAutoComplete(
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
            id: _id(),
            type: ProposalType.autoComplete,
            proposedDescription: result.updatedDescription,
            proposedFeatures: result.updatedFeatures,
            createdAt: DateTime.now(),
            fromPrompt: prompt.isEmpty ? null : prompt,
          ));
      _isAutoCompleteRunning = false;
      _autoCompletePromptCtrl.clear();
    });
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

  // ----------------- PLACEHOLDER FUNCTIONS (to be implemented elsewhere) -----------------

  // Future<void> navigateToFeaturePlanningDetail(FeatureItem feature) async {
  //   // TODO: Implement navigation to a dedicated Feature Planning Detail page.
  //   // Accept the FeatureItem, push a new route, and provide planning tools.
  //   throw UnimplementedError('navigateToFeaturePlanningDetail is not implemented.');
  // }

  Future<void> navigateToFeaturePlanningDetail(FeatureItem feature) async {
    // Lightweight, inline detail page to avoid additional files for the prototype
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) {
          return Scaffold(
            appBar: AppBar(
              title: Text('Feature: ${feature.name}'),
              actions: [
                Padding(
                  padding: const EdgeInsets.only(right: 8.0),
                  child: Chip(
                    avatar: Icon(
                      feature.isCore ? Icons.star : Icons.radio_button_unchecked,
                      size: 16,
                      color: Theme.of(ctx).colorScheme.primary,
                    ),
                    label: Text(feature.isCore ? 'Core' : 'Secondary'),
                  ),
                ),
              ],
            ),
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  'Overview',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  feature.description,
                  style: Theme.of(ctx).textTheme.bodyLarge,
                ),
                const Divider(height: 32),
                Text('Planning', style: Theme.of(ctx).textTheme.titleLarge),
                const SizedBox(height: 8),
                _SectionCard(
                  title: 'Requirements',
                  hint: 'Capture functional and non-functional requirements for this feature.',
                  onAddPressed: () => ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(content: Text('Adding requirements is coming soon.')),
                  ),
                ),
                const SizedBox(height: 12),
                _SectionCard(
                  title: 'Acceptance Criteria',
                  hint: 'Define “done” with clear, testable statements.',
                  onAddPressed: () => ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(content: Text('Adding acceptance criteria is coming soon.')),
                  ),
                ),
                const SizedBox(height: 12),
                _SectionCard(
                  title: 'Dependencies',
                  hint: 'List upstream/downstream work and service integrations.',
                  onAddPressed: () => ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(content: Text('Adding dependencies is coming soon.')),
                  ),
                ),
                const SizedBox(height: 12),
                _SectionCard(
                  title: 'Estimates',
                  hint: 'Provide rough estimates or story points for planning.',
                  onAddPressed: () => ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(content: Text('Adding estimates is coming soon.')),
                  ),
                ),
                const SizedBox(height: 24),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: () => ScaffoldMessenger.of(ctx).showSnackBar(
                      const SnackBar(content: Text('Creating tickets is coming soon.')),
                    ),
                    icon: const Icon(Icons.playlist_add_check_outlined),
                    label: const Text('Create tickets (soon)'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  // Future<UpdateResult> updateProject({
  //   required String prompt,
  //   required String existingDescription,
  //   required List<FeatureItem> features,
  // }) async {
  //   // TODO: Wire this to the real AI function that updates the project description and features.
  //   // This should call your AI backend/service and return an UpdateResult.
  //   throw UnimplementedError('updateProject AI integration is not implemented.');
  // }

  // Future<RatingResult> rateProject({
  //   required String description,
  //   required List<FeatureItem> features,
  // }) async {
  //   // TODO: Wire this to the real AI rating function to compute score, reasoning, and guidance.
  //   throw UnimplementedError('rateProject AI integration is not implemented.');
  // }

  // Future<UpdateResult> autoCompleteProject({
  //   required String? prompt,
  //   required String description,
  //   required List<FeatureItem> features,
  //   required RatingResult? rating,
  // }) async {
  //   // TODO: Wire this to the real AI auto-complete function which may run web search and propose updates.
  //   throw UnimplementedError('autoCompleteProject AI integration is not implemented.');
  // }

  Future<UpdateResult> updateProject({
    required String prompt,
    required String existingDescription,
    required List<FeatureItem> features,
  }) async {
    String stripMarkdown(String input) {
      // Simple markdown stripping for prototype purposes
      var text = input
          .replaceAll(RegExp(r"```[\s\S]*?```", multiLine: true), ' ') // code fences
          .replaceAll(RegExp(r"`([^`]*)`"), r"$1") // inline code
          .replaceAll(RegExp(r"^\s{0,3}#{1,6}\s+", multiLine: true), '') // headings
          .replaceAll(RegExp(r"\*\*|__|\*|_"), '') // emphasis
          .replaceAll(RegExp(r"^>\s?", multiLine: true), '') // blockquotes
          .replaceAll(RegExp(r"^\s*[-+*]\s+", multiLine: true), '• ') // unordered lists
          .replaceAll(RegExp(r"^\s*\d+\.\s+", multiLine: true), '• '); // ordered lists
      text = text.replaceAll(RegExp(r"\n{3,}"), '\n\n');
      return text.trim();
    }

    List<FeatureItem> dedupeByName(List<FeatureItem> list) {
      final map = <String, FeatureItem>{};
      for (final f in list) {
        final key = f.name.trim().toLowerCase().replaceAll(RegExp(r"\s+"), ' ');
        if (!map.containsKey(key)) {
          map[key] = f;
        } else {
          final existing = map[key]!;
          // Prefer core; else prefer longer description
          final preferred = (f.isCore && !existing.isCore)
              ? f
              : (!f.isCore && existing.isCore)
                  ? existing
                  : (f.description.length >= existing.description.length ? f : existing);
          map[key] = preferred;
        }
      }
      return map.values.toList();
    }

    try {
      final safePrompt = prompt.trim();
      final safeDesc = stripMarkdown(existingDescription).substring(
        0,
        min(2000, stripMarkdown(existingDescription).length),
      );

      // Prototype: call the simulator with timeout and sanitize outputs
      final raw = await simulateUpdateProject(
        prompt: safePrompt,
        existingDescription: safeDesc,
        existingFeatures: features,
      ).timeout(const Duration(seconds: 30));

      final updatedDescription = stripMarkdown(raw.updatedDescription).replaceAll(RegExp(r"\s+"), ' ').trim();

      final updatedFeatures = dedupeByName(
        raw.updatedFeatures
            .map((f) => f.copyWith(
                  name: f.name.trim(),
                  description: stripMarkdown(f.description).trim(),
                  isCore: f.isCore,
                ))
            .where((f) => f.name.isNotEmpty)
            .toList(),
      );

      // Ensure we keep at least one core feature
      final hasCore = updatedFeatures.any((f) => f.isCore);
      if (!hasCore && updatedFeatures.isNotEmpty) {
        updatedFeatures.first = updatedFeatures.first.copyWith(isCore: true);
      }

      return UpdateResult(
        updatedDescription: updatedDescription.isEmpty ? safeDesc : updatedDescription,
        updatedFeatures: updatedFeatures.isEmpty ? List<FeatureItem>.from(features) : updatedFeatures,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update project. Using previous content. ($e)')),
        );
      }
      return UpdateResult(
        updatedDescription: existingDescription,
        updatedFeatures: List<FeatureItem>.from(features),
      );
    }
  }

  Future<RatingResult> rateProject({
    required String description,
    required List<FeatureItem> features,
  }) async {
    String sanitize(String input) => input.replaceAll(RegExp(r"\s+"), ' ').trim();

    try {
      final res = await simulateRatePlanning(
        description: description,
        features: features,
      ).timeout(const Duration(seconds: 20));

      double clampScore(double v) => v.clamp(0.0, 10.0);

      final score = double.parse(clampScore(res.score).toStringAsFixed(1));
      final reasoning = sanitize(res.reasoning);
      final guidance = sanitize(res.guidance);

      return RatingResult(
        score: score,
        reasoning: reasoning.isEmpty ? 'Automated assessment completed.' : reasoning,
        guidance: guidance.isEmpty ? 'Add measurable success metrics and clarify ownership.' : guidance,
        timestamp: DateTime.now(),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Rating failed. Showing a basic heuristic instead. ($e)')),
        );
      }
      // Basic fallback heuristic
      final clarityScore = min(10.0, 5 + description.length / 140);
      final coverageScore = min(10.0, 4 + features.length * 1.2);
      final score = double.parse(((clarityScore * 0.6) + (coverageScore * 0.4)).toStringAsFixed(1));
      return RatingResult(
        score: score,
        reasoning: 'Fallback: estimated from description length and feature count.',
        guidance: score >= 8.0
            ? 'Strong plan. Refine acceptance criteria and delivery milestones.'
            : 'Add measurable success metrics and clarify ownership for each core feature.',
        timestamp: DateTime.now(),
      );
    }
  }

  Future<UpdateResult> autoCompleteProject({
    required String? prompt,
    required String description,
    required List<FeatureItem> features,
    required RatingResult? rating,
  }) async {
    String stripMarkdown(String input) {
      var text = input
          .replaceAll(RegExp(r"```[\s\S]*?```", multiLine: true), ' ')
          .replaceAll(RegExp(r"`([^`]*)`"), r"$1")
          .replaceAll(RegExp(r"^\s{0,3}#{1,6}\s+", multiLine: true), '')
          .replaceAll(RegExp(r"\*\*|__|\*|_"), '')
          .replaceAll(RegExp(r"^>\s?", multiLine: true), '')
          .replaceAll(RegExp(r"^\s*[-+*]\s+", multiLine: true), '• ')
          .replaceAll(RegExp(r"^\s*\d+\.\s+", multiLine: true), '• ');
      text = text.replaceAll(RegExp(r"\n{3,}"), '\n\n');
      return text.trim();
    }

    List<FeatureItem> dedupeByName(List<FeatureItem> list) {
      final map = <String, FeatureItem>{};
      for (final f in list) {
        final key = f.name.trim().toLowerCase().replaceAll(RegExp(r"\s+"), ' ');
        if (!map.containsKey(key)) {
          map[key] = f;
        } else {
          final existing = map[key]!;
          final preferred = (f.isCore && !existing.isCore)
              ? f
              : (!f.isCore && existing.isCore)
                  ? existing
                  : (f.description.length >= existing.description.length ? f : existing);
          map[key] = preferred;
        }
      }
      return map.values.toList();
    }

    try {
      final raw = await simulateAutoComplete(
        prompt: (prompt ?? '').trim().isEmpty ? null : (prompt ?? '').trim(),
        description: description,
        features: features,
        rating: rating,
      ).timeout(const Duration(seconds: 45));

      final sanitizedDesc = stripMarkdown(raw.updatedDescription).replaceAll(RegExp(r"\s+"), ' ').trim();

      // Merge returned features and ensure there are no duplicates by name
      final merged = dedupeByName(
        raw.updatedFeatures
            .map((f) => f.copyWith(
                  name: f.name.trim(),
                  description: stripMarkdown(f.description).trim(),
                ))
            .where((f) => f.name.isNotEmpty)
            .toList(),
      );

      // Keep a balanced split: ensure at least 1 core and at least 1 secondary when possible
      final hasCore = merged.any((f) => f.isCore);
      final hasSecondary = merged.any((f) => !f.isCore);
      if (!hasCore && merged.isNotEmpty) {
        merged.first = merged.first.copyWith(isCore: true);
      }
      if (!hasSecondary && merged.length > 1) {
        merged.last = merged.last.copyWith(isCore: false);
      }

      return UpdateResult(
        updatedDescription: sanitizedDesc.isEmpty ? stripMarkdown(description) : sanitizedDesc,
        updatedFeatures: merged.isEmpty ? List<FeatureItem>.from(features) : merged,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Auto-complete failed. Using original plan. ($e)')),
        );
      }
      return UpdateResult(
        updatedDescription: description,
        updatedFeatures: List<FeatureItem>.from(features),
      );
    }
  }

  // ----------------- MOCKED IMPLEMENTATIONS (prototype behavior) -----------------
  // Mocked content is used below to keep this page functional without external services.

  Future<UpdateResult> simulateUpdateProject({
    required String prompt,
    required String existingDescription,
    required List<FeatureItem> existingFeatures,
  }) async {
    // MOCK: simulate latency and simple transformation
    await Future.delayed(const Duration(seconds: 2));

    final rand = Random();
    final strengthen = [
      'tighten MVP scope',
      'clarify success metrics',
      'improve onboarding',
      'optimize performance',
      'streamline collaboration',
    ]..shuffle(rand);

    final updatedDescription =
        '${existingDescription.trim()}\n\nUpdate: Focus to ${strengthen.take(2).join(' and ')}. ${prompt.isNotEmpty ? 'Prompt aligned: $prompt.' : ''}'
            .trim();

    // Slightly tweak features
    final updatedFeatures = existingFeatures.map((f) {
      final extra =
          rand.nextBool() && f.description.length < 140 ? ' Emphasize usability and resilience.' : '';
      return f.copyWith(description: f.description + extra);
    }).toList();

    // Maybe add one suggestion
    if (rand.nextBool()) {
      updatedFeatures.add(FeatureItem(
        id: _id(),
        name: 'Metrics & Insights',
        description: 'Dashboards to monitor adoption, retention, and delivery cadence.',
        isCore: false,
      ));
    }

    return UpdateResult(updatedDescription: updatedDescription, updatedFeatures: updatedFeatures);
  }

  Future<RatingResult> simulateRatePlanning({
    required String description,
    required List<FeatureItem> features,
  }) async {
    await Future.delayed(const Duration(seconds: 1));

    final clarityScore = min(10.0, 5 + description.length / 120);
    final coverageScore = min(10.0, 4 + features.length * 1.2);
    final score = double.parse(((clarityScore * 0.6) + (coverageScore * 0.4)).toStringAsFixed(1));

    final reasoning = 'Assessed clarity of description and coverage of features. ';
    final guidance = score >= 8
        ? 'Strong plan. Refine acceptance criteria and delivery milestones.'
        : 'Add measurable success metrics and clarify ownership for each core feature.';

    return RatingResult(score: score, reasoning: reasoning, guidance: guidance, timestamp: DateTime.now());
  }

  Future<UpdateResult> simulateAutoComplete({
    required String? prompt,
    required String description,
    required List<FeatureItem> features,
    required RatingResult? rating,
  }) async {
    // MOCK: simulate web search + synthesis
    await Future.delayed(const Duration(seconds: 3));

    final suggestions = [
      'accessibility (WCAG 2.2)',
      'offline-first patterns',
      'role-based access control',
      'error budgets and SLOs',
      'keyboard navigation & shortcuts',
      'export/import flows',
    ];

    suggestions.shuffle();

    final updatedDesc =
        '${description.trim()}\n\nAuto-complete: Incorporated ${suggestions.take(2).join(' & ')}.' +
            (prompt != null && prompt.isNotEmpty ? ' Prompt: $prompt.' : '') +
            (rating != null ? ' Considered rating ${rating.score.toStringAsFixed(1)}/10.' : '');

    final updatedFeatures = [
      ...features.map((f) => f.copyWith()),
      FeatureItem(
        id: _id(),
        name: 'A11y Enhancements',
        description: 'Implement focus management, ARIA labels, and contrast checks.',
        isCore: false,
      ),
    ];

    return UpdateResult(updatedDescription: updatedDesc, updatedFeatures: updatedFeatures);
  }

  // ----------------- Helpers & Models -----------------

  static String _id() => DateTime.now().microsecondsSinceEpoch.toString();

  static String _timeAgo(DateTime time) {
    final diff = DateTime.now().difference(time);
    if (diff.inSeconds < 60) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24) return '${diff.inHours} h ago';
    return '${diff.inDays} d ago';
  }
}

// Data classes
enum ProposalType { updateProject, autoComplete }

class FeatureItem {
  final String id;
  final String name;
  final String description;
  final bool isCore;
  const FeatureItem({
    required this.id,
    required this.name,
    required this.description,
    required this.isCore,
  });

  FeatureItem copyWith({
    String? id,
    String? name,
    String? description,
    bool? isCore,
  }) {
    return FeatureItem(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      isCore: isCore ?? this.isCore,
    );
  }
}

class Proposal {
  final String id;
  final ProposalType type;
  final String proposedDescription;
  final List<FeatureItem> proposedFeatures;
  final DateTime createdAt;
  final String? fromPrompt;

  Proposal({
    required this.id,
    required this.type,
    required this.proposedDescription,
    required this.proposedFeatures,
    required this.createdAt,
    this.fromPrompt,
  });
}

class RatingResult {
  final double score;
  final String reasoning;
  final String guidance;
  final DateTime timestamp;

  RatingResult({
    required this.score,
    required this.reasoning,
    required this.guidance,
    required this.timestamp,
  });
}

class UpdateResult {
  final String updatedDescription;
  final List<FeatureItem> updatedFeatures;
  UpdateResult({
    required this.updatedDescription,
    required this.updatedFeatures,
  });
}

// Helper UI widget used by navigateToFeaturePlanningDetail's inline page
class _SectionCard extends StatelessWidget {
  final String title;
  final String hint;
  final VoidCallback onAddPressed;
  const _SectionCard({required this.title, required this.hint, required this.onAddPressed});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(title, style: theme.textTheme.titleMedium),
                const Spacer(),
                OutlinedButton.icon(
                  onPressed: onAddPressed,
                  icon: const Icon(Icons.add),
                  label: const Text('Add'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(hint, style: theme.textTheme.bodyMedium?.copyWith(color: theme.hintColor)),
          ],
        ),
      ),
    );
  }
}

/*
INSTRUCTIONS FOR ANOTHER AI (Implementation Guide)

Goal: Replace mocked logic with real integrations and complete navigation.

Scope to implement:
1) Feature Planning Detail Navigation
   - Function: navigateToFeaturePlanningDetail(FeatureItem feature)
   - Expected behavior: Push a new route to a Feature Planning Detail page.
   - You may create a separate page/file in the app that accepts FeatureItem and provides planning tools (requirements, acceptance criteria, dependencies, estimates).
   - For now, only implement the navigation here; the detail page can be scaffolded elsewhere.

2) Update Project AI
   - Function: updateProject({prompt, existingDescription, features})
   - Purpose: Call your backend/AI to propose an updated project description and updated features list.
   - Inputs: String prompt, String existingDescription, List<FeatureItem> features.
   - Output: UpdateResult(updatedDescription, updatedFeatures)
   - Notes:
     * Preserve isCore flags when applicable.
     * Validate returned text length and sanitize markdown if present.
     * Consider returning rationale for audit logs (optional enhancement).
   - Integrate into _onUpdateProjectPressed by replacing simulateUpdateProject with updateProject.

3) Rate Planning Progress AI
   - Function: rateProject({description, features})
   - Purpose: Compute score (0.0–10.0), reasoning, and guidance.
   - Output: RatingResult(score, reasoning, guidance, timestamp)
   - Notes:
     * Keep score within [0.0, 10.0].
     * Provide concise reasoning and actionable guidance (1–3 sentences each).
   - Integrate into _onRatePlanningPressed by replacing simulateRatePlanning with rateProject.

4) Auto-Complete AI (with optional web search)
   - Function: autoCompleteProject({prompt, description, features, rating})
   - Purpose: Use current plan + optional prompt + rating insights to propose a more complete plan.
   - Output: UpdateResult(updatedDescription, updatedFeatures)
   - Notes:
     * This is expected to trigger your runWebSearch or similar under the hood.
     * Merge and deduplicate features; avoid duplicating by name.
     * Maintain a balanced core/secondary split and justify changes (optional rationale for logs).
   - Integrate into _onAutoCompletePressed by replacing simulateAutoComplete with autoCompleteProject.

Implementation details & contracts:
- Do not change the widget public API. Only replace calls inside _onUpdateProjectPressed, _onRatePlanningPressed, and _onAutoCompletePressed.
- Ensure all async calls are awaited and errors are handled by showing a SnackBar.
- Consider timeouts (e.g., 30s) for remote calls.
- Validate data before applying to state.
- Keep the Proposal and FeatureItem structures as-is for compatibility.
*/
