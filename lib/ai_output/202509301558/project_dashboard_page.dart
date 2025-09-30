import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

void main() {
  runApp(const ProjectPlanningApp());
}

class ProjectPlanningApp extends StatelessWidget {
  const ProjectPlanningApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Project Planning',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
      ),
      home: const ProjectPlanningPage(),
    );
  }
}

class ProjectPlanningPage extends StatefulWidget {
  const ProjectPlanningPage({super.key});

  @override
  State<ProjectPlanningPage> createState() => _ProjectPlanningPageState();
}

class _ProjectPlanningPageState extends State<ProjectPlanningPage> with TickerProviderStateMixin {
  // Mocked initial project data. // MOCKED DATA
  String coreDescription =
      'Build a cross-platform productivity app focusing on fast note capture, offline-first sync, and real-time collaboration for small teams.';
  String secondaryDescription =
      'Explore AI-assisted summaries, theme customization, and optional calendar integration as nice-to-have enhancements.';

  bool isEditingDescription = false;
  late final TextEditingController _coreDescController;
  late final TextEditingController _secondaryDescController;

  final List<Feature> features = [
    // MOCKED DATA
    Feature(
      id: _newId(),
      name: 'Instant Note Capture',
      description:
          'Quick-create notes from anywhere with a single tap and inline formatting. Supports voice-to-text.',
      isCore: true,
    ),
    Feature(
      id: _newId(),
      name: 'Offline-First Sync',
      description:
          'Edits work without connectivity and merge seamlessly when back online using CRDT-based conflict resolution.',
      isCore: true,
    ),
    Feature(
      id: _newId(),
      name: 'Real-time Collaboration',
      description: 'Share notes with teammates and co-edit with presence cursors and version history.',
      isCore: true,
    ),
    Feature(
      id: _newId(),
      name: 'AI Summaries',
      description:
          'Automatically summarize long notes into actionable highlights with links back to source context.',
      isCore: false,
    ),
    Feature(
      id: _newId(),
      name: 'Themes',
      description: 'Switch between light, dark, and high-contrast themes with custom accent colors.',
      isCore: false,
    ),
    Feature(
      id: _newId(),
      name: 'Calendar Integration',
      description: 'Optional integration to attach notes to events and view related content in agenda.',
      isCore: false,
    ),
  ];

  // Add feature controls
  final TextEditingController _newFeatureName = TextEditingController();
  final TextEditingController _newFeatureDesc = TextEditingController();
  bool _newFeatureIsCore = true;

  // AI Control Panel states
  bool isRunningUpdate = false;
  bool isRunningRate = false;
  bool isRunningAutoComplete = false;

  final TextEditingController _updatePrompt = TextEditingController();
  final TextEditingController _autoCompletePrompt = TextEditingController();

  // Approval queue for AI proposals
  final List<ApprovalItem> approvals = [];

  // Rating results
  double ratingScore = 0.0;
  String ratingReasoning = 'Not rated yet';
  String ratingGuidance = 'Run "Rate Planning Progress" to get guidance.';

  // Animations
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _coreDescController = TextEditingController(text: coreDescription);
    _secondaryDescController = TextEditingController(text: secondaryDescription);
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
      lowerBound: 0.85,
      upperBound: 1.0,
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _coreDescController.dispose();
    _secondaryDescController.dispose();
    _newFeatureName.dispose();
    _newFeatureDesc.dispose();
    _updatePrompt.dispose();
    _autoCompletePrompt.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isTablet = constraints.maxWidth >= 700 && constraints.maxWidth < 1100;
        final isDesktop = constraints.maxWidth >= 1100;

        return Scaffold(
          appBar: AppBar(
            title: const Text('Project Planning'),
            actions: [
              if (!isDesktop)
                IconButton(
                  tooltip: 'Open AI Panel',
                  onPressed: () => _openAIPanelSheet(context),
                  icon: const Icon(Icons.auto_awesome),
                ),
              Stack(
                alignment: Alignment.center,
                children: [
                  IconButton(
                    tooltip: 'To be approved queue',
                    onPressed: () => _openApprovalsSheet(context),
                    icon: const Icon(Icons.inbox_outlined),
                  ),
                  if (approvals.isNotEmpty)
                    Positioned(
                      right: 10,
                      top: 10,
                      child: ScaleTransition(
                        scale: _pulseController,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primary,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            approvals.length.toString(),
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onPrimary,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
          floatingActionButton: isDesktop
              ? null
              : FloatingActionButton.extended(
                  onPressed: () => _openAddFeatureSheet(context),
                  label: const Text('Add Feature'),
                  icon: const Icon(Icons.add),
                ),
          body: Scrollbar(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              child: isDesktop
                  ? _buildDesktopLayout()
                  : isTablet
                      ? _buildTabletLayout()
                      : _buildMobileLayout(),
            ),
          ),
        );
      },
    );
  }

  // LAYOUTS
  Widget _buildMobileLayout() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ProjectHeader(
            ratingScore: ratingScore,
            ratingReasoning: ratingReasoning,
            ratingGuidance: ratingGuidance,
          ),
          const SizedBox(height: 12),
          _buildDescriptionCard(touchFriendly: true),
          const SizedBox(height: 12),
          _buildFeatureListCard(compact: true),
          const SizedBox(height: 16),
          _buildAIHintTile(
            title: 'Open AI Orchestration Panel',
            onTap: () => _openAIPanelSheet(context),
          ),
          const SizedBox(height: 8),
          _buildAIHintTile(
            title: 'Open To-Be-Approved Queue',
            onTap: () => _openApprovalsSheet(context),
          ),
          const SizedBox(height: 48),
        ],
      ),
    );
  }

  Widget _buildTabletLayout() {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        children: [
          _ProjectHeader(
            ratingScore: ratingScore,
            ratingReasoning: ratingReasoning,
            ratingGuidance: ratingGuidance,
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 5, child: _buildDescriptionCard(touchFriendly: true)),
                const SizedBox(width: 12),
                Expanded(flex: 6, child: _buildFeatureListCard()),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildAIHintTile(
                  title: 'Open AI Orchestration Panel',
                  onTap: () => _openAIPanelSheet(context),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildAIHintTile(
                  title: 'Open To-Be-Approved Queue',
                  onTap: () => _openApprovalsSheet(context),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopLayout() {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 4,
            child: Column(
              children: [
                _ProjectHeader(
                  ratingScore: ratingScore,
                  ratingReasoning: ratingReasoning,
                  ratingGuidance: ratingGuidance,
                ),
                const SizedBox(height: 12),
                _buildDescriptionCard(),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(flex: 5, child: _buildFeatureListCard()),
          const SizedBox(width: 16),
          Expanded(
            flex: 4,
            child: Column(
              children: [
                _buildAIPanelCard(),
                const SizedBox(height: 12),
                _buildApprovalsCard(),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: () => _openAddFeatureDialog(context),
                    icon: const Icon(Icons.add),
                    label: const Text('Add Feature'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // WIDGETS
  Widget _buildDescriptionCard({bool touchFriendly = false}) {
    final theme = Theme.of(context);
    return Card(
      elevation: 1,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.all(touchFriendly ? 16 : 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.description_outlined, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  'Project Description',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                ),
                const Spacer(),
                Tooltip(
                  message: isEditingDescription ? 'Save changes' : 'Edit description',
                  preferBelow: false,
                  child: FilledButton.icon(
                    onPressed: _toggleSaveDescription,
                    icon: Icon(isEditingDescription ? Icons.check : Icons.edit),
                    label: Text(isEditingDescription ? 'Save' : 'Edit'),
                  ),
                ),
                const SizedBox(width: 8),
                if (isEditingDescription)
                  Tooltip(
                    message: 'Cancel editing',
                    child: OutlinedButton.icon(
                      onPressed: _cancelEditDescription,
                      icon: const Icon(Icons.close),
                      label: const Text('Cancel'),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            AnimatedCrossFade(
              duration: const Duration(milliseconds: 250),
              crossFadeState: isEditingDescription ? CrossFadeState.showSecond : CrossFadeState.showFirst,
              firstChild: _DescriptionReadOnly(
                coreDescription: coreDescription,
                secondaryDescription: secondaryDescription,
              ),
              secondChild: _DescriptionEditor(
                coreController: _coreDescController,
                secondaryController: _secondaryDescController,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFeatureListCard({bool compact = false}) {
    final theme = Theme.of(context);
    final core = features.where((f) => f.isCore).toList();
    final secondary = features.where((f) => !f.isCore).toList();

    return Card(
      elevation: 1,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.all(compact ? 12 : 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.featured_play_list_outlined, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  'Features',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                ),
                const Spacer(),
                Tooltip(
                  message: 'Add Feature',
                  child: OutlinedButton.icon(
                    onPressed: () {
                      final isDesktop = MediaQuery.of(context).size.width >= 1100;
                      if (isDesktop) {
                        _openAddFeatureDialog(context);
                      } else {
                        _openAddFeatureSheet(context);
                      }
                    },
                    icon: const Icon(Icons.add),
                    label: const Text('Add'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _FeatureSectionHeader(title: 'Core', color: theme.colorScheme.primary),
            ...core.map((f) => _FeatureTile(
                  feature: f,
                  highlight: true,
                  onTap: () => _onFeatureTap(f),
                  onToggleIsCore: () => _toggleFeatureCore(f),
                  onDelete: () => _deleteFeature(f),
                )),
            if (core.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8.0),
                child: Text(
                  'No core features yet. Add or promote a feature to Core.',
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.hintColor),
                ),
              ),
            const SizedBox(height: 12),
            _FeatureSectionHeader(title: 'Secondary', color: theme.colorScheme.secondary),
            ...secondary.map((f) => _FeatureTile(
                  feature: f,
                  highlight: false,
                  onTap: () => _onFeatureTap(f),
                  onToggleIsCore: () => _toggleFeatureCore(f),
                  onDelete: () => _deleteFeature(f),
                )),
            if (secondary.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8.0),
                child: Text(
                  'No secondary features yet.',
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.hintColor),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildAIPanelCard() {
    final theme = Theme.of(context);
    return Card(
      elevation: 2,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Icon(Icons.auto_awesome, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  'AI Orchestration',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                ),
                const Spacer(),
                Tooltip(
                  message: 'Items waiting for your approval',
                  child: _ApprovalsBadge(count: approvals.length),
                )
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Run AI tasks asynchronously. Results will appear in the Approval Queue.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 16),

            // Update Project
            _AICardSection(
              title: 'Update Project',
              description:
                  'Provide a prompt. AI updates the core/secondary description and feature list. Result will require approval.',
              busy: isRunningUpdate,
              inputHint: 'e.g. Emphasize onboarding and performance on low-end devices',
              controller: _updatePrompt,
              actionLabel: 'Run Update',
              onRun: () async {
                await _runUpdateProject(_updatePrompt.text);
              },
            ),
            const SizedBox(height: 12),

            // Rate Planning Progress
            _AICardSection(
              title: 'Rate Planning Progress',
              description:
                  'Rates how clear and complete the plan looks. Updates rating, reasoning and guidance. No approval required.',
              busy: isRunningRate,
              showInput: false,
              actionLabel: 'Rate Now',
              onRun: () async {
                await _runRatePlanningProgress();
              },
            ),
            const SizedBox(height: 12),

            // Auto-Complete
            _AICardSection(
              title: 'Auto-Complete',
              description:
                  'Optional prompt + current plan + rating. Runs web search and proposes a more complete draft. Requires approval.',
              busy: isRunningAutoComplete,
              inputHint: 'Optional: e.g. Include accessibility must-haves',
              controller: _autoCompletePrompt,
              actionLabel: 'Auto-Complete',
              onRun: () async {
                await _runAutoComplete(_autoCompletePrompt.text);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildApprovalsCard() {
    final theme = Theme.of(context);
    return Card(
      elevation: 1,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.inbox_outlined, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  'To Be Approved',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                ),
                const Spacer(),
                if (approvals.isNotEmpty)
                  TextButton.icon(
                    onPressed: () => setState(approvals.clear),
                    icon: const Icon(Icons.clear_all),
                    label: const Text('Clear All'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (approvals.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8.0),
                child: Text(
                  'No items yet. Run Update or Auto-Complete to generate proposals.',
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.hintColor),
                ),
              )
            else
              ...approvals.map((a) => _ApprovalTile(
                    item: a,
                    onApprove: () => _approveItem(a),
                    onDiscard: () => _discardItem(a),
                  )),
          ],
        ),
      ),
    );
  }

  Widget _buildAIHintTile({required String title, required VoidCallback onTap}) {
    return Card(
      child: ListTile(
        onTap: onTap,
        leading: const Icon(Icons.auto_awesome),
        title: Text(title),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _ApprovalsBadge(count: approvals.length),
            const Icon(Icons.chevron_right),
          ],
        ),
      ),
    );
  }

  // ACTIONS
  void _toggleSaveDescription() {
    if (!isEditingDescription) {
      setState(() => isEditingDescription = true);
      return;
    }

    // Save changes
    setState(() {
      coreDescription = _coreDescController.text.trim();
      secondaryDescription = _secondaryDescController.text.trim();
      isEditingDescription = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Description updated.')),
    );
  }

  void _cancelEditDescription() {
    setState(() {
      _coreDescController.text = coreDescription;
      _secondaryDescController.text = secondaryDescription;
      isEditingDescription = false;
    });
  }

  void _onFeatureTap(Feature feature) async {
    try {
      await navigateToFeaturePlanningDetail(
          feature); // TODO: Implement real navigation to detail page elsewhere.
    } on UnimplementedError catch (_) {
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Coming soon'),
          content: const Text(
            'Feature planning detail page is not implemented in this prototype. Integrate it later.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('OK')),
          ],
        ),
      );
    }
  }

  void _toggleFeatureCore(Feature feature) {
    setState(() => feature.isCore = !feature.isCore);
  }

  void _deleteFeature(Feature feature) {
    setState(() => features.removeWhere((f) => f.id == feature.id));
  }

  Future<void> _openAddFeatureSheet(BuildContext context) async {
    _newFeatureName.clear();
    _newFeatureDesc.clear();
    _newFeatureIsCore = true;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
          top: 16,
          left: 16,
          right: 16,
        ),
        child: _AddFeatureForm(
          nameController: _newFeatureName,
          descController: _newFeatureDesc,
          isCore: _newFeatureIsCore,
          onCoreChanged: (v) => _newFeatureIsCore = v,
          onSubmit: _submitNewFeature,
        ),
      ),
    );
  }

  Future<void> _openAddFeatureDialog(BuildContext context) async {
    _newFeatureName.clear();
    _newFeatureDesc.clear();
    _newFeatureIsCore = true;
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Feature'),
        content: _AddFeatureForm(
          nameController: _newFeatureName,
          descController: _newFeatureDesc,
          isCore: _newFeatureIsCore,
          onCoreChanged: (v) => _newFeatureIsCore = v,
          onSubmit: _submitNewFeature,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
          FilledButton.icon(
            onPressed: () => _submitNewFeature(ctx),
            icon: const Icon(Icons.save),
            label: const Text('Add'),
          )
        ],
      ),
    );
  }

  void _submitNewFeature(BuildContext context) {
    final name = _newFeatureName.text.trim();
    final desc = _newFeatureDesc.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please provide a feature name.')),
      );
      return;
    }
    setState(() {
      features.add(Feature(
        id: _newId(),
        name: name,
        description: desc,
        isCore: _newFeatureIsCore,
      ));
    });
    Navigator.of(context).maybePop();
  }

  void _openAIPanelSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (ctx, scrollController) => SingleChildScrollView(
          controller: scrollController,
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: _buildAIPanelCard(),
          ),
        ),
      ),
    );
  }

  void _openApprovalsSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(16.0),
        child: SafeArea(child: _buildApprovalsCard()),
      ),
    );
  }

  // AI RUNNERS (mocked implementations)
  Future<void> _runUpdateProject(String prompt) async {
    setState(() => isRunningUpdate = true);
    try {
      // MOCKED AI CALL
      final result = await aiUpdateProject(
        prompt: prompt,
        coreDescription: coreDescription,
        secondaryDescription: secondaryDescription,
        features: List<Feature>.from(features.map((e) => e.copy())),
      );
      setState(() => approvals.add(result.toApprovalItem()));
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Update proposal added to approvals.')));
      }
    } catch (e) {
      _showError('Update failed: $e');
    } finally {
      setState(() => isRunningUpdate = false);
    }
  }

  Future<void> _runRatePlanningProgress() async {
    setState(() => isRunningRate = true);
    try {
      // MOCKED AI CALL
      final result = await aiRatePlanningProgress(
        coreDescription: coreDescription,
        secondaryDescription: secondaryDescription,
        features: features,
      );
      setState(() {
        ratingScore = result.score;
        ratingReasoning = result.reasoning;
        ratingGuidance = result.guidance;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Rating updated.')),
        );
      }
    } catch (e) {
      _showError('Rating failed: $e');
    } finally {
      setState(() => isRunningRate = false);
    }
  }

  Future<void> _runAutoComplete(String prompt) async {
    setState(() => isRunningAutoComplete = true);
    try {
      // MOCKED AI CALL
      final result = await aiAutoComplete(
        prompt: prompt,
        coreDescription: coreDescription,
        secondaryDescription: secondaryDescription,
        features: List<Feature>.from(features.map((e) => e.copy())),
        rating: ratingScore,
        reasoning: ratingReasoning,
        guidance: ratingGuidance,
      );
      setState(() => approvals.add(result.toApprovalItem()));
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Auto-complete proposal added to approvals.')));
      }
    } catch (e) {
      _showError('Auto-Complete failed: $e');
    } finally {
      setState(() => isRunningAutoComplete = false);
    }
  }

  // Approval processing
  void _approveItem(ApprovalItem item) {
    setState(() {
      coreDescription = item.proposedCoreDescription;
      secondaryDescription = item.proposedSecondaryDescription;
      _coreDescController.text = coreDescription;
      _secondaryDescController.text = secondaryDescription;
      features
        ..clear()
        ..addAll(item.proposedFeatures);
      approvals.removeWhere((a) => a.id == item.id);
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Changes approved and applied.')),
    );
  }

  void _discardItem(ApprovalItem item) {
    setState(() => approvals.removeWhere((a) => a.id == item.id));
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }
}

// MODELS
class Feature {
  final String id;
  String name;
  String description;
  bool isCore;

  Feature({required this.id, required this.name, required this.description, required this.isCore});

  Feature copy() => Feature(id: id, name: name, description: description, isCore: isCore);
}

enum ApprovalType { updateProject, autoComplete }

class ApprovalItem {
  final String id;
  final ApprovalType type;
  final String sourceTitle;
  final String proposedCoreDescription;
  final String proposedSecondaryDescription;
  final List<Feature> proposedFeatures;
  final DateTime createdAt;

  ApprovalItem({
    required this.id,
    required this.type,
    required this.sourceTitle,
    required this.proposedCoreDescription,
    required this.proposedSecondaryDescription,
    required this.proposedFeatures,
    required this.createdAt,
  });
}

class UpdateProjectResult {
  final String newCoreDescription;
  final String newSecondaryDescription;
  final List<Feature> newFeatures;
  final String origin;
  UpdateProjectResult({
    required this.newCoreDescription,
    required this.newSecondaryDescription,
    required this.newFeatures,
    required this.origin,
  });
  ApprovalItem toApprovalItem() => ApprovalItem(
        id: _newId(),
        type: ApprovalType.updateProject,
        sourceTitle: 'Update Project: $origin',
        proposedCoreDescription: newCoreDescription,
        proposedSecondaryDescription: newSecondaryDescription,
        proposedFeatures: newFeatures,
        createdAt: DateTime.now(),
      );
}

class AutoCompleteResult {
  final String newCoreDescription;
  final String newSecondaryDescription;
  final List<Feature> newFeatures;
  final String origin;
  AutoCompleteResult({
    required this.newCoreDescription,
    required this.newSecondaryDescription,
    required this.newFeatures,
    required this.origin,
  });
  ApprovalItem toApprovalItem() => ApprovalItem(
        id: _newId(),
        type: ApprovalType.autoComplete,
        sourceTitle: 'Auto-Complete: $origin',
        proposedCoreDescription: newCoreDescription,
        proposedSecondaryDescription: newSecondaryDescription,
        proposedFeatures: newFeatures,
        createdAt: DateTime.now(),
      );
}

class RatingResult {
  final double score; // 0.0 to 10.0
  final String reasoning;
  final String guidance;
  RatingResult({required this.score, required this.reasoning, required this.guidance});
}

String _newId() => DateTime.now().microsecondsSinceEpoch.toString() + Random().nextInt(999).toString();

// WIDGET PARTS
class _DescriptionReadOnly extends StatelessWidget {
  final String coreDescription;
  final String secondaryDescription;
  const _DescriptionReadOnly({required this.coreDescription, required this.secondaryDescription});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _PillLabel(text: 'Core', color: theme.colorScheme.primary),
        const SizedBox(height: 6),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: theme.colorScheme.primaryContainer.withOpacity(.4),
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.all(12),
          child: Text(
            coreDescription,
            style: theme.textTheme.bodyLarge?.copyWith(height: 1.3),
          ),
        ),
        const SizedBox(height: 14),
        _PillLabel(text: 'Secondary', color: theme.colorScheme.secondary),
        const SizedBox(height: 6),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: theme.colorScheme.secondaryContainer.withOpacity(.35),
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.all(12),
          child: Text(
            secondaryDescription.isEmpty ? '—' : secondaryDescription,
            style: theme.textTheme.bodyMedium?.copyWith(height: 1.3),
          ),
        ),
      ],
    );
  }
}

class _DescriptionEditor extends StatelessWidget {
  final TextEditingController coreController;
  final TextEditingController secondaryController;
  const _DescriptionEditor({required this.coreController, required this.secondaryController});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _PillLabel(text: 'Core', color: theme.colorScheme.primary),
        const SizedBox(height: 6),
        TextField(
          controller: coreController,
          maxLines: 6,
          minLines: 3,
          decoration: const InputDecoration(
              filled: true,
              hintText: 'Primary focus of the project... (what success means, constraints, must-haves)'),
        ),
        const SizedBox(height: 12),
        _PillLabel(text: 'Secondary', color: theme.colorScheme.secondary),
        const SizedBox(height: 6),
        TextField(
          controller: secondaryController,
          maxLines: 4,
          minLines: 2,
          decoration:
              const InputDecoration(filled: true, hintText: 'Nice-to-haves, explorations, future scope...'),
        ),
      ],
    );
  }
}

class _FeatureTile extends StatelessWidget {
  final Feature feature;
  final bool highlight;
  final VoidCallback onTap;
  final VoidCallback onToggleIsCore;
  final VoidCallback onDelete;

  const _FeatureTile({
    required this.feature,
    required this.highlight,
    required this.onTap,
    required this.onToggleIsCore,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      elevation: highlight ? 2 : 0,
      shape: RoundedRectangleBorder(
        side: BorderSide(
          color: highlight ? theme.colorScheme.primary.withOpacity(.35) : theme.dividerColor,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 8,
                height: 48,
                decoration: BoxDecoration(
                  color:
                      (highlight ? theme.colorScheme.primary : theme.colorScheme.secondary).withOpacity(.85),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            feature.name,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: highlight ? FontWeight.w700 : FontWeight.w600,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        _PillLabel(
                          text: highlight ? 'Core' : 'Secondary',
                          color: highlight ? theme.colorScheme.primary : theme.colorScheme.secondary,
                          dense: true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      feature.description.isEmpty ? '—' : feature.description,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: feature.isCore ? 'Move to Secondary' : 'Promote to Core',
                    onPressed: onToggleIsCore,
                    icon: Icon(
                      feature.isCore ? Icons.star_outline : Icons.star,
                      color: feature.isCore ? theme.colorScheme.secondary : theme.colorScheme.primary,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Delete',
                    onPressed: onDelete,
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
              )
            ],
          ),
        ),
      ),
    );
  }
}

class _FeatureSectionHeader extends StatelessWidget {
  final String title;
  final Color color;
  const _FeatureSectionHeader({required this.title, required this.color});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: Row(
        children: [
          Icon(Icons.circle, color: color, size: 10),
          const SizedBox(width: 8),
          Text(
            title,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(width: 8),
          Expanded(child: Divider(color: color.withOpacity(.3))),
        ],
      ),
    );
  }
}

class _PillLabel extends StatelessWidget {
  final String text;
  final Color color;
  final bool dense;
  const _PillLabel({required this.text, required this.color, this.dense = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: dense ? 8 : 10, vertical: dense ? 2 : 4),
      decoration: BoxDecoration(
        color: color.withOpacity(.12),
        border: Border.all(color: color.withOpacity(.5)),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
              letterSpacing: .2,
            ),
      ),
    );
  }
}

class _AICardSection extends StatelessWidget {
  final String title;
  final String description;
  final bool busy;
  final String? inputHint;
  final TextEditingController? controller;
  final bool showInput;
  final String actionLabel;
  final VoidCallback onRun;

  const _AICardSection({
    required this.title,
    required this.description,
    required this.busy,
    this.inputHint,
    this.controller,
    this.showInput = true,
    required this.actionLabel,
    required this.onRun,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeInOut,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: theme.dividerColor),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(description, style: theme.textTheme.bodySmall),
          if (showInput) ...[
            const SizedBox(height: 10),
            TextField(
              controller: controller,
              minLines: 1,
              maxLines: 3,
              enabled: !busy,
              decoration: InputDecoration(
                hintText: inputHint,
                prefixIcon: const Icon(Icons.tips_and_updates_outlined),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              FilledButton.icon(
                onPressed: busy ? null : onRun,
                icon: busy
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: theme.colorScheme.onPrimary,
                        ),
                      )
                    : const Icon(Icons.play_arrow_rounded),
                label: Text(actionLabel),
              ),
            ],
          )
        ],
      ),
    );
  }
}

class _ApprovalsBadge extends StatelessWidget {
  final int count;
  const _ApprovalsBadge({required this.count});

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: count > 0 ? color : Colors.transparent,
        borderRadius: BorderRadius.circular(99),
        border: count == 0 ? Border.all(color: Theme.of(context).dividerColor) : null,
      ),
      child: Text(
        '$count',
        style: TextStyle(
          color: count > 0 ? Theme.of(context).colorScheme.onPrimary : Theme.of(context).hintColor,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }
}

class _ApprovalTile extends StatefulWidget {
  final ApprovalItem item;
  final VoidCallback onApprove;
  final VoidCallback onDiscard;
  const _ApprovalTile({required this.item, required this.onApprove, required this.onDiscard});

  @override
  State<_ApprovalTile> createState() => _ApprovalTileState();
}

class _ApprovalTileState extends State<_ApprovalTile> {
  bool expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subtitle =
        widget.item.type == ApprovalType.updateProject ? 'Update Project Proposal' : 'Auto-Complete Proposal';
    final coreCount = widget.item.proposedFeatures.where((f) => f.isCore).length;
    final secCount = widget.item.proposedFeatures.where((f) => !f.isCore).length;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        border: Border.all(color: theme.dividerColor),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          ListTile(
            onTap: () => setState(() => expanded = !expanded),
            title: Text(widget.item.sourceTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text('$subtitle • ${coreCount} core, ${secCount} secondary features'),
            trailing: Icon(expanded ? Icons.expand_less : Icons.expand_more),
          ),
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 200),
            crossFadeState: expanded ? CrossFadeState.showSecond : CrossFadeState.showFirst,
            firstChild: const SizedBox.shrink(),
            secondChild: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Core Description', style: theme.textTheme.labelMedium),
                  const SizedBox(height: 4),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer.withOpacity(.35),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(widget.item.proposedCoreDescription),
                  ),
                  const SizedBox(height: 8),
                  Text('Secondary Description', style: theme.textTheme.labelMedium),
                  const SizedBox(height: 4),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.secondaryContainer.withOpacity(.3),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(widget.item.proposedSecondaryDescription.isEmpty
                        ? '—'
                        : widget.item.proposedSecondaryDescription),
                  ),
                  const SizedBox(height: 8),
                  Text('Features Preview', style: theme.textTheme.labelMedium),
                  const SizedBox(height: 4),
                  ...widget.item.proposedFeatures.take(6).map((f) => Row(
                        children: [
                          Icon(Icons.circle,
                              size: 8,
                              color: f.isCore ? theme.colorScheme.primary : theme.colorScheme.secondary),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              f.name,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium
                                  ?.copyWith(fontWeight: f.isCore ? FontWeight.w600 : FontWeight.w400),
                            ),
                          ),
                        ],
                      )),
                  if (widget.item.proposedFeatures.length > 6)
                    Padding(
                      padding: const EdgeInsets.only(top: 4.0),
                      child: Text('+ ${widget.item.proposedFeatures.length - 6} more...'),
                    ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      FilledButton.icon(
                        onPressed: widget.onApprove,
                        icon: const Icon(Icons.check),
                        label: const Text('Approve'),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: widget.onDiscard,
                        icon: const Icon(Icons.close),
                        label: const Text('Discard'),
                      ),
                    ],
                  )
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AddFeatureForm extends StatelessWidget {
  final TextEditingController nameController;
  final TextEditingController descController;
  final bool isCore;
  final ValueChanged<bool> onCoreChanged;
  final void Function(BuildContext) onSubmit;

  const _AddFeatureForm({
    required this.nameController,
    required this.descController,
    required this.isCore,
    required this.onCoreChanged,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: nameController,
          decoration: const InputDecoration(labelText: 'Feature name', hintText: 'e.g. Instant Note Capture'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: descController,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(
            labelText: 'Optional description',
            hintText: 'A short 1–2 sentence description',
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            const Text('Mark as Core'),
            const SizedBox(width: 8),
            Switch(value: isCore, onChanged: onCoreChanged),
            const Spacer(),
            FilledButton.icon(
              onPressed: () => onSubmit(context),
              icon: const Icon(Icons.add),
              label: const Text('Add Feature'),
            )
          ],
        )
      ],
    );
  }
}

class _ProjectHeader extends StatelessWidget {
  final double ratingScore;
  final String ratingReasoning;
  final String ratingGuidance;
  const _ProjectHeader({
    required this.ratingScore,
    required this.ratingReasoning,
    required this.ratingGuidance,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = ratingScore >= 8
        ? Colors.green
        : ratingScore >= 5
            ? Colors.orange
            : Colors.red;

    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.assessment_outlined),
                const SizedBox(width: 8),
                Text('Planning Health', style: theme.textTheme.titleMedium),
                const Spacer(),
                Tooltip(
                  message: 'Score 0–10 based on clarity and completeness',
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: color.withOpacity(.1),
                      border: Border.all(color: color.withOpacity(.4)),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      ratingScore.toStringAsFixed(1),
                      style: theme.textTheme.titleSmall?.copyWith(color: color, fontWeight: FontWeight.w800),
                    ),
                  ),
                )
              ],
            ),
            const SizedBox(height: 10),
            LinearProgressIndicator(
              minHeight: 8,
              value: (ratingScore / 10).clamp(0.0, 1.0),
              color: color,
              backgroundColor: theme.colorScheme.surfaceVariant,
              borderRadius: BorderRadius.circular(99),
            ),
            const SizedBox(height: 12),
            Text('Reasoning', style: theme.textTheme.labelMedium),
            Text(ratingReasoning, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 8),
            Text('Guidance', style: theme.textTheme.labelMedium),
            Text(ratingGuidance, style: theme.textTheme.bodyMedium),
          ],
        ),
      ),
    );
  }
}

// PLACEHOLDER NAVIGATION (throws by design to keep prototype intact)
Future<void> navigateToFeaturePlanningDetail(Feature feature) async {
  // TODO: Implement navigation to the feature planning detail page elsewhere.
  throw UnimplementedError('Feature planning detail page not implemented.');
}

// MOCKED AI IMPLEMENTATIONS
// These functions simulate latency and return deterministic-but-sensible results for a prototype level. // MOCKED CONTENT
Future<UpdateProjectResult> aiUpdateProject({
  required String prompt,
  required String coreDescription,
  required String secondaryDescription,
  required List<Feature> features,
}) async {
  // TODO: Replace with real AI call: updateProject(prompt, state)
  await Future.delayed(const Duration(seconds: 2));
  final rand = Random(prompt.hashCode ^ coreDescription.hashCode ^ features.length);

  // Slightly adjust core description
  final emphasis = prompt.isEmpty
      ? 'Refined focus on measurable outcomes and onboarding experience.'
      : 'Incorporate prompt intent: "$prompt" while tightening scope and KPIs.';
  final newCore = _mergeSentences(coreDescription, emphasis);
  final newSecondary = _mergeSentences(
      secondaryDescription, 'Track tech debt and allocate time for robustness, QA, and accessibility.');

  // Mutate one or two features
  final mutated = features.map((f) => f.copy()).toList();
  if (mutated.isNotEmpty) {
    final idx = rand.nextInt(mutated.length);
    mutated[idx].description = _mergeSentences(
      mutated[idx].description,
      'Add clear success metrics and performance budget.',
    );
  }
  // Possibly add a new feature
  if (rand.nextBool()) {
    mutated.add(
      Feature(
        id: _newId(),
        name: 'Onboarding Checklist',
        description: 'Guide first-time users through 3 key actions with in-context tips.',
        isCore: true,
      ),
    );
  }

  return UpdateProjectResult(
    newCoreDescription: newCore,
    newSecondaryDescription: newSecondary,
    newFeatures: mutated,
    origin: prompt.isEmpty ? 'No prompt' : prompt,
  );
}

Future<RatingResult> aiRatePlanningProgress({
  required String coreDescription,
  required String secondaryDescription,
  required List<Feature> features,
}) async {
  // TODO: Replace with real AI call: rateProject(state)
  await Future.delayed(const Duration(seconds: 1));

  // Heuristic scoring (mock)
  double score = 3.0;
  if (coreDescription.length > 60) score += 2.0;
  if (secondaryDescription.length > 30) score += 1.0;
  final withDesc = features.where((f) => f.description.trim().isNotEmpty).length;
  if (withDesc >= (features.length * 0.8)) score += 2.0;
  if (features.any((f) => f.isCore) && features.any((f) => !f.isCore)) score += 1.5;
  score = score.clamp(0.0, 10.0);

  final reasoning =
      'Core and secondary are present. ${withDesc}/${features.length} features have descriptions. Scope looks ${(score >= 7) ? 'solid' : 'in progress'}.';
  final guidance = score >= 8
      ? 'Proceed to validation and risk tracking. Define release milestones.'
      : score >= 5
          ? 'Clarify acceptance criteria, edge cases, and performance targets for core features.'
          : 'Tighten core scope, add success metrics, and write descriptions for missing features.';

  return RatingResult(
      score: double.parse(score.toStringAsFixed(1)), reasoning: reasoning, guidance: guidance);
}

Future<AutoCompleteResult> aiAutoComplete({
  required String prompt,
  required String coreDescription,
  required String secondaryDescription,
  required List<Feature> features,
  required double rating,
  required String reasoning,
  required String guidance,
}) async {
  // TODO: Replace with real AI call: autoCompleteProject(prompt, state) with runWebSearch(...) inside.
  await Future.delayed(const Duration(seconds: 3));
  final improvedCore = _mergeSentences(
    coreDescription,
    'Ensure WCAG 2.2 AA basics, and instrument analytics for learnability and retention.',
  );
  final improvedSecondary = _mergeSentences(
    secondaryDescription,
    'Consider export/import pathways and data-portability early.',
  );

  final newList = [...features.map((e) => e.copy())];
  // Add a couple of researched suggestions (mocked)
  newList.addAll([
    Feature(
      id: _newId(),
      name: 'Keyboard Shortcuts',
      description: 'Boost power-user efficiency with discoverable, editable shortcuts.',
      isCore: false,
    ),
    Feature(
      id: _newId(),
      name: 'Quality Gates',
      description:
          'Automated checks for performance (TTI < 2s), accessibility, and bundle size before release.',
      isCore: true,
    ),
  ]);

  return AutoCompleteResult(
    newCoreDescription: improvedCore,
    newSecondaryDescription: improvedSecondary,
    newFeatures: newList,
    origin: prompt.isEmpty ? 'Auto suggestions' : prompt,
  );
}

String _mergeSentences(String base, String add) {
  if (base.trim().isEmpty) return add;
  if (!base.trim().endsWith('.')) base = '$base.';
  return '$base $add';
}

// INTEGRATION PROMPT (for another AI/engineer)
const String integrationPrompt =
    'You are integrating the Project Planning page with real backend/AI services. Implement the following async functions and wire them to your system:\n\n1) Future<UpdateProjectResult> aiUpdateProject({required String prompt, required String coreDescription, required String secondaryDescription, required List<Feature> features})\n- Purpose: Given a free-form prompt and current project state, return an improved draft for core/secondary description and a full feature list (with isCore flags).\n- Must: Preserve IDs for unchanged features if you can map them; otherwise, generate new IDs. Keep descriptions short (1–2 sentences).\n- Source of truth: Use your LLM/agent that calls: updateProject(...) and optionally runWebSearch(...) internally.\n- Latency: Runs in background; do not block UI.\n\n2) Future<RatingResult> aiRatePlanningProgress({required String coreDescription, required String secondaryDescription, required List<Feature> features})\n- Purpose: Produce a score (0.0–10.0), reasoning, and guidance on how clear and complete the plan is.\n- Must: This does NOT create an approval item; directly update the UI labels.\n- Source of truth: Call your rating endpoint rateProject(...).\n\n3) Future<AutoCompleteResult> aiAutoComplete({required String prompt, required String coreDescription, required String secondaryDescription, required List<Feature> features, required double rating, required String reasoning, required String guidance})\n- Purpose: Optionally use the prompt + current plan + recent rating feedback to propose a more complete plan. Should use web search/data if available.\n- Must: Return updated core/secondary descriptions and full feature list suitable for user approval.\n- Source of truth: Compose your agents: runWebSearch(...) -> synthesize -> produce updated plan.\n\n4) Navigation to Feature Detail\n- Implement navigateToFeaturePlanningDetail(Feature feature) to push a dedicated feature planning screen. Keep its route name stable for deep linking.\n\nError handling:\n- Throw domain-specific exceptions with messages that can be shown to users.\n- Keep functions pure (no direct UI).\n\nPerformance:\n- All functions must be cancelable on your side if the user leaves the page.\n\nContract notes:\n- Feature: {id:String, name:String, description:String, isCore:bool}.\n- UpdateProjectResult/AutoCompleteResult must be consistent: core/secondary descriptions should be concise; features should be sorted with core first.';
