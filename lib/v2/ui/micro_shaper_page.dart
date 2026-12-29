import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/conversation.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/services/assistant_workflow_service.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/conversation_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/work_plan_store.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/context_images_selector.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/conversation_picker_modal.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/conversation_view_modal.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/conversations_selector.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/growing_multiline_field.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/job_list.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/latest_screenshot_button.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/markdown_util.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/work_plan_view_support.dart';
import 'package:ai_project_shaper/v2/gate/verify_command_runner.dart';
import 'package:ai_project_shaper/v2/models/blocker_task.dart';
import 'package:ai_project_shaper/v2/models/micro_plan.dart';
import 'package:ai_project_shaper/v2/routing/stage_router.dart';
import 'package:ai_project_shaper/v2/routing/v2_config.dart';
import 'package:ai_project_shaper/v2/services/micro_plan_service.dart';
import 'package:ai_project_shaper/v2/stages/v2_stages.dart';
import 'package:ai_project_shaper/v2/store/blocker_store.dart';
import 'package:ai_project_shaper/v2/store/micro_plan_store.dart';
import 'package:ai_project_shaper/v2/ui/blocker_sheet.dart';
import 'package:ai_project_shaper/v2/ui/micro_plan_detail_view.dart';
import 'package:ai_project_shaper/v2/ui/micro_shaper_dialogs.dart';
import 'package:ai_project_shaper/v2/ui/routing_editor_sheet.dart';
import 'package:ai_project_shaper/v2/ui/spec_checkpoint_view.dart';
import 'package:ai_project_shaper/v2/ui/workspace_create_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/v2/models/workspace.dart';
import 'package:ai_project_shaper/v2/store/workspace_store.dart';
import 'package:ai_project_shaper/v2/ui/workspace_picker_sheet.dart';

/// Micro Shaper v2: the page — a thin controller over the v2 services and the
/// v1 widgets.
///
/// Left: intent card (prompt, context images, conversation), progress strip,
/// then either the spec checkpoint or the plan detail view for the ACTIVE
/// plan of [rootPath] (same active-plan pointer as the main page). Right:
/// the shared v1 [JobList] — every v2 stage is a normal job there.
///
/// v2 adds only what v1 does not have (spec checkpoint, contracts, ledger
/// matrix, rounds, routing, calibration, v2.1 blockers and the Create
/// workspace wizard); assumptions, manual tasks, assets and generated-file
/// inspection are the v1 widgets on the same plan. [initialIntent] (the
/// blueprint seed of a freshly created workspace) prefills the intent field.
class MicroShaperPage extends StatefulWidget {
  const MicroShaperPage({super.key, required this.rootPath, this.initialIntent});

  final String rootPath;

  /// Text prefilled into the intent field (expanded) when non-empty.
  final String? initialIntent;

  @override
  State<MicroShaperPage> createState() => _MicroShaperPageState();
}

class _MicroShaperPageState extends State<MicroShaperPage> {
  final TextEditingController _intentCtrl = TextEditingController();
  final FocusNode _focus = FocusNode();
  final List<ContextImage> _images = <ContextImage>[];

  ConversationSummary? _conversation;
  Workspace? _ws;
  bool _busy = false;
  bool _runInFlight = false;
  bool _intentExpanded = true;

  MicroPlanService get _service => MicroPlanService.instance;
  String get _root => widget.rootPath;

  @override
  void initState() {
    super.initState();
    final seed = (widget.initialIntent ?? '').trim();
    if (seed.isNotEmpty) _intentCtrl.text = seed;
    _init();
  }

  @override
  void dispose() {
    _intentCtrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    Workspace? ws;
    try {
      await StageRouter.instance.load();
      await V2ConfigStore.load();
      await WorkPlanStore.instance.loadActive(_root);
      await MicroPlanStore.instance.refreshActive();
      await BlockerStore.instance.track(_root);
      ws = await WorkspaceStore.instance.load(_root);
    } catch (e) {
      print('MicroShaperPage init: $e');
    }
    if (!mounted) return;
    setState(() {
      _ws = ws;
      // A workspace's blueprint seed is prefilled while no plan exists — a
      // re-opened workspace looks exactly like a freshly created one.
      if (_intentCtrl.text.trim().isEmpty &&
          ws != null &&
          ws.hasBlueprint &&
          WorkPlanStore.instance.activePlan == null) {
        _intentCtrl.text = ws.intentSeed;
      }
      _intentExpanded = WorkPlanStore.instance.activePlan == null || _intentCtrl.text.trim().isNotEmpty;
    });
  }

  Future<void> _reload() async {
    await StageRouter.instance.load(force: true);
    await V2ConfigStore.load();
    await WorkPlanStore.instance.loadActive(_root);
    await MicroPlanStore.instance.refreshActive();
    await BlockerStore.instance.track(_root);
    _ws = await WorkspaceStore.instance.load(_root);
    if (mounted) setState(() {});
    _snack('Plan, sidecar, blockers, routing, workspace and config reloaded.');
  }

  // ---------------------------------------------------------------------
  // Guards
  // ---------------------------------------------------------------------

  static bool _mentionsBlockers(String message) => message.toLowerCase().contains('blocker');

  /// [blockerPlan]: when the service refuses with a 'blockers open' message,
  /// the blocker sheet opens for that plan after the snack.
  Future<void> _guard(Future<void> Function() action, {WorkPlan? blockerPlan}) async {
    if (_busy) return;
    setState(() => _busy = true);
    WorkPlan? openSheetFor;
    try {
      await action();
    } on MicroPlanServiceException catch (e) {
      _snack(e.message, error: true);
      if (blockerPlan != null && _mentionsBlockers(e.message)) openSheetFor = blockerPlan;
    } catch (e) {
      _snack('$e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (openSheetFor != null && mounted) await _openBlockerSheet(openSheetFor);
  }

  /// A run that lives for minutes: the page stays usable, the progress strip
  /// shows the phases, the summary dialog appears at the end — or the
  /// blocker sheet when the run paused on open blocker tasks.
  Future<void> _longRun(Future<MicroRunSummary> Function() run, {WorkPlan? blockerPlan}) async {
    if (_runInFlight) {
      _snack('A v2 run is already in flight — cancel it first.', error: true);
      return;
    }
    setState(() => _runInFlight = true);
    MicroRunSummary? summary;
    var blocked = false;
    try {
      summary = await run();
    } on MicroPlanServiceException catch (e) {
      _snack(e.message, error: true);
      blocked = _mentionsBlockers(e.message);
    } catch (e) {
      _snack('$e', error: true);
    } finally {
      if (mounted) setState(() => _runInFlight = false);
    }
    if (!mounted) return;

    if (summary == null) {
      if (blocked && blockerPlan != null) await _openBlockerSheet(blockerPlan);
      return;
    }

    if (summary.pausedAtCheckpoint) {
      _snack('Spec + ledger await your acceptance — read, edit, then Accept.');
    } else if (summary.pausedForBlockers) {
      _snack('${summary.openBlockers} blocker task(s) open — run them, then Continue run');
      final plan = await _planForBlockers(summary.planId, fallback: blockerPlan);
      if (mounted) await _openBlockerSheet(plan);
    } else {
      await _showMarkdown('v2 run — ${summary.resultLabel}', summary.toMarkdown());
    }
  }

  /// Routing credentials must exist; missing gates only warn.
  Future<bool> _preflight({bool needsGates = true}) async {
    final unavailable = StageRouter.instance.unavailableProviders();
    if (unavailable.isNotEmpty) {
      _snack(
        'Routing uses ${unavailable.map((p) => p.label).join(', ')} without credentials — change the routing first.',
        error: true,
      );
      return false;
    }
    if (!needsGates) return true;

    final missing = await _missingGates();
    if (!mounted) return false;
    if (missing.isEmpty) return true;

    return WorkPlanUi.confirm(
      context,
      'No gate command for ${missing.join(', ')}',
      'Writable project(s) without a verifyCommand in v2_config.json. WPs of these projects will be verified by AI only — no build/analyze runs. Add the commands via the tune icon, or continue without gates.',
      confirmLabel: 'Continue without gates',
    );
  }

  Future<List<String>> _missingGates() async {
    try {
      final snapshot = await ProjectConfigProvider.resolveActiveConfigSnapshot(_root);
      final config = await V2ConfigStore.load();
      final names = <String>{};
      for (final p in snapshot.writeFolderPolicies) {
        if (config.commandForProjectRoot(p.ownerProjectRootPath) == null) {
          names.add(_basename(p.ownerProjectRootPath));
        }
      }
      return names.toList()..sort();
    } catch (_) {
      return const <String>[];
    }
  }

  Future<List<String>> _writableProjectNames() async {
    try {
      final snapshot = await ProjectConfigProvider.resolveActiveConfigSnapshot(_root);
      final names = <String>{for (final p in snapshot.writeFolderPolicies) _basename(p.ownerProjectRootPath)};
      return names.toList()..sort();
    } catch (_) {
      return const <String>[];
    }
  }

  // ---------------------------------------------------------------------
  // Blockers (v2.1)
  // ---------------------------------------------------------------------

  /// The plan a blocked run belongs to: the active plan when its id matches,
  /// else the plan loaded by id, else [fallback] / the active plan.
  Future<WorkPlan?> _planForBlockers(String planId, {WorkPlan? fallback}) async {
    final active = WorkPlanStore.instance.activePlan;
    if (active != null && (planId.isEmpty || active.id == planId)) return active;
    if (planId.isNotEmpty) {
      final loaded = await WorkPlanStore.instance.load(_root, planId);
      if (loaded != null) return loaded;
    }
    return fallback ?? active;
  }

  /// Opens the blocker sheet for [plan]; Continue run resumes that plan.
  Future<void> _openBlockerSheet(WorkPlan? plan) {
    return BlockerSheet.show(
      context,
      anchorRoot: _root,
      planId: plan?.id,
      onContinueRun: plan == null ? null : () => _continueRun(plan),
    );
  }

  Future<void> _openBlockersForProgress(MicroRunProgress p) async {
    final plan = await _planForBlockers(p.planId);
    if (mounted) await _openBlockerSheet(plan);
  }

  // ---------------------------------------------------------------------
  // Actions: intent → spec / run
  // ---------------------------------------------------------------------

  Future<void> _runAll() async {
    final intent = _intentCtrl.text.trim();
    if (intent.isEmpty) {
      _snack('Describe what to build first.', error: true);
      return;
    }
    if (!await _preflight()) return;

    final images = List<ContextImage>.from(_images);
    final convId = _conversation?.id;
    setState(() => _intentExpanded = false);

    await _longRun(() => _service.runAll(
          rootPath: _root,
          intent: intent,
          conversationId: convId,
          contextImages: images,
        ));
  }

  Future<void> _craftSpecOnly() => _guard(() async {
        final intent = _intentCtrl.text.trim();
        if (intent.isEmpty) throw const MicroPlanServiceException('Describe what to build first.');
        if (!await _preflight(needsGates: false)) return;

        await _service.craftSpec(
          rootPath: _root,
          intent: intent,
          conversationId: _conversation?.id,
          contextImages: List<ContextImage>.from(_images),
          checkpoint: true,
        );
        setState(() => _intentExpanded = false);
        _snack('Crafting spec + ledger — watch the job list; the checkpoint appears here when it is done.');
      });

  // ---------------------------------------------------------------------
  // Actions: checkpoint
  // ---------------------------------------------------------------------

  Future<void> _accept(WorkPlan plan, String spec, List<Requirement> reqs,
      {required bool andContinue}) async {
    if (!andContinue) {
      await _guard(() async {
        await _service.acceptSpec(plan, editedSpec: spec, editedRequirements: reqs);
        _snack('Spec + ledger accepted. Next: Craft plan, or Continue run.');
      });
      return;
    }

    if (!await _preflight()) return;
    await _longRun(() async {
      final (accepted, _) = await _service.acceptSpec(plan, editedSpec: spec, editedRequirements: reqs);
      return _service.continueAfterCheckpoint(accepted);
    }, blockerPlan: plan);
  }

  Future<void> _recraftSpec(WorkPlan plan, String notes) => _guard(() async {
        var intent = _intentCtrl.text.trim();
        if (intent.isEmpty && plan.history.isNotEmpty) intent = plan.history.first.prompt.trim();
        if (intent.isEmpty) {
          throw const MicroPlanServiceException(
              'No intent text found — paste the intent into the field first.');
        }
        if (!await _preflight(needsGates: false)) return;

        await _service.craftSpec(
          rootPath: _root,
          intent: intent,
          conversationId: plan.sourceConversationId ?? _conversation?.id,
          contextImages: List<ContextImage>.from(_images),
          checkpoint: true,
          myNote: notes,
        );
        _snack('Re-crafting the spec as a NEW plan with your notes — the old plan stays saved.');
      });

  Future<void> _discard(WorkPlan plan) => _guard(() async {
        await WorkPlanStore.instance.setActive(_root, null);
        _snack('Plan "${plan.name}" detached (still saved; load it again on the main page).');
      });

  // ---------------------------------------------------------------------
  // Actions: plan detail
  // ---------------------------------------------------------------------

  Future<void> _craftPlan(WorkPlan plan, {String? hint}) => _guard(() async {
        if (plan.workPackages.any((w) => w.isDone)) {
          throw const MicroPlanServiceException(
            'Work packages are already applied — re-planning would drop them. Use Review to get follow-up packages instead.',
          );
        }
        if (!await _preflight(needsGates: false)) return;
        await _service.craftPlan(plan, hint: hint);
        _snack('Crafting work packages + contracts — watch the job list.');
      });

  Future<void> _nextWp(WorkPlan plan, {String? hint}) => _guard(() async {
        if (!await _preflight()) return;
        final run = await _service.runNextWp(plan, hint: hint);
        final idx = run.job.workPackageIndex;
        _snack('WP $idx running — execute → apply → gate → verify → fix loop. Watch the job list.');
        run.completion.then((o) {
          if (!mounted) return;
          _snack(
              o.succeeded
                  ? 'WP ${o.wpIndex} applied · ${o.attempts} round(s) · gates ${o.gatesGreen ? 'green' : 'RED'} · verify ${o.verifyPassed ? 'passed' : 'open findings'}'
                  : 'WP ${o.wpIndex} ${o.cancelled ? 'cancelled' : 'failed'}: ${o.failureReason ?? ''}',
              error: !o.succeeded);
        }, onError: (Object e) {
          if (mounted) _snack('WP tracking failed: $e', error: true);
        });
      }, blockerPlan: plan);

  Future<void> _continueRun(WorkPlan plan, {String focus = ''}) async {
    if (!await _preflight()) return;
    await _longRun(() => _service.continueAfterCheckpoint(plan, reviewFocus: focus), blockerPlan: plan);
  }

  Future<void> _review(WorkPlan plan, String focus) => _guard(() async {
        if (!await _preflight()) return;
        _snack('Running gates for the writable projects, then the map-reduce review…');

        final micro = await _service.loadOrCreateMicro(plan);
        final ctx = await MicroRunContext.build(_root);
        final config = await V2ConfigStore.load();

        final targets = VerifyCommandRunner.gatesFor(
          writtenRelPaths: ctx.files.where((f) => !f.isReadOnly).map((f) => f.filePath),
          snapshot: ctx.snapshot,
          config: config,
        );
        final gates = await VerifyCommandRunner.runAll(targets, timeout: config.gateTimeout, attempt: 0);

        await MicroReviewService.instance.review(
          plan: plan,
          micro: micro,
          ctx: ctx,
          focus: focus,
          finalGates: gates,
        );
        final red = gates.where((g) => !g.ok).length;
        _snack(
            'Review job started — ${gates.length} gate(s) ran first${red > 0 ? ', $red RED' : ''}. Watch the job list.');
      });

  void _cancelRun() {
    _service.cancel();
    _snack('Cancel requested — the run stops at the next WP / fix-round boundary.');
  }

  // ---------------------------------------------------------------------
  // Actions: dialogs
  // ---------------------------------------------------------------------

  Future<void> _openConfig() async {
    final names = await _writableProjectNames();
    if (!mounted) return;
    await V2ConfigDialog.show(context, suggestedProjects: names);
  }

  Future<void> _openCalibration() {
    return VerifyStoredOutputDialog.show(context, rootPath: _root, plan: WorkPlanStore.instance.activePlan);
  }

  Future<void> _openCreateWorkspace() {
    return Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WorkspaceCreateView()));
  }

  /// The Workspaces sheet: pick → switch this page to that anchor.
  Future<void> _openWorkspaces() async {
    final picked = await WorkspacePickerSheet.show(
      context,
      currentAnchorRoot: _root,
      onCreate: _openCreateWorkspace,
    );
    if (picked == null || !mounted) return;
    _switchTo(picked);
  }

  /// Makes [ws] the global root (the main page follows on pop) and re-opens
  /// this page on its anchor; the seed is prefilled by _init when no plan exists.
  void _switchTo(Workspace ws) {
    currentGlobalEditorRootPath = ws.anchorRoot;
    BlockerStore.instance.untrack();
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => MicroShaperPage(rootPath: ws.anchorRoot)),
    );
  }

  // ---------------------------------------------------------------------
  // Context images / conversation (v1 patterns)
  // ---------------------------------------------------------------------

  Future<void> _addContextImages(List<String> paths) async {
    for (final p in paths) {
      if (_images.length >= 16) break;
      try {
        if (!await File(p).exists()) continue;
        var mime = 'image/png';
        final lower = p.toLowerCase();
        if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) mime = 'image/jpeg';
        if (lower.endsWith('.webp')) mime = 'image/webp';
        if (!mounted) return;
        setState(() => _images.add(ContextImage(
              id: DateTime.now().microsecondsSinceEpoch.toString(),
              path: p,
              mimeType: mime,
            )));
      } catch (e) {
        _snack('Failed to add image $p: $e', error: true);
      }
    }
  }

  void _removeContextImage(int index) {
    ScreenshotMover.moveBackIfScreenshot(_images[index].path);
    setState(() => _images.removeAt(index));
  }

  void _clearContextImages() {
    for (final img in _images) {
      ScreenshotMover.moveBackIfScreenshot(img.path);
    }
    setState(() => _images.clear());
  }

  Future<void> _pickConversation() async {
    final id = await ConversationPickerModal.show(context, _root);
    if (id == null) return;
    final summary = await ConversationManager.instance.loadSummary(id, rootPath: _root);
    if (!mounted || summary == null) return;
    setState(() => _conversation = summary);
  }

  Future<void> _renameConversation(String newName) async {
    final c = _conversation;
    if (c == null) return;
    await ConversationManager.instance.renameConversation(c.id, newName, rootPath: _root);
    final summary = await ConversationManager.instance.loadSummary(c.id, rootPath: _root);
    if (!mounted || summary == null) return;
    setState(() => _conversation = summary);
  }

  void _viewConversation() {
    final c = _conversation;
    if (c == null) return;
    ConversationViewModal.show(
      context,
      conversationId: c.id,
      rootPath: _root,
      onAskAssistant: _ask,
      jobManager: AiCodeJobManager.instance,
    );
  }

  Future<GenerationJob?> _ask({
    required String prompt,
    required bool attachCode,
    required bool useGoogleSearch,
    required List<ContextImage> contextImages,
    required String? overrideConversationId,
  }) {
    return AssistantWorkflowService.instance.askGenericAssistantWithParams(
      prompt: prompt,
      attachCode: attachCode,
      useGoogleSearch: useGoogleSearch,
      contextImages: contextImages,
      overrideConversationId: overrideConversationId,
      rootPath: _root,
      selectedConversation: _conversation,
      autoWarn: false,
    );
  }

  // ---------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    WorkPlanUi.snack(context, msg, error: error);
  }

  Future<void> _showMarkdown(String title, String markdown) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      useSafeArea: false,
      builder: (ctx) => Dialog.fullscreen(
        child: Scaffold(
          appBar: AppBar(
            title: Text(title),
            leading: IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.of(ctx).pop()),
            actions: [
              IconButton(
                tooltip: 'Copy markdown',
                icon: const Icon(Icons.copy_all),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: markdown));
                  _snack('Copied.');
                },
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(50, 25, 50, 30),
            child: MarkdownRender(markdown: markdown),
          ),
        ),
      ),
    );
  }

  static String _basename(String path) {
    var p = path.replaceAll('\\', '/').trim();
    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }
    final idx = p.lastIndexOf('/');
    return idx == -1 ? p : p.substring(idx + 1);
  }

  // ---------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
        title: Text(
            'Micro Shaper v2 · ${_basename(_root)}${_ws == null ? '' : ' · workspace, ${_ws!.projects.length} project(s)'}'),
        actions: [
          TextButton.icon(
            onPressed: _openWorkspaces,
            icon: const Icon(Icons.folder_special_outlined),
            label: Text(_ws == null ? 'Workspaces' : _ws!.name),
            style: TextButton.styleFrom(
              foregroundColor:
                  Theme.of(context).appBarTheme.iconTheme?.color ?? Theme.of(context).colorScheme.onSurface,
            ),
          ),
          IconButton(
            tooltip: 'Create workspace…',
            icon: const Icon(Icons.create_new_folder_outlined),
            onPressed: _openCreateWorkspace,
          ),
          _BlockerBadgeButton(onTap: () => _openBlockerSheet(WorkPlanStore.instance.activePlan)),
          _RoutingChip(onTap: () => RoutingEditorSheet.show(context)),
          IconButton(
            tooltip: 'Gates & run config (v2_config.json)',
            icon: const Icon(Icons.tune),
            onPressed: _openConfig,
          ),
          ValueListenableBuilder<V2Config>(
            valueListenable: V2ConfigStore.configNotifier,
            builder: (context, cfg, _) => IconButton(
              tooltip: cfg.checkpointAfterSpec
                  ? 'Checkpoint after spec: ON (click for unattended)'
                  : 'Checkpoint after spec: OFF — unattended (click to pause after spec)',
              icon: Icon(cfg.checkpointAfterSpec ? Icons.back_hand_outlined : Icons.fast_forward),
              color: cfg.checkpointAfterSpec ? null : Colors.amber.shade800,
              onPressed: () =>
                  V2ConfigStore.save(cfg.copyWith(checkpointAfterSpec: !cfg.checkpointAfterSpec)),
            ),
          ),
          IconButton(
            tooltip: 'Verify stored output… (verifier calibration)',
            icon: const Icon(Icons.science_outlined),
            onPressed: _openCalibration,
          ),
          IconButton(
              tooltip: 'Reload plan, sidecar, blockers, routing, config',
              icon: const Icon(Icons.refresh),
              onPressed: _reload),
          const SizedBox(width: 8),
        ],
      ),
      body: ValueListenableBuilder<WorkPlan?>(
        valueListenable: WorkPlanStore.instance.activePlanNotifier,
        builder: (context, plan, _) {
          return ValueListenableBuilder<MicroPlan?>(
            valueListenable: MicroPlanStore.instance.activeNotifier,
            builder: (context, micro, __) {
              return LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 1200;
                  final workspace = _workspace(context, plan, micro);
                  final jobs = Padding(
                    padding: const EdgeInsets.all(8),
                    child: JobList(manager: AiCodeJobManager.instance),
                  );

                  if (wide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(flex: 3, child: workspace),
                        const VerticalDivider(width: 1),
                        Expanded(flex: 2, child: jobs),
                      ],
                    );
                  }

                  return Column(
                    children: [
                      Expanded(child: workspace),
                      const Divider(height: 1),
                      SizedBox(height: 280, child: jobs),
                    ],
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  Widget _workspace(BuildContext context, WorkPlan? plan, MicroPlan? micro) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _intentCard(context, plan),
        _workspaceStrip(context),
        _progressStrip(context),
        const Divider(height: 1),
        Expanded(child: _planArea(context, plan, micro)),
      ],
    );
  }

  /// The projects of the anchor's workspace at a glance, with a switch link.
  Widget _workspaceStrip(BuildContext context) {
    final ws = _ws;
    if (ws == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceVariant.withOpacity(0.35),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          WorkPlanUi.chip(context, 'workspace ${ws.name}', icon: Icons.folder_special_outlined),
          for (final p in ws.projects)
            WorkPlanUi.chip(context, '${p.folder} · ${p.kind.label}${p.isExisting ? ' · existing' : ''}',
                icon: Icons.folder_outlined),
          if (ws.hasBlueprint)
            WorkPlanUi.chip(context, 'blueprint (${ws.blueprintSource})', icon: Icons.description_outlined),
          TextButton.icon(
            onPressed: _openWorkspaces,
            icon: const Icon(Icons.swap_horiz, size: 16),
            label: const Text('Switch…'),
          ),
        ],
      ),
    );
  }

  Widget _intentCard(BuildContext context, WorkPlan? plan) {
    final theme = Theme.of(context);
    final disabled = _busy || _runInFlight;
    final firstLine = _intentCtrl.text.trim().split('\n').first;

    return Card(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: () => setState(() => _intentExpanded = !_intentExpanded),
              child: Row(
                children: [
                  const Icon(Icons.edit_note, size: 20),
                  const SizedBox(width: 8),
                  Text('Intent', style: theme.textTheme.titleSmall),
                  const SizedBox(width: 12),
                  if (!_intentExpanded)
                    Expanded(
                      child: Text(
                        firstLine.isEmpty ? '(empty)' : firstLine,
                        style: theme.textTheme.bodySmall,
                        overflow: TextOverflow.ellipsis,
                      ),
                    )
                  else
                    const Spacer(),
                  Icon(_intentExpanded ? Icons.expand_less : Icons.expand_more, size: 20),
                ],
              ),
            ),
            if (_intentExpanded) ...[
              const SizedBox(height: 8),
              GrowingMultilineField(
                controller: _intentCtrl,
                focusNode: _focus,
                hintText:
                    'What to build — the whole thing, in your words. The spec-craft call turns it into a system spec + requirements ledger you accept before any code exists.',
                minLines: 4,
                maxHeight: 220,
              ),
              const SizedBox(height: 8),
              ContextImagesSelector(
                images: _images,
                onAddImages: _addContextImages,
                onRemoveImage: _removeContextImage,
                onClearAll: _clearContextImages,
                onDescriptionChanged: (i, v) => setState(() => _images[i].description = v),
              ),
              const SizedBox(height: 8),
              ConversationsSelector(
                conversation: _conversation,
                onLoad: _pickConversation,
                onRename: _renameConversation,
                onView: _viewConversation,
                onRemove: () => setState(() => _conversation = null),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ElevatedButton.icon(
                    onPressed: disabled ? null : _runAll,
                    icon: const Icon(Icons.play_circle_outline, size: 18),
                    label: const Text('Run end to end'),
                  ),
                  OutlinedButton.icon(
                    onPressed: disabled ? null : _craftSpecOnly,
                    icon: const Icon(Icons.architecture, size: 18),
                    label: const Text('Craft spec only'),
                  ),
                  ValueListenableBuilder<V2Config>(
                    valueListenable: V2ConfigStore.configNotifier,
                    builder: (context, cfg, _) => Text(
                      cfg.checkpointAfterSpec
                          ? 'pauses after the spec for your acceptance · fix loop ≤ ${cfg.fixLoopCap} · budget ${cfg.contextBudgetTokens ~/ 1000}k tokens'
                          : 'UNATTENDED: no checkpoint · fix loop ≤ ${cfg.fixLoopCap} · budget ${cfg.contextBudgetTokens ~/ 1000}k tokens',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  if (plan != null)
                    Text('A new spec becomes the active plan; "${plan.name}" stays saved.',
                        style: theme.textTheme.bodySmall),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _progressStrip(BuildContext context) {
    return ValueListenableBuilder<MicroRunProgress?>(
      valueListenable: _service.progressNotifier,
      builder: (context, p, _) {
        if (p == null || p.phase == MicroRunPhase.idle) return const SizedBox.shrink();
        final cs = Theme.of(context).colorScheme;
        final active = p.isActive;
        final paused = p.isPaused;
        final blocked = p.phase == MicroRunPhase.blocked;
        final color = paused ? Colors.amber.shade800 : (active ? cs.primary : cs.onSurfaceVariant);

        return Container(
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: color.withOpacity(0.08),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: color.withOpacity(0.35)),
          ),
          child: Row(
            children: [
              if (active)
                SizedBox(
                    width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: color))
              else
                Icon(
                  blocked
                      ? Icons.block_flipped
                      : (paused ? Icons.back_hand_outlined : Icons.check_circle_outline),
                  size: 18,
                  color: color,
                ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  p.label,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: color),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (blocked)
                TextButton.icon(
                  onPressed: () => _openBlockersForProgress(p),
                  icon: const Icon(Icons.checklist_rtl, size: 18),
                  label: const Text('Open blockers'),
                ),
              if (active)
                TextButton.icon(
                  onPressed: _cancelRun,
                  icon: const Icon(Icons.stop, size: 18),
                  label: const Text('Cancel run'),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _planArea(BuildContext context, WorkPlan? plan, MicroPlan? micro) {
    if (plan == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            'No active plan for this project.\n\nPaste an intent above and press "Run end to end" (or "Craft spec only"), or load an existing plan on the main page — v1 and v2 share the active plan.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
      );
    }

    if (micro != null && micro.workPlanId == plan.id && !micro.specAccepted) {
      return SpecCheckpointView(
        plan: plan,
        micro: micro,
        busy: _busy || _runInFlight,
        onAccept: (spec, reqs) => _accept(plan, spec, reqs, andContinue: false),
        onAcceptAndContinue: (spec, reqs) => _accept(plan, spec, reqs, andContinue: true),
        onRecraft: (notes) => _recraftSpec(plan, notes),
        onDiscard: () => _discard(plan),
      );
    }

    // Promote in a conditional expression (Dart promotes there), not through a bool local.
    final MicroPlan? sidecar = (micro != null && micro.workPlanId == plan.id) ? micro : null;
    final MicroPlan effectiveMicro = sidecar ?? MicroPlan.forPlan(plan).acceptSpec();
    final hasSidecar = sidecar != null;
    return ValueListenableBuilder<List<BlockerTask>>(
      valueListenable: BlockerStore.instance.tasksNotifier,
      builder: (context, tasks, _) => MicroPlanDetailView(
        rootPath: _root,
        plan: plan,
        micro: effectiveMicro,
        hasSidecar: hasSidecar,
        busy: _busy,
        runInFlight: _runInFlight,
        openBlockerCount: BlockerStore.openOf(tasks, planId: plan.id).length,
        onOpenBlockers: () => _openBlockerSheet(plan),
        onCraftPlan: ({String? hint}) => _craftPlan(plan, hint: hint),
        onNextWp: ({String? hint}) => _nextWp(plan, hint: hint),
        onContinueRun: ({String focus = ''}) => _continueRun(plan, focus: focus),
        onReview: (focus) => _review(plan, focus),
        onCancel: _cancelRun,
      ),
    );
  }
}

/// AppBar button with the open-blocker count as a badge (amber when > 0);
/// tap opens the blocker sheet.
class _BlockerBadgeButton extends StatelessWidget {
  const _BlockerBadgeButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<BlockerTask>>(
      valueListenable: BlockerStore.instance.tasksNotifier,
      builder: (context, tasks, _) {
        final open = tasks.where((t) => t.isOpen).length;
        return IconButton(
          tooltip: open == 0
              ? 'Blockers (none open)'
              : 'Blockers: $open open task(s) — the run pauses until they are done or skipped',
          onPressed: onTap,
          icon: Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(Icons.checklist_rtl, color: open > 0 ? Colors.amber.shade900 : null),
              if (open > 0)
                Positioned(
                  right: -8,
                  top: -6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade800,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$open',
                      style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// AppBar chip showing the current routing preset; tap opens the editor.
class _RoutingChip extends StatelessWidget {
  const _RoutingChip({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<RoutingTable>(
      valueListenable: StageRouter.instance.tableNotifier,
      builder: (context, table, _) {
        final unavailable = StageRouter.instance.unavailableProviders(table: table);
        final exec = table.targetFor(V2Stage.wpExecute);
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Tooltip(
            message: 'Routing: ${table.presetName} · execute ${exec.label}\n'
                '${unavailable.isEmpty ? 'all routed providers have credentials' : 'MISSING credentials: ${unavailable.map((p) => p.label).join(', ')}'}',
            child: ActionChip(
              avatar: Icon(
                unavailable.isEmpty ? Icons.alt_route : Icons.warning_amber,
                size: 16,
                color: unavailable.isEmpty ? null : Colors.amber.shade900,
              ),
              label: Text('${table.presetName} · ${exec.provider.key}/${exec.model}',
                  style: const TextStyle(fontSize: 12)),
              onPressed: onTap,
            ),
          ),
        );
      },
    );
  }
}
