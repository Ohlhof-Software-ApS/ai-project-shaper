import 'dart:convert';

import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';

/// Shaper 2.0: the persistent Work Plan artifact plus the value objects the
/// four build stages exchange (plan drafts, WP execution outputs, reviews).
///
/// Storage (see WorkPlanStore):
///   {kAiProjectsFolderPath}/_ai_planning_meta_files/<project>/workplan_<id>/workplan.json
/// Never inside a project repository.
///
/// Visual layer (this round): a plan carries `visualStrategy` and an
/// `assetManifest` — the factory's S1 asset manifest, human-in-the-loop.
/// Every manifest entry also becomes a parked manual task; the plan view's
/// Assets tab is the tool to work them off (exists/missing, generate, place).
///
/// The model is immutable; every mutation returns a new instance with a fresh
/// `updatedAt`. The service is the only writer, the store persists.

enum WorkPlanStatus { planned, executing, done }

enum WorkPackageStatus { pending, running, generated, applied, failed, skipped }

enum WorkPackageSource { plan, revise, review }

enum AssumptionStatus { open, confirmed, adjusted }

/// Where an image comes from. `generate` = your image tools from the prompt,
/// `photo` = a real photograph you take/provide, `existing` = a file from the
/// asset list, `icon` = handled in code / icon kit.
enum PlannedAssetSource { generate, photo, existing, icon, other }

extension WorkPackageStatusX on WorkPackageStatus {
  String get label {
    switch (this) {
      case WorkPackageStatus.pending:
        return 'pending';
      case WorkPackageStatus.running:
        return 'running';
      case WorkPackageStatus.generated:
        return 'generated (not applied)';
      case WorkPackageStatus.applied:
        return 'applied';
      case WorkPackageStatus.failed:
        return 'failed';
      case WorkPackageStatus.skipped:
        return 'skipped';
    }
  }

  bool get isDone => this == WorkPackageStatus.applied || this == WorkPackageStatus.skipped;

  /// Protected from rewrite by the revise stage: its consequences are either
  /// on disk already or an AI output exists that the user has not decided on.
  bool get isProtectedFromRevision =>
      this == WorkPackageStatus.applied ||
      this == WorkPackageStatus.skipped ||
      this == WorkPackageStatus.generated ||
      this == WorkPackageStatus.running;
}

const JsonEncoder _pretty = JsonEncoder.withIndent('  ');

T _enumByName<T extends Enum>(List<T> values, dynamic raw, T fallback) {
  final s = (raw ?? '').toString().trim().toLowerCase();
  for (final v in values) {
    if (v.name.toLowerCase() == s) return v;
  }
  return fallback;
}

String _str(dynamic raw) => (raw ?? '').toString().trim();

List<String> _stringList(dynamic raw) {
  if (raw is String) {
    final t = raw.trim();
    return t.isEmpty ? const <String>[] : <String>[t];
  }
  if (raw is! List) return const <String>[];
  return raw.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList(growable: false);
}

int _intOf(dynamic raw, int fallback) {
  if (raw is num) return raw.toInt();
  return int.tryParse(_str(raw)) ?? fallback;
}

DateTime? _dateOf(dynamic raw) {
  final s = _str(raw);
  if (s.isEmpty) return null;
  return DateTime.tryParse(s);
}

String _normRel(String v) {
  var s = v.replaceAll('\\', '/').trim();
  while (s.startsWith('./')) {
    s = s.substring(2);
  }
  while (s.startsWith('/')) {
    s = s.substring(1);
  }
  while (s.endsWith('/') && s.length > 1) {
    s = s.substring(0, s.length - 1);
  }
  return s;
}

// ---------------------------------------------------------------------------
// Assumptions
// ---------------------------------------------------------------------------

class PlanAssumption {
  final String id;
  final String text;
  final String recommendation;
  final AssumptionStatus status;
  final String userNote;

  const PlanAssumption({
    required this.id,
    required this.text,
    this.recommendation = '',
    this.status = AssumptionStatus.open,
    this.userNote = '',
  });

  bool get isOpen => status == AssumptionStatus.open;

  factory PlanAssumption.fromJson(Map<String, dynamic> json, {int? fallbackIndex}) {
    var id = _str(json['id']);
    if (id.isEmpty) id = 'a${(fallbackIndex ?? 0) + 1}';
    return PlanAssumption(
      id: id,
      text: _str(json['text']),
      recommendation: _str(json['recommendation']),
      status: _enumByName(AssumptionStatus.values, json['status'], AssumptionStatus.open),
      userNote: _str(json['userNote']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'recommendation': recommendation,
        'status': status.name,
        'userNote': userNote,
      };

  PlanAssumption copyWith({
    String? text,
    String? recommendation,
    AssumptionStatus? status,
    String? userNote,
  }) {
    return PlanAssumption(
      id: id,
      text: text ?? this.text,
      recommendation: recommendation ?? this.recommendation,
      status: status ?? this.status,
      userNote: userNote ?? this.userNote,
    );
  }

  String toPromptLine() {
    final sb = StringBuffer('- $id [${status.name}] $text');
    if (recommendation.isNotEmpty) sb.write(' (recommendation: $recommendation)');
    if (userNote.isNotEmpty) sb.write(' — user note: $userNote');
    return sb.toString();
  }
}

// ---------------------------------------------------------------------------
// Planned assets (the visual layer)
// ---------------------------------------------------------------------------

class PlannedAsset {
  /// Project-relative path the code references (effective-root relative in
  /// cross-project configs), e.g. `public/images/hero.png`.
  final String path;

  /// Where/how it is used ("hero of the landing page", "card image service X").
  final String purpose;

  /// `16:9`, `1:1`, `3:4`, …
  final String aspectRatio;

  /// generate: the generation prompt (incl. shared style block).
  /// photo: what the photograph should show.
  final String prompt;

  final PlannedAssetSource source;

  /// Free note (style, fallback, "optional").
  final String note;

  const PlannedAsset({
    required this.path,
    this.purpose = '',
    this.aspectRatio = '1:1',
    this.prompt = '',
    this.source = PlannedAssetSource.generate,
    this.note = '',
  });

  static PlannedAssetSource _sourceOf(dynamic raw) {
    final s = _str(raw).toLowerCase();
    if (s.startsWith('gen')) return PlannedAssetSource.generate;
    if (s.startsWith('photo') || s.startsWith('real')) return PlannedAssetSource.photo;
    if (s.startsWith('exist')) return PlannedAssetSource.existing;
    if (s.startsWith('icon')) return PlannedAssetSource.icon;
    return _enumByName(PlannedAssetSource.values, raw, PlannedAssetSource.other);
  }

  factory PlannedAsset.fromJson(Map<String, dynamic> json) => PlannedAsset(
        path: _normRel(_str(json['path'] ?? json['targetPath'])),
        purpose: _str(json['purpose'] ?? json['description']),
        aspectRatio: _str(json['aspectRatio']).isEmpty ? '1:1' : _str(json['aspectRatio']),
        prompt: (json['prompt'] ?? '').toString().trim(),
        source: _sourceOf(json['source']),
        note: _str(json['note']),
      );

  Map<String, dynamic> toJson() => {
        'path': path,
        'purpose': purpose,
        'aspectRatio': aspectRatio,
        'prompt': prompt,
        'source': source.name,
        'note': note,
      };

  String get fileName {
    final idx = path.lastIndexOf('/');
    return idx == -1 ? path : path.substring(idx + 1);
  }

  String get baseName {
    final n = fileName;
    final dot = n.lastIndexOf('.');
    return dot <= 0 ? n : n.substring(0, dot);
  }

  bool get isGeneratable => source == PlannedAssetSource.generate && prompt.isNotEmpty;

  String toPromptLine() {
    final sb = StringBuffer('- $path ($aspectRatio, ${source.name}) — $purpose');
    if (note.isNotEmpty) sb.write(' · $note');
    return sb.toString();
  }

  String toManualTaskText() =>
      'Provide asset `$path` ($aspectRatio, ${source.name}) — $purpose. See the Assets tab of the plan.';
}

// ---------------------------------------------------------------------------
// Work packages
// ---------------------------------------------------------------------------

class WorkPackage {
  final int index;
  final String title;
  final String goal;
  final String deliverable;

  /// Exact project-relative paths this package owns.
  final List<String> files;

  /// Files several packages touch additively (routers, pages wiring things).
  final List<String> hubFiles;

  /// Self-contained executor briefing. The executor sees only this + goal +
  /// assumptions + snapshot.
  final String details;

  /// Manual steps this package implies (parked, done by the user later).
  final List<String> manualTasks;

  final WorkPackageStatus status;
  final WorkPackageSource source;

  final String? resultJobId;

  /// Meta-store relative path of the persisted execution output (JSON).
  final String? outputFile;
  final DateTime? appliedAt;

  /// Short summary the executor returned (deviations, decisions).
  final String executionSummary;

  const WorkPackage({
    required this.index,
    required this.title,
    this.goal = '',
    this.deliverable = '',
    this.files = const <String>[],
    this.hubFiles = const <String>[],
    this.details = '',
    this.manualTasks = const <String>[],
    this.status = WorkPackageStatus.pending,
    this.source = WorkPackageSource.plan,
    this.resultJobId,
    this.outputFile,
    this.appliedAt,
    this.executionSummary = '',
  });

  bool get isDone => status.isDone;
  bool get isProtectedFromRevision => status.isProtectedFromRevision;

  String get indexLabel => 'WP ${index.toString().padLeft(2, '0')}';

  factory WorkPackage.fromJson(
    Map<String, dynamic> json, {
    int? fallbackIndex,
    WorkPackageSource? source,
  }) {
    return WorkPackage(
      index: _intOf(json['index'], (fallbackIndex ?? 0) + 1),
      title: _str(json['title']),
      goal: _str(json['goal']),
      deliverable: _str(json['deliverable']),
      files: _stringList(json['files']),
      hubFiles: _stringList(json['hubFiles']),
      details: (json['details'] ?? '').toString(),
      manualTasks: _stringList(json['manualTasks']),
      status: _enumByName(WorkPackageStatus.values, json['status'], WorkPackageStatus.pending),
      source: source ?? _enumByName(WorkPackageSource.values, json['source'], WorkPackageSource.plan),
      resultJobId: _str(json['resultJobId']).isEmpty ? null : _str(json['resultJobId']),
      outputFile: _str(json['outputFile']).isEmpty ? null : _str(json['outputFile']),
      appliedAt: _dateOf(json['appliedAt']),
      executionSummary: (json['executionSummary'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'index': index,
        'title': title,
        'goal': goal,
        'deliverable': deliverable,
        'files': files,
        'hubFiles': hubFiles,
        'details': details,
        'manualTasks': manualTasks,
        'status': status.name,
        'source': source.name,
        'resultJobId': resultJobId,
        'outputFile': outputFile,
        'appliedAt': appliedAt?.toIso8601String(),
        'executionSummary': executionSummary,
      };

  /// Compact form for AI context (no tool bookkeeping).
  Map<String, dynamic> toAiJson() => {
        'index': index,
        'title': title,
        'goal': goal,
        'deliverable': deliverable,
        'files': files,
        'hubFiles': hubFiles,
        'details': details,
        'manualTasks': manualTasks,
        'status': status.name,
      };

  WorkPackage copyWith({
    int? index,
    String? title,
    String? goal,
    String? deliverable,
    List<String>? files,
    List<String>? hubFiles,
    String? details,
    List<String>? manualTasks,
    WorkPackageStatus? status,
    WorkPackageSource? source,
    String? resultJobId,
    String? outputFile,
    DateTime? appliedAt,
    String? executionSummary,
  }) {
    return WorkPackage(
      index: index ?? this.index,
      title: title ?? this.title,
      goal: goal ?? this.goal,
      deliverable: deliverable ?? this.deliverable,
      files: files ?? this.files,
      hubFiles: hubFiles ?? this.hubFiles,
      details: details ?? this.details,
      manualTasks: manualTasks ?? this.manualTasks,
      status: status ?? this.status,
      source: source ?? this.source,
      resultJobId: resultJobId ?? this.resultJobId,
      outputFile: outputFile ?? this.outputFile,
      appliedAt: appliedAt ?? this.appliedAt,
      executionSummary: executionSummary ?? this.executionSummary,
    );
  }

  String toPromptBlock({bool includeDetails = true, bool includeStatus = true}) {
    final sb = StringBuffer()
      ..writeln('### WP $index — $title${includeStatus ? ' [${status.name}]' : ''} ###')
      ..writeln('Goal: $goal')
      ..writeln('Deliverable: $deliverable');

    if (files.isNotEmpty) sb.writeln('Files: ${files.join(', ')}');
    if (hubFiles.isNotEmpty) sb.writeln('Hub files (touch additively): ${hubFiles.join(', ')}');

    if (includeDetails && details.trim().isNotEmpty) {
      sb
        ..writeln('Details:')
        ..writeln(details.trim());
    }

    if (manualTasks.isNotEmpty) {
      sb.writeln('Manual tasks (parked — assume done, never do them mid package):');
      for (final t in manualTasks) {
        sb.writeln('- $t');
      }
    }

    return sb.toString();
  }
}

// ---------------------------------------------------------------------------
// Manual tasks & history
// ---------------------------------------------------------------------------

class ManualTask {
  final String text;
  final int? wpIndex;
  final bool done;

  const ManualTask({required this.text, this.wpIndex, this.done = false});

  factory ManualTask.fromJson(Map<String, dynamic> json) => ManualTask(
        text: _str(json['text']),
        wpIndex: json['wpIndex'] == null ? null : _intOf(json['wpIndex'], 0),
        done: json['done'] == true,
      );

  Map<String, dynamic> toJson() => {'text': text, 'wpIndex': wpIndex, 'done': done};

  ManualTask copyWith({bool? done, int? wpIndex}) =>
      ManualTask(text: text, wpIndex: wpIndex ?? this.wpIndex, done: done ?? this.done);

  String get dedupeKey => text.trim().toLowerCase();
}

class PlanHistoryEntry {
  final DateTime at;

  /// craft | revise | wp_execute | wp_apply | wp_skip | review | followups | assumptions | plan_check | asset
  final String kind;
  final String prompt;
  final String summary;

  const PlanHistoryEntry({
    required this.at,
    required this.kind,
    this.prompt = '',
    this.summary = '',
  });

  factory PlanHistoryEntry.fromJson(Map<String, dynamic> json) => PlanHistoryEntry(
        at: _dateOf(json['at']) ?? DateTime.now(),
        kind: _str(json['kind']),
        prompt: (json['prompt'] ?? '').toString(),
        summary: (json['summary'] ?? '').toString(),
      );

  Map<String, dynamic> toJson() => {
        'at': at.toIso8601String(),
        'kind': kind,
        'prompt': prompt,
        'summary': summary,
      };
}

// ---------------------------------------------------------------------------
// Stage value objects
// ---------------------------------------------------------------------------

/// One whole file as the executor returns it.
class GeneratedFile {
  final String fileName;
  final String code;

  const GeneratedFile({required this.fileName, required this.code});

  factory GeneratedFile.fromJson(Map<String, dynamic> json) => GeneratedFile(
        fileName: _str(json['fileName'] ?? json['path'] ?? json['file']),
        code: (json['code'] ?? json['content'] ?? '').toString(),
      );

  Map<String, dynamic> toJson() => {'fileName': fileName, 'code': code};

  int get lineCount => code.isEmpty ? 0 : code.split('\n').length;
}

/// Output of the wp_execute stage.
class WpExecutionOutput {
  final List<GeneratedFile> files;
  final List<String> manualTasks;
  final String summary;

  const WpExecutionOutput({
    required this.files,
    this.manualTasks = const <String>[],
    this.summary = '',
  });

  factory WpExecutionOutput.fromJson(Map<String, dynamic> json) {
    final rawFiles = json['files'];
    final files = <GeneratedFile>[];
    if (rawFiles is List) {
      for (final f in rawFiles) {
        if (f is! Map) continue;
        final gf = GeneratedFile.fromJson(Map<String, dynamic>.from(f));
        if (gf.fileName.isEmpty) continue;
        files.add(gf);
      }
    }
    return WpExecutionOutput(
      files: files,
      manualTasks: _stringList(json['manualTasks']),
      summary: (json['summary'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'files': files.map((f) => f.toJson()).toList(growable: false),
        'manualTasks': manualTasks,
        'summary': summary,
      };

  String toPrettyJson() => _pretty.convert(toJson());
}

/// Output of the plan_review stage.
class PlanReviewOutput {
  final String verdict;
  final bool passed;
  final List<WorkPackage> followUpWorkPackages;
  final List<String> manualTasksToVerify;

  const PlanReviewOutput({
    required this.verdict,
    required this.passed,
    this.followUpWorkPackages = const <WorkPackage>[],
    this.manualTasksToVerify = const <String>[],
  });

  factory PlanReviewOutput.fromJson(Map<String, dynamic> json) {
    final rawPassed = json['passed'];
    final passed = rawPassed == true || (rawPassed is num && rawPassed >= 1) || _str(rawPassed) == '1';

    final raw = json['followUpWorkPackages'];
    final followUps = <WorkPackage>[];
    if (raw is List) {
      for (var i = 0; i < raw.length; i++) {
        final item = raw[i];
        if (item is! Map) continue;
        final wp = WorkPackage.fromJson(
          Map<String, dynamic>.from(item),
          fallbackIndex: i,
          source: WorkPackageSource.review,
        );
        if (wp.title.isEmpty) continue;
        followUps.add(wp.copyWith(status: WorkPackageStatus.pending));
      }
    }

    return PlanReviewOutput(
      verdict: (json['verdict'] ?? '').toString(),
      passed: passed,
      followUpWorkPackages: followUps,
      manualTasksToVerify: _stringList(json['manualTasksToVerify']),
    );
  }

  Map<String, dynamic> toJson() => {
        'verdict': verdict,
        'passed': passed,
        'followUpWorkPackages': followUpWorkPackages.map((w) => w.toAiJson()).toList(growable: false),
        'manualTasksToVerify': manualTasksToVerify,
      };

  String toPrettyJson() => _pretty.convert(toJson());
}

/// A plan as the AI drafts it (craft + revise stages). Turned into a
/// [WorkPlan] by the factory / [WorkPlan.applyRevision].
class PlanDraft {
  final String name;
  final String goal;
  final String valueMoment;
  final String coreRisk;
  final List<PlanAssumption> assumptions;
  final List<WorkPackage> workPackages;
  final String changeSummary;
  final String visualStrategy;
  final List<PlannedAsset> assetManifest;

  const PlanDraft({
    required this.name,
    required this.goal,
    required this.valueMoment,
    required this.coreRisk,
    required this.assumptions,
    required this.workPackages,
    this.changeSummary = '',
    this.visualStrategy = '',
    this.assetManifest = const <PlannedAsset>[],
  });

  static List<PlannedAsset> parseAssets(dynamic raw) {
    if (raw is! List) return const <PlannedAsset>[];
    final out = <PlannedAsset>[];
    final seen = <String>{};
    for (final item in raw) {
      if (item is! Map) continue;
      final a = PlannedAsset.fromJson(Map<String, dynamic>.from(item));
      if (a.path.isEmpty || a.path.contains('..')) continue;
      if (!seen.add(a.path.toLowerCase())) continue;
      out.add(a);
    }
    return out;
  }

  factory PlanDraft.fromJson(Map<String, dynamic> json, {required WorkPackageSource source}) {
    final rawAssumptions = json['assumptions'];
    final assumptions = <PlanAssumption>[];
    if (rawAssumptions is List) {
      for (var i = 0; i < rawAssumptions.length; i++) {
        final item = rawAssumptions[i];
        if (item is! Map) continue;
        final a = PlanAssumption.fromJson(Map<String, dynamic>.from(item), fallbackIndex: i);
        if (a.text.isEmpty) continue;
        assumptions.add(a);
      }
    }

    final rawWps = json['workPackages'];
    final wps = <WorkPackage>[];
    if (rawWps is List) {
      for (var i = 0; i < rawWps.length; i++) {
        final item = rawWps[i];
        if (item is! Map) continue;
        final wp = WorkPackage.fromJson(Map<String, dynamic>.from(item), fallbackIndex: i, source: source);
        if (wp.title.isEmpty) continue;
        wps.add(wp.copyWith(status: WorkPackageStatus.pending));
      }
    }

    return PlanDraft(
      name: _str(json['name']),
      goal: (json['goal'] ?? '').toString().trim(),
      valueMoment: (json['valueMoment'] ?? '').toString().trim(),
      coreRisk: (json['coreRisk'] ?? '').toString().trim(),
      assumptions: assumptions,
      workPackages: wps,
      changeSummary: (json['changeSummary'] ?? '').toString().trim(),
      visualStrategy: (json['visualStrategy'] ?? '').toString().trim(),
      assetManifest: parseAssets(json['assetManifest']),
    );
  }
}

// ---------------------------------------------------------------------------
// The artifact
// ---------------------------------------------------------------------------

class WorkPlan {
  final String id;
  final String name;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Anchor project root (meta-store key).
  final String projectRoot;
  final String configName;
  final List<String> scopeRelPaths;
  final String? sourceConversationId;

  final WorkPlanStatus status;
  final String goal;
  final String valueMoment;
  final String coreRisk;
  final List<PlanAssumption> assumptions;
  final List<WorkPackage> workPackages;
  final List<ManualTask> manualTasks;
  final List<PlanHistoryEntry> history;

  /// Markdown; `none` (or empty) = no visual layer (API work etc.).
  final String visualStrategy;
  final List<PlannedAsset> assetManifest;

  const WorkPlan({
    required this.id,
    required this.name,
    required this.createdAt,
    required this.updatedAt,
    required this.projectRoot,
    required this.configName,
    required this.scopeRelPaths,
    this.sourceConversationId,
    this.status = WorkPlanStatus.planned,
    required this.goal,
    required this.valueMoment,
    required this.coreRisk,
    required this.assumptions,
    required this.workPackages,
    this.manualTasks = const <ManualTask>[],
    this.history = const <PlanHistoryEntry>[],
    this.visualStrategy = '',
    this.assetManifest = const <PlannedAsset>[],
  });

  static String newId() => DateTime.now().microsecondsSinceEpoch.toString();

  factory WorkPlan.fromDraft(
    PlanDraft draft, {
    required String projectRoot,
    required String configName,
    required List<String> scopeRelPaths,
    String? sourceConversationId,
    required String prompt,
    String? id,
  }) {
    final now = DateTime.now();
    final wps = _renumberIfBroken(draft.workPackages);

    var manual = _collectManualTasks(wps, const <ManualTask>[]);
    manual = _addAssetTasks(manual, draft.assetManifest);

    return WorkPlan(
      id: id ?? newId(),
      name: draft.name.isEmpty ? 'Work plan ${_shortDate(now)}' : draft.name,
      createdAt: now,
      updatedAt: now,
      projectRoot: projectRoot,
      configName: configName,
      scopeRelPaths: List.unmodifiable(scopeRelPaths.map(_normRel)),
      sourceConversationId: sourceConversationId,
      status: WorkPlanStatus.planned,
      goal: draft.goal,
      valueMoment: draft.valueMoment,
      coreRisk: draft.coreRisk,
      assumptions: List.unmodifiable(draft.assumptions),
      workPackages: List.unmodifiable(wps),
      manualTasks: List.unmodifiable(manual),
      visualStrategy: draft.visualStrategy,
      assetManifest: List.unmodifiable(draft.assetManifest),
      history: [
        PlanHistoryEntry(
          at: now,
          kind: 'craft',
          prompt: prompt,
          summary: draft.changeSummary.isEmpty
              ? 'Plan crafted with ${wps.length} work packages, ${draft.assumptions.length} assumptions '
                  'and ${draft.assetManifest.length} planned asset(s).'
              : draft.changeSummary,
        ),
      ],
    );
  }

  factory WorkPlan.fromJson(Map<String, dynamic> json) {
    final rawA = json['assumptions'];
    final assumptions = <PlanAssumption>[];
    if (rawA is List) {
      for (var i = 0; i < rawA.length; i++) {
        final item = rawA[i];
        if (item is Map) {
          assumptions.add(PlanAssumption.fromJson(Map<String, dynamic>.from(item), fallbackIndex: i));
        }
      }
    }

    final rawW = json['workPackages'];
    final wps = <WorkPackage>[];
    if (rawW is List) {
      for (var i = 0; i < rawW.length; i++) {
        final item = rawW[i];
        if (item is Map) wps.add(WorkPackage.fromJson(Map<String, dynamic>.from(item), fallbackIndex: i));
      }
    }
    wps.sort((a, b) => a.index.compareTo(b.index));

    final rawM = json['manualTasks'];
    final manual = <ManualTask>[];
    if (rawM is List) {
      for (final item in rawM) {
        if (item is Map) {
          final t = ManualTask.fromJson(Map<String, dynamic>.from(item));
          if (t.text.isNotEmpty) manual.add(t);
        }
      }
    }

    final rawH = json['history'];
    final history = <PlanHistoryEntry>[];
    if (rawH is List) {
      for (final item in rawH) {
        if (item is Map) history.add(PlanHistoryEntry.fromJson(Map<String, dynamic>.from(item)));
      }
    }

    final now = DateTime.now();

    return WorkPlan(
      id: _str(json['id']).isEmpty ? newId() : _str(json['id']),
      name: _str(json['name']),
      createdAt: _dateOf(json['createdAt']) ?? now,
      updatedAt: _dateOf(json['updatedAt']) ?? now,
      projectRoot: _str(json['projectRoot']),
      configName: _str(json['configName']),
      scopeRelPaths: List.unmodifiable(_stringList(json['scopeRelPaths'])),
      sourceConversationId:
          _str(json['sourceConversationId']).isEmpty ? null : _str(json['sourceConversationId']),
      status: _enumByName(WorkPlanStatus.values, json['status'], WorkPlanStatus.planned),
      goal: (json['goal'] ?? '').toString(),
      valueMoment: (json['valueMoment'] ?? '').toString(),
      coreRisk: (json['coreRisk'] ?? '').toString(),
      assumptions: List.unmodifiable(assumptions),
      workPackages: List.unmodifiable(wps),
      manualTasks: List.unmodifiable(manual),
      history: List.unmodifiable(history),
      visualStrategy: (json['visualStrategy'] ?? '').toString(),
      assetManifest: List.unmodifiable(PlanDraft.parseAssets(json['assetManifest'])),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'projectRoot': projectRoot,
        'configName': configName,
        'scopeRelPaths': scopeRelPaths,
        'sourceConversationId': sourceConversationId,
        'status': status.name,
        'goal': goal,
        'valueMoment': valueMoment,
        'coreRisk': coreRisk,
        'visualStrategy': visualStrategy,
        'assetManifest': assetManifest.map((a) => a.toJson()).toList(growable: false),
        'assumptions': assumptions.map((a) => a.toJson()).toList(growable: false),
        'workPackages': workPackages.map((w) => w.toJson()).toList(growable: false),
        'manualTasks': manualTasks.map((m) => m.toJson()).toList(growable: false),
        'history': history.map((h) => h.toJson()).toList(growable: false),
      };

  String toPrettyJson() => _pretty.convert(toJson());

  /// What the revise / review stages see: no tool bookkeeping, no history.
  Map<String, dynamic> toAiJson() => {
        'name': name,
        'configName': configName,
        'scopeRelPaths': scopeRelPaths,
        'goal': goal,
        'valueMoment': valueMoment,
        'coreRisk': coreRisk,
        'visualStrategy': visualStrategy,
        'assetManifest': assetManifest.map((a) => a.toJson()).toList(growable: false),
        'assumptions': assumptions.map((a) => a.toJson()).toList(growable: false),
        'workPackages': workPackages.map((w) => w.toAiJson()).toList(growable: false),
        'manualTasks': manualTasks
            .map((m) => {'text': m.text, 'wpIndex': m.wpIndex, 'done': m.done})
            .toList(growable: false),
      };

  String toAiPrettyJson() => _pretty.convert(toAiJson());

  // ---------------------------------------------------------------------
  // Derived state
  // ---------------------------------------------------------------------

  int get appliedCount => workPackages.where((w) => w.status == WorkPackageStatus.applied).length;
  int get doneCount => workPackages.where((w) => w.isDone).length;
  int get pendingCount => workPackages.where((w) => w.status == WorkPackageStatus.pending).length;
  int get openAssumptionCount => assumptions.where((a) => a.isOpen).length;
  int get openManualTaskCount => manualTasks.where((m) => !m.done).length;

  bool get hasVisualLayer {
    final v = visualStrategy.trim().toLowerCase();
    return assetManifest.isNotEmpty || (v.isNotEmpty && v != 'none' && v != '(none)');
  }

  List<PlanAssumption> get openAssumptions => assumptions.where((a) => a.isOpen).toList(growable: false);

  List<WorkPackage> get appliedWorkPackages =>
      workPackages.where((w) => w.status == WorkPackageStatus.applied).toList(growable: false);

  WorkPackage? get nextPendingWp {
    for (final w in workPackages) {
      if (w.status == WorkPackageStatus.pending) return w;
    }
    return null;
  }

  WorkPackage? wpByIndex(int index) {
    for (final w in workPackages) {
      if (w.index == index) return w;
    }
    return null;
  }

  /// Manual-mode guard: a generated-but-not-applied WP means the snapshot the
  /// next executor would see does not contain the previous package.
  WorkPackage? get generatedNotApplied {
    for (final w in workPackages) {
      if (w.status == WorkPackageStatus.generated) return w;
    }
    return null;
  }

  bool get hasRunningWp => workPackages.any((w) => w.status == WorkPackageStatus.running);

  bool get allWorkPackagesDone => workPackages.isNotEmpty && workPackages.every((w) => w.isDone);

  String get progressLabel => '$doneCount/${workPackages.length} WPs done';

  WorkPlanStatus computeStatus() {
    if (workPackages.isEmpty) return WorkPlanStatus.planned;
    if (allWorkPackagesDone) return WorkPlanStatus.done;
    if (workPackages
        .any((w) => w.status != WorkPackageStatus.pending && w.status != WorkPackageStatus.failed)) {
      return WorkPlanStatus.executing;
    }
    return WorkPlanStatus.planned;
  }

  /// Non-null when the active config differs from the one the plan was built on.
  String? configDriftHint(ProjectConfigSnapshot snapshot) {
    final issues = <String>[];

    if (snapshot.configName != configName) {
      issues.add('config "$configName" → now "${snapshot.configName}"');
    }

    final now = snapshot.activeFolderRelPaths.map(_normRel).toSet();
    final then = scopeRelPaths.map(_normRel).toSet();

    if (now.length != then.length || !now.containsAll(then)) {
      issues.add('scopes [${then.join(', ')}] → now [${now.join(', ')}]');
    }

    return issues.isEmpty ? null : issues.join('; ');
  }

  // ---------------------------------------------------------------------
  // Mutations (return new instances)
  // ---------------------------------------------------------------------

  WorkPlan copyWith({
    String? name,
    DateTime? updatedAt,
    String? configName,
    List<String>? scopeRelPaths,
    String? sourceConversationId,
    WorkPlanStatus? status,
    String? goal,
    String? valueMoment,
    String? coreRisk,
    List<PlanAssumption>? assumptions,
    List<WorkPackage>? workPackages,
    List<ManualTask>? manualTasks,
    List<PlanHistoryEntry>? history,
    String? visualStrategy,
    List<PlannedAsset>? assetManifest,
  }) {
    return WorkPlan(
      id: id,
      name: name ?? this.name,
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
      projectRoot: projectRoot,
      configName: configName ?? this.configName,
      scopeRelPaths: scopeRelPaths == null ? this.scopeRelPaths : List.unmodifiable(scopeRelPaths),
      sourceConversationId: sourceConversationId ?? this.sourceConversationId,
      status: status ?? this.status,
      goal: goal ?? this.goal,
      valueMoment: valueMoment ?? this.valueMoment,
      coreRisk: coreRisk ?? this.coreRisk,
      assumptions: assumptions == null ? this.assumptions : List.unmodifiable(assumptions),
      workPackages: workPackages == null ? this.workPackages : List.unmodifiable(workPackages),
      manualTasks: manualTasks == null ? this.manualTasks : List.unmodifiable(manualTasks),
      history: history == null ? this.history : List.unmodifiable(history),
      visualStrategy: visualStrategy ?? this.visualStrategy,
      assetManifest: assetManifest == null ? this.assetManifest : List.unmodifiable(assetManifest),
    );
  }

  WorkPlan withComputedStatus() => copyWith(status: computeStatus(), updatedAt: updatedAt);

  WorkPlan addHistory(String kind, {String prompt = '', String summary = ''}) {
    return copyWith(
      history: [
        ...history,
        PlanHistoryEntry(at: DateTime.now(), kind: kind, prompt: prompt, summary: summary)
      ],
    );
  }

  /// Merges a revised draft. Protected packages (running/generated/applied/
  /// skipped) survive untouched, pending/failed ones are replaced by the draft,
  /// new packages get fresh indexes, assumption statuses never regress to open.
  /// Asset manifest: a non-empty draft manifest replaces ours (the AI sends
  /// the full list); an empty one keeps ours (conservative — assets already on
  /// disk are never "unplanned" by an omission).
  WorkPlan applyRevision(PlanDraft draft, {required String prompt}) {
    final existingByIndex = <int, WorkPackage>{for (final w in workPackages) w.index: w};
    final protectedByIndex = <int, WorkPackage>{
      for (final w in workPackages)
        if (w.isProtectedFromRevision) w.index: w
    };

    final merged = <int, WorkPackage>{...protectedByIndex};
    var nextFree = _maxIndex(workPackages) + 1;

    for (final d in draft.workPackages) {
      var idx = d.index;

      if (idx >= 1 && protectedByIndex.containsKey(idx)) {
        // Historical package re-sent by the AI: ours wins.
        continue;
      }

      if (idx < 1 || merged.containsKey(idx)) {
        idx = nextFree++;
      } else if (idx >= nextFree) {
        nextFree = idx + 1;
      }

      final existing = existingByIndex[idx];
      merged[idx] = d.copyWith(
        index: idx,
        status: WorkPackageStatus.pending,
        source: existing == null ? WorkPackageSource.revise : existing.source,
      );
    }

    final wps = merged.values.toList()..sort((a, b) => a.index.compareTo(b.index));
    final assets = draft.assetManifest.isEmpty ? assetManifest : draft.assetManifest;

    var manual = _collectManualTasks(wps, manualTasks);
    manual = _addAssetTasks(manual, assets);

    final summary =
        draft.changeSummary.isEmpty ? 'Plan revised (${wps.length} work packages).' : draft.changeSummary;

    return copyWith(
      name: draft.name.isEmpty ? name : draft.name,
      goal: draft.goal.isEmpty ? goal : draft.goal,
      valueMoment: draft.valueMoment.isEmpty ? valueMoment : draft.valueMoment,
      coreRisk: draft.coreRisk.isEmpty ? coreRisk : draft.coreRisk,
      visualStrategy: draft.visualStrategy.isEmpty ? visualStrategy : draft.visualStrategy,
      assetManifest: assets,
      assumptions: _mergeAssumptions(draft.assumptions),
      workPackages: wps,
      manualTasks: manual,
      history: [
        ...history,
        PlanHistoryEntry(at: DateTime.now(), kind: 'revise', prompt: prompt, summary: summary),
      ],
    ).withComputedStatus();
  }

  /// Appends review follow-ups as pending packages (source: review).
  WorkPlan appendFollowUps(List<WorkPackage> followUps, {required String prompt, required String summary}) {
    if (followUps.isEmpty) {
      return addHistory('review', prompt: prompt, summary: summary);
    }

    var next = _maxIndex(workPackages) + 1;
    final added = <WorkPackage>[];
    for (final f in followUps) {
      added.add(
          f.copyWith(index: next++, status: WorkPackageStatus.pending, source: WorkPackageSource.review));
    }

    final wps = [...workPackages, ...added]..sort((a, b) => a.index.compareTo(b.index));

    return copyWith(
      workPackages: wps,
      manualTasks: _collectManualTasks(wps, manualTasks),
      history: [
        ...history,
        PlanHistoryEntry(
          at: DateTime.now(),
          kind: 'followups',
          prompt: prompt,
          summary: '$summary\n\nAppended ${added.length} follow-up work package(s): '
              '${added.map((w) => 'WP ${w.index} ${w.title}').join(', ')}.',
        ),
      ],
    ).withComputedStatus();
  }

  WorkPlan markWp(
    int index, {
    required WorkPackageStatus status,
    String? resultJobId,
    String? outputFile,
    DateTime? appliedAt,
    String? executionSummary,
    List<String> parkedManualTasks = const <String>[],
    String? historyKind,
    String historySummary = '',
  }) {
    final wps = workPackages.map((w) {
      if (w.index != index) return w;
      return w.copyWith(
        status: status,
        resultJobId: resultJobId,
        outputFile: outputFile,
        appliedAt: appliedAt,
        executionSummary: executionSummary,
      );
    }).toList(growable: false);

    var manual = manualTasks;
    if (parkedManualTasks.isNotEmpty) {
      manual = _addManualTasks(manual, parkedManualTasks, index);
    }

    var next = copyWith(workPackages: wps, manualTasks: manual);
    if (historyKind != null) {
      next = next.addHistory(historyKind, summary: historySummary);
    }
    return next.withComputedStatus();
  }

  WorkPlan addManualTasks(List<String> texts, {int? wpIndex}) {
    return copyWith(manualTasks: _addManualTasks(manualTasks, texts, wpIndex));
  }

  WorkPlan setManualTaskDone(int position, bool done) {
    if (position < 0 || position >= manualTasks.length) return this;
    final list = List<ManualTask>.from(manualTasks);
    list[position] = list[position].copyWith(done: done);
    return copyWith(manualTasks: list);
  }

  /// Marks the manual task belonging to an asset done/undone (Assets tab).
  WorkPlan setAssetTaskDone(PlannedAsset asset, bool done) {
    final key = asset.toManualTaskText().trim().toLowerCase();
    final list =
        manualTasks.map((m) => m.dedupeKey == key ? m.copyWith(done: done) : m).toList(growable: false);
    return copyWith(manualTasks: list);
  }

  WorkPlan confirmAllOpenAssumptions() {
    final list = assumptions
        .map((a) => a.isOpen ? a.copyWith(status: AssumptionStatus.confirmed) : a)
        .toList(growable: false);
    return copyWith(assumptions: list).addHistory(
      'assumptions',
      summary: 'All open assumptions confirmed (recommendations accepted).',
    );
  }

  WorkPlan updateAssumption(String id, {AssumptionStatus? status, String? userNote}) {
    final list = assumptions
        .map((a) => a.id == id ? a.copyWith(status: status, userNote: userNote) : a)
        .toList(growable: false);
    return copyWith(assumptions: list);
  }

  // ---------------------------------------------------------------------
  // Prompt context
  // ---------------------------------------------------------------------

  /// Human/AI readable overview. Used as context section for discussions and
  /// as the persisted `craft_*.md` / `revise_*.md` report.
  String toContextMarkdown({bool includeDetails = false, bool includeHistory = false}) {
    final sb = StringBuffer()
      ..writeln('# Work plan: $name')
      ..writeln()
      ..writeln('- Status: ${status.name} · $progressLabel · $openAssumptionCount assumption(s) open · '
          '$openManualTaskCount manual task(s) open')
      ..writeln('- Config: $configName · scopes: ${scopeRelPaths.map((s) => s.isEmpty ? '.' : s).join(', ')}')
      ..writeln()
      ..writeln('## Goal')
      ..writeln(goal.trim().isEmpty ? '(none)' : goal.trim())
      ..writeln()
      ..writeln('## Value moment')
      ..writeln(valueMoment.trim().isEmpty ? '(none)' : valueMoment.trim())
      ..writeln()
      ..writeln('## Core risk')
      ..writeln(coreRisk.trim().isEmpty ? '(none)' : coreRisk.trim())
      ..writeln()
      ..writeln('## Visual strategy')
      ..writeln(visualStrategy.trim().isEmpty ? '(none)' : visualStrategy.trim())
      ..writeln()
      ..writeln('## Asset manifest (${assetManifest.length})');

    if (assetManifest.isEmpty) {
      sb.writeln('(none)');
    } else {
      for (final a in assetManifest) {
        sb.writeln(a.toPromptLine());
      }
    }

    sb
      ..writeln()
      ..writeln('## Assumptions');

    if (assumptions.isEmpty) {
      sb.writeln('(none)');
    } else {
      for (final a in assumptions) {
        sb.writeln(a.toPromptLine());
      }
    }

    sb
      ..writeln()
      ..writeln('## Work packages');

    if (workPackages.isEmpty) {
      sb.writeln('(none)');
    } else {
      for (final w in workPackages) {
        sb.writeln(w.toPromptBlock(includeDetails: includeDetails));
        if (w.executionSummary.trim().isNotEmpty) {
          sb
            ..writeln('Execution summary:')
            ..writeln(w.executionSummary.trim())
            ..writeln();
        }
      }
    }

    sb.writeln('## Manual tasks (parked)');
    if (manualTasks.isEmpty) {
      sb.writeln('(none)');
    } else {
      for (final m in manualTasks) {
        final wp = m.wpIndex == null ? '' : ' (WP ${m.wpIndex})';
        sb.writeln('- [${m.done ? 'x' : ' '}] ${m.text}$wp');
      }
    }

    if (includeHistory && history.isNotEmpty) {
      sb
        ..writeln()
        ..writeln('## History');
      for (final h in history) {
        sb.writeln('- ${h.at.toIso8601String()} · ${h.kind}: ${h.summary.replaceAll('\n', ' ').trim()}');
      }
    }

    return sb.toString();
  }

  /// The PLANNED ASSETS block for executors / reviewers.
  String plannedAssetsBlock() {
    if (assetManifest.isEmpty) return '';
    final sb = StringBuffer()
      ..writeln(
          '### PLANNED ASSETS (paths are the contract — reference them exactly; files may not exist on disk yet, code must tolerate that) ###');
    if (visualStrategy.trim().isNotEmpty) sb.writeln('Visual strategy: ${visualStrategy.trim()}');
    for (final a in assetManifest) {
      sb.writeln(a.toPromptLine());
    }
    sb.writeln('### END PLANNED ASSETS ###');
    return sb.toString();
  }

  // ---------------------------------------------------------------------
  // Internals
  // ---------------------------------------------------------------------

  List<PlanAssumption> _mergeAssumptions(List<PlanAssumption> drafted) {
    final existingById = <String, PlanAssumption>{for (final a in assumptions) a.id: a};
    final out = <PlanAssumption>[];
    final seen = <String>{};

    for (final d in drafted) {
      final existing = existingById[d.id];
      var status = d.status;
      var note = d.userNote;

      if (existing != null) {
        if (status == AssumptionStatus.open && !existing.isOpen) status = existing.status;
        if (note.isEmpty) note = existing.userNote;
      }

      var id = d.id;
      while (!seen.add(id)) {
        id = '${id}_';
      }

      out.add(PlanAssumption(
        id: id,
        text: d.text,
        recommendation: d.recommendation,
        status: status,
        userNote: note,
      ));
    }

    return out;
  }

  static List<ManualTask> _collectManualTasks(List<WorkPackage> wps, List<ManualTask> existing) {
    var out = List<ManualTask>.from(existing);
    for (final w in wps) {
      out = _addManualTasks(out, w.manualTasks, w.index);
    }
    return out;
  }

  static List<ManualTask> _addAssetTasks(List<ManualTask> current, List<PlannedAsset> assets) {
    if (assets.isEmpty) return current;
    return _addManualTasks(current, assets.map((a) => a.toManualTaskText()).toList(growable: false), null);
  }

  static List<ManualTask> _addManualTasks(List<ManualTask> current, List<String> texts, int? wpIndex) {
    final out = List<ManualTask>.from(current);
    final seen = out.map((m) => m.dedupeKey).toSet();

    for (final raw in texts) {
      final t = raw.trim();
      if (t.isEmpty) continue;
      if (!seen.add(t.toLowerCase())) continue;
      out.add(ManualTask(text: t, wpIndex: wpIndex));
    }

    return out;
  }

  static int _maxIndex(List<WorkPackage> wps) {
    var max = 0;
    for (final w in wps) {
      if (w.index > max) max = w.index;
    }
    return max;
  }

  /// Craft stage only: if the AI returned duplicate or non-positive indexes,
  /// renumber in list order. Revisions handle indexes individually.
  static List<WorkPackage> _renumberIfBroken(List<WorkPackage> wps) {
    final seen = <int>{};
    var broken = false;
    for (final w in wps) {
      if (w.index < 1 || !seen.add(w.index)) {
        broken = true;
        break;
      }
    }

    if (!broken) {
      final sorted = List<WorkPackage>.from(wps)..sort((a, b) => a.index.compareTo(b.index));
      return sorted;
    }

    final out = <WorkPackage>[];
    for (var i = 0; i < wps.length; i++) {
      out.add(wps[i].copyWith(index: i + 1));
    }
    return out;
  }

  static String _shortDate(DateTime dt) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)} ${two(dt.hour)}:${two(dt.minute)}';
  }
}
