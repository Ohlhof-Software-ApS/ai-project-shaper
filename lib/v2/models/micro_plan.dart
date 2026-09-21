import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/v2/models/v2_json.dart';
import 'package:ai_project_shaper/v2/models/wp_contract.dart';

/// Micro Shaper v2: the sidecar of a v1 [WorkPlan].
///
/// The plan itself stays a normal `WorkPlan` (same store, same Assets tab,
/// same WP outputs) so v1 and v2 can execute the same plan for an A/B. This
/// sidecar carries what v2 adds: the externalised big picture (system spec,
/// value/money moment, requirements ledger), the per-WP contracts, gate and
/// verify results, the paths each WP actually wrote, spec amendments and the
/// stage log.
///
/// Storage (see MicroPlanStore):
///   <meta>/<project>/workplan_<id>/micro/microplan.json
///
/// Immutable; every mutation returns a new instance with a fresh `updatedAt`.

enum MicroCheckpoint { specPending, specAccepted }

enum RequirementPriority { must, should }

enum RequirementStatus { open, inProgress, satisfied, missing, deferred }

enum CriterionStatus { pass, fail, unclear }

/// One cell of the ledger matrix (requirement × WP) — the data behind the UI.
enum LedgerCell { none, planned, inProgress, satisfied, missing }

String _normId(String id) => id.trim().toUpperCase();

RequirementPriority _priorityOf(dynamic raw) {
  final s = v2Str(raw).toLowerCase();
  if (s.startsWith('should') || s.startsWith('nice') || s.startsWith('could') || s.startsWith('may')) {
    return RequirementPriority.should;
  }
  return RequirementPriority.must;
}

List<int> _addIndex(List<int> list, int index) {
  if (list.contains(index)) return list;
  final out = List<int>.from(list)..add(index);
  out.sort();
  return out;
}

// ---------------------------------------------------------------------------
// Requirements
// ---------------------------------------------------------------------------

class Requirement {
  /// `R1`..`Rn` — upper-cased, the contract between all stages.
  final String id;
  final String text;
  final RequirementPriority priority;

  /// Where it came from (intent sentence, assumption id, executor amendment).
  final String source;
  final RequirementStatus status;

  /// `path:line` citations collected from verify results.
  final List<String> citations;

  /// WPs that planned, worked on or verified this requirement.
  final List<int> wpIndexes;

  const Requirement({
    required this.id,
    required this.text,
    this.priority = RequirementPriority.must,
    this.source = '',
    this.status = RequirementStatus.open,
    this.citations = const <String>[],
    this.wpIndexes = const <int>[],
  });

  bool get isMust => priority == RequirementPriority.must;
  bool get isSatisfied => status == RequirementStatus.satisfied;

  /// Not satisfied and not deferred.
  bool get isOpen => status != RequirementStatus.satisfied && status != RequirementStatus.deferred;

  factory Requirement.fromJson(Map<String, dynamic> json, {int? fallbackIndex}) {
    var id = _normId(v2Str(json['id']));
    if (id.isEmpty) id = 'R${(fallbackIndex ?? 0) + 1}';
    return Requirement(
      id: id,
      text: v2Str(json['text'] ?? json['requirement'] ?? json['description']),
      priority: _priorityOf(json['priority']),
      source: v2Str(json['source']),
      status: v2EnumByName(RequirementStatus.values, json['status'], RequirementStatus.open),
      citations: v2StringList(json['citations']),
      wpIndexes: List.unmodifiable(List<int>.from(v2IntList(json['wpIndexes']))..sort()),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'priority': priority.name,
        'source': source,
        'status': status.name,
        'citations': citations,
        'wpIndexes': wpIndexes,
      };

  Requirement copyWith({
    String? text,
    RequirementPriority? priority,
    String? source,
    RequirementStatus? status,
    List<String>? citations,
    List<int>? wpIndexes,
  }) {
    return Requirement(
      id: id,
      text: text ?? this.text,
      priority: priority ?? this.priority,
      source: source ?? this.source,
      status: status ?? this.status,
      citations: citations ?? this.citations,
      wpIndexes: wpIndexes ?? this.wpIndexes,
    );
  }

  /// `- R12 [must][satisfied] text (WP 3, 5) cites: path:line`
  String toLedgerLine() {
    final sb = StringBuffer('- $id [${priority.name}][${status.name}] $text');
    if (wpIndexes.isNotEmpty) {
      final sorted = List<int>.from(wpIndexes)..sort();
      sb.write(' (WP ${sorted.join(', ')})');
    }
    if (citations.isNotEmpty) sb.write(' cites: ${citations.join(', ')}');
    return sb.toString();
  }
}

/// A fact an executor learned that the spec did not know (appended, never
/// edited).
class SpecAmendment {
  final int wpIndex;
  final DateTime at;
  final String text;

  const SpecAmendment({required this.wpIndex, required this.at, required this.text});

  factory SpecAmendment.fromJson(Map<String, dynamic> json) => SpecAmendment(
        wpIndex: v2IntOf(json['wpIndex'], 0),
        at: v2DateOf(json['at']) ?? DateTime.fromMillisecondsSinceEpoch(0),
        text: (json['text'] ?? '').toString().trim(),
      );

  Map<String, dynamic> toJson() => {'wpIndex': wpIndex, 'at': at.toIso8601String(), 'text': text};
}

// ---------------------------------------------------------------------------
// Verify / gate / log
// ---------------------------------------------------------------------------

class CriterionVerdict {
  final String criterion;
  final CriterionStatus status;

  /// `path:line` where the criterion is implemented (empty for fail/unclear).
  final String citation;
  final String note;

  const CriterionVerdict({
    required this.criterion,
    required this.status,
    this.citation = '',
    this.note = '',
  });

  bool get passed => status == CriterionStatus.pass;

  factory CriterionVerdict.fromJson(Map<String, dynamic> json) => CriterionVerdict(
        criterion: v2Str(json['criterion']),
        status: v2EnumByName(CriterionStatus.values, json['status'], CriterionStatus.unclear),
        citation: v2Str(json['citation']),
        note: v2Str(json['note']),
      );

  Map<String, dynamic> toJson() => {
        'criterion': criterion,
        'status': status.name,
        'citation': citation,
        'note': note,
      };
}

/// The verifier's verdict on one attempt of one WP.
class WpVerifyResult {
  final DateTime at;
  final int attempt;
  final bool passed;
  final List<CriterionVerdict> criteria;
  final List<String> satisfiedRequirementIds;
  final List<String> missingRequirementIds;

  /// Places where the WP deviates from what its contract provides/consumes.
  final List<String> seamDeviations;

  /// What the fix call must do (empty when passed).
  final String fixInstructions;
  final String rawSummary;

  const WpVerifyResult({
    required this.at,
    required this.attempt,
    required this.passed,
    this.criteria = const <CriterionVerdict>[],
    this.satisfiedRequirementIds = const <String>[],
    this.missingRequirementIds = const <String>[],
    this.seamDeviations = const <String>[],
    this.fixInstructions = '',
    this.rawSummary = '',
  });

  factory WpVerifyResult.fromJson(Map<String, dynamic> json) {
    final rawCriteria = json['criteria'];
    final criteria = <CriterionVerdict>[];
    if (rawCriteria is List) {
      for (final c in rawCriteria) {
        if (c is Map) criteria.add(CriterionVerdict.fromJson(Map<String, dynamic>.from(c)));
      }
    }
    return WpVerifyResult(
      at: v2DateOf(json['at']) ?? DateTime.fromMillisecondsSinceEpoch(0),
      attempt: v2IntOf(json['attempt'], 1),
      passed: v2Bool(json['passed'], false),
      criteria: List.unmodifiable(criteria),
      satisfiedRequirementIds:
          v2StringList(json['satisfiedRequirementIds']).map(_normId).toList(growable: false),
      missingRequirementIds: v2StringList(json['missingRequirementIds']).map(_normId).toList(growable: false),
      seamDeviations: v2StringList(json['seamDeviations']),
      fixInstructions: (json['fixInstructions'] ?? '').toString().trim(),
      rawSummary: (json['rawSummary'] ?? '').toString().trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'at': at.toIso8601String(),
        'attempt': attempt,
        'passed': passed,
        'criteria': criteria.map((c) => c.toJson()).toList(growable: false),
        'satisfiedRequirementIds': satisfiedRequirementIds,
        'missingRequirementIds': missingRequirementIds,
        'seamDeviations': seamDeviations,
        'fixInstructions': fixInstructions,
        'rawSummary': rawSummary,
      };

  int get passCount => criteria.where((c) => c.passed).length;
  int get failCount => criteria.where((c) => c.status == CriterionStatus.fail).length;

  /// Citations of passing criteria that mention [requirementId] (as a word).
  List<String> citationsFor(String requirementId) {
    final id = _normId(requirementId);
    if (id.isEmpty) return const <String>[];
    final re = RegExp('\\b${RegExp.escape(id)}\\b', caseSensitive: false);
    final out = <String>[];
    for (final c in criteria) {
      if (!c.passed || c.citation.isEmpty) continue;
      if (re.hasMatch(c.criterion) || re.hasMatch(c.note)) {
        if (!out.contains(c.citation)) out.add(c.citation);
      }
    }
    return out;
  }

  /// `attempt 2 · PASSED · 7/8 criteria`
  String get label =>
      'attempt $attempt · ${passed ? 'PASSED' : 'NOT PASSED'} · $passCount/${criteria.length} criteria';
}

/// One run of a project's `verifyCommand` after a WP was applied.
class GateResult {
  final DateTime at;
  final int attempt;
  final String projectRoot;
  final String command;
  final int exitCode;

  /// Last lines of combined stdout/stderr.
  final String tail;

  const GateResult({
    required this.at,
    required this.attempt,
    required this.projectRoot,
    required this.command,
    required this.exitCode,
    this.tail = '',
  });

  bool get ok => exitCode == 0;

  factory GateResult.fromJson(Map<String, dynamic> json) => GateResult(
        at: v2DateOf(json['at']) ?? DateTime.fromMillisecondsSinceEpoch(0),
        attempt: v2IntOf(json['attempt'], 1),
        projectRoot: v2Str(json['projectRoot']),
        command: v2Str(json['command']),
        exitCode: v2IntOf(json['exitCode'], -1),
        tail: (json['tail'] ?? '').toString(),
      );

  Map<String, dynamic> toJson() => {
        'at': at.toIso8601String(),
        'attempt': attempt,
        'projectRoot': projectRoot,
        'command': command,
        'exitCode': exitCode,
        'tail': tail,
      };

  String get label => '`$command` → exit $exitCode${ok ? ' (green)' : ' (RED)'}';
}

/// One stage call (the v2 call log entry).
class StageLogEntry {
  final DateTime at;
  final String stage;
  final int? wpIndex;
  final String provider;
  final String model;
  final String contextMode;
  final int fullFiles;
  final int surfaceFiles;
  final int inputTokens;
  final int outputTokens;
  final int durationMs;
  final int retries;

  const StageLogEntry({
    required this.at,
    required this.stage,
    this.wpIndex,
    this.provider = '',
    this.model = '',
    this.contextMode = '',
    this.fullFiles = 0,
    this.surfaceFiles = 0,
    this.inputTokens = 0,
    this.outputTokens = 0,
    this.durationMs = 0,
    this.retries = 0,
  });

  factory StageLogEntry.fromJson(Map<String, dynamic> json) => StageLogEntry(
        at: v2DateOf(json['at']) ?? DateTime.fromMillisecondsSinceEpoch(0),
        stage: v2Str(json['stage']),
        wpIndex: json['wpIndex'] == null ? null : v2IntOf(json['wpIndex'], 0),
        provider: v2Str(json['provider']),
        model: v2Str(json['model']),
        contextMode: v2Str(json['contextMode']),
        fullFiles: v2IntOf(json['fullFiles'], 0),
        surfaceFiles: v2IntOf(json['surfaceFiles'], 0),
        inputTokens: v2IntOf(json['inputTokens'], 0),
        outputTokens: v2IntOf(json['outputTokens'], 0),
        durationMs: v2IntOf(json['durationMs'], 0),
        retries: v2IntOf(json['retries'], 0),
      );

  Map<String, dynamic> toJson() => {
        'at': at.toIso8601String(),
        'stage': stage,
        'wpIndex': wpIndex,
        'provider': provider,
        'model': model,
        'contextMode': contextMode,
        'fullFiles': fullFiles,
        'surfaceFiles': surfaceFiles,
        'inputTokens': inputTokens,
        'outputTokens': outputTokens,
        'durationMs': durationMs,
        'retries': retries,
      };

  Duration get duration => Duration(milliseconds: durationMs);

  String get label =>
      '$stage${wpIndex == null ? '' : ' · WP $wpIndex'} · ${model.isEmpty ? provider : model}';
}

/// One row of the ledger matrix.
class LedgerRow {
  final Requirement requirement;
  final Map<int, LedgerCell> cells;

  const LedgerRow({required this.requirement, required this.cells});
}

// ---------------------------------------------------------------------------
// The sidecar
// ---------------------------------------------------------------------------

class MicroPlan {
  final String workPlanId;

  /// Anchor project root (meta-store key), same as the WorkPlan's.
  final String projectRoot;
  final DateTime createdAt;
  final DateTime updatedAt;
  final MicroCheckpoint checkpoint;

  /// Markdown: module map, data model, seams between projects, conventions.
  final String systemSpec;
  final List<Requirement> requirements;
  final List<SpecAmendment> specAmendments;
  final Map<int, WpContract> contracts;
  final Map<int, List<WpVerifyResult>> verifyResults;
  final Map<int, List<GateResult>> gateResults;

  /// Effective-root relative paths ACTUALLY written per WP (from apply
  /// reports), cumulative over rounds and re-runs — the basis for final
  /// gates and manual review, also after a reload or a stepped WP.
  final Map<int, List<String>> writtenPaths;
  final List<StageLogEntry> stageLog;

  /// The routing table as it was when the run started (stage → provider/model).
  final Map<String, dynamic> routingSnapshot;
  final String valueMoment;
  final String moneyMoment;

  const MicroPlan({
    required this.workPlanId,
    required this.projectRoot,
    required this.createdAt,
    required this.updatedAt,
    this.checkpoint = MicroCheckpoint.specPending,
    this.systemSpec = '',
    this.requirements = const <Requirement>[],
    this.specAmendments = const <SpecAmendment>[],
    this.contracts = const <int, WpContract>{},
    this.verifyResults = const <int, List<WpVerifyResult>>{},
    this.gateResults = const <int, List<GateResult>>{},
    this.writtenPaths = const <int, List<String>>{},
    this.stageLog = const <StageLogEntry>[],
    this.routingSnapshot = const <String, dynamic>{},
    this.valueMoment = '',
    this.moneyMoment = '',
  });

  factory MicroPlan.fresh({
    required String workPlanId,
    required String projectRoot,
    String valueMoment = '',
    String moneyMoment = '',
  }) {
    final now = DateTime.now();
    return MicroPlan(
      workPlanId: workPlanId,
      projectRoot: projectRoot,
      createdAt: now,
      updatedAt: now,
      valueMoment: valueMoment,
      moneyMoment: moneyMoment,
    );
  }

  /// A fresh sidecar for an existing v1 plan (value moment carried over).
  factory MicroPlan.forPlan(WorkPlan plan, {String moneyMoment = ''}) => MicroPlan.fresh(
        workPlanId: plan.id,
        projectRoot: plan.projectRoot,
        valueMoment: plan.valueMoment,
        moneyMoment: moneyMoment,
      );

  factory MicroPlan.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();

    final rawReqs = json['requirements'];
    final reqs = <Requirement>[];
    if (rawReqs is List) {
      for (var i = 0; i < rawReqs.length; i++) {
        final item = rawReqs[i];
        if (item is! Map) continue;
        final q = Requirement.fromJson(Map<String, dynamic>.from(item), fallbackIndex: i);
        if (q.text.isEmpty) continue;
        reqs.add(q);
      }
    }

    final rawAm = json['specAmendments'];
    final amendments = <SpecAmendment>[];
    if (rawAm is List) {
      for (final item in rawAm) {
        if (item is! Map) continue;
        final a = SpecAmendment.fromJson(Map<String, dynamic>.from(item));
        if (a.text.isNotEmpty) amendments.add(a);
      }
    }

    final rawLog = json['stageLog'];
    final log = <StageLogEntry>[];
    if (rawLog is List) {
      for (final item in rawLog) {
        if (item is Map) log.add(StageLogEntry.fromJson(Map<String, dynamic>.from(item)));
      }
    }

    final rawRouting = json['routingSnapshot'];

    return MicroPlan(
      workPlanId: v2Str(json['workPlanId']),
      projectRoot: v2Str(json['projectRoot']),
      createdAt: v2DateOf(json['createdAt']) ?? now,
      updatedAt: v2DateOf(json['updatedAt']) ?? now,
      checkpoint: v2EnumByName(MicroCheckpoint.values, json['checkpoint'], MicroCheckpoint.specPending),
      systemSpec: (json['systemSpec'] ?? '').toString(),
      requirements: List.unmodifiable(reqs),
      specAmendments: List.unmodifiable(amendments),
      contracts: Map.unmodifiable(_contractsOf(json['contracts'])),
      verifyResults: Map.unmodifiable(
          _listMapOf<WpVerifyResult>(json['verifyResults'], (m) => WpVerifyResult.fromJson(m))),
      gateResults:
          Map.unmodifiable(_listMapOf<GateResult>(json['gateResults'], (m) => GateResult.fromJson(m))),
      writtenPaths: Map.unmodifiable(_pathsMapOf(json['writtenPaths'])),
      stageLog: List.unmodifiable(log),
      routingSnapshot: rawRouting is Map ? Map<String, dynamic>.from(rawRouting) : const <String, dynamic>{},
      valueMoment: (json['valueMoment'] ?? '').toString().trim(),
      moneyMoment: (json['moneyMoment'] ?? '').toString().trim(),
    );
  }

  static Map<int, WpContract> _contractsOf(dynamic raw) {
    final out = <int, WpContract>{};
    if (raw is Map) {
      raw.forEach((k, v) {
        if (v is! Map) return;
        final keyIdx = v2IntOf(k, -1);
        final c = WpContract.fromJson(Map<String, dynamic>.from(v), fallbackIndex: keyIdx);
        final idx = keyIdx >= 0 ? keyIdx : c.wpIndex;
        out[idx] = c.wpIndex == idx ? c : c.copyWith(wpIndex: idx);
      });
    } else if (raw is List) {
      for (var i = 0; i < raw.length; i++) {
        final item = raw[i];
        if (item is! Map) continue;
        final c = WpContract.fromJson(Map<String, dynamic>.from(item), fallbackIndex: i + 1);
        out[c.wpIndex] = c;
      }
    }
    return out;
  }

  static Map<int, List<T>> _listMapOf<T>(dynamic raw, T Function(Map<String, dynamic>) parse) {
    final out = <int, List<T>>{};
    if (raw is! Map) return out;
    raw.forEach((k, v) {
      final idx = v2IntOf(k, -1);
      if (idx < 0 || v is! List) return;
      final list = <T>[];
      for (final item in v) {
        if (item is Map) list.add(parse(Map<String, dynamic>.from(item)));
      }
      out[idx] = List.unmodifiable(list);
    });
    return out;
  }

  static Map<int, List<String>> _pathsMapOf(dynamic raw) {
    final out = <int, List<String>>{};
    if (raw is! Map) return out;
    raw.forEach((k, v) {
      final idx = v2IntOf(k, -1);
      if (idx < 0) return;
      final list = v2StringList(v).map(v2NormRel).where((p) => p.isNotEmpty).toSet().toList()..sort();
      if (list.isNotEmpty) out[idx] = List.unmodifiable(list);
    });
    return out;
  }

  static Map<String, dynamic> _intKeyed<T>(Map<int, T> m, Object? Function(T) encode) {
    final keys = m.keys.toList()..sort();
    return <String, dynamic>{for (final k in keys) '$k': encode(m[k] as T)};
  }

  Map<String, dynamic> toJson() => {
        'workPlanId': workPlanId,
        'projectRoot': projectRoot,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'checkpoint': checkpoint.name,
        'valueMoment': valueMoment,
        'moneyMoment': moneyMoment,
        'systemSpec': systemSpec,
        'requirements': requirements.map((q) => q.toJson()).toList(growable: false),
        'specAmendments': specAmendments.map((a) => a.toJson()).toList(growable: false),
        'contracts': _intKeyed<WpContract>(contracts, (c) => c.toJson()),
        'verifyResults': _intKeyed<List<WpVerifyResult>>(
            verifyResults, (l) => l.map((r) => r.toJson()).toList(growable: false)),
        'gateResults':
            _intKeyed<List<GateResult>>(gateResults, (l) => l.map((r) => r.toJson()).toList(growable: false)),
        'writtenPaths': _intKeyed<List<String>>(writtenPaths, (l) => l),
        'stageLog': stageLog.map((e) => e.toJson()).toList(growable: false),
        'routingSnapshot': routingSnapshot,
      };

  String toPrettyJson() => v2Pretty.convert(toJson());

  // ---------------------------------------------------------------------
  // Derived state
  // ---------------------------------------------------------------------

  bool get specAccepted => checkpoint == MicroCheckpoint.specAccepted;

  bool get hasSpec => systemSpec.trim().isNotEmpty || requirements.isNotEmpty;

  int get openMustCount => requirements.where((q) => q.isMust && q.isOpen).length;

  int get satisfiedCount => requirements.where((q) => q.isSatisfied).length;

  int get mustCount => requirements.where((q) => q.isMust).length;

  Requirement? requirementById(String id) {
    final n = _normId(id);
    for (final q in requirements) {
      if (_normId(q.id) == n) return q;
    }
    return null;
  }

  WpContract? contractFor(int wpIndex) => contracts[wpIndex];

  WpVerifyResult? latestVerify(int wpIndex) {
    final list = verifyResults[wpIndex];
    if (list == null || list.isEmpty) return null;
    return list.last;
  }

  GateResult? latestGate(int wpIndex) {
    final list = gateResults[wpIndex];
    if (list == null || list.isEmpty) return null;
    return list.last;
  }

  /// Paths one WP actually wrote (all rounds, all re-runs).
  List<String> writtenPathsFor(int wpIndex) => writtenPaths[wpIndex] ?? const <String>[];

  /// Every path any WP of this plan actually wrote — what final gates and a
  /// manual review must cover, independent of the current run's memory.
  List<String> get allWrittenPaths {
    final out = <String>{};
    for (final l in writtenPaths.values) {
      out.addAll(l);
    }
    final list = out.toList()..sort();
    return list;
  }

  /// Every WP index the sidecar knows (contracts, ledger, verify results).
  List<int> get knownWpIndexes {
    final out = <int>{...contracts.keys, ...verifyResults.keys, ...gateResults.keys, ...writtenPaths.keys};
    for (final q in requirements) {
      out.addAll(q.wpIndexes);
    }
    final list = out.toList()..sort();
    return list;
  }

  /// Must-requirements referenced by no contract; contract ids unknown to the
  /// ledger. Warnings, never gates.
  List<String> coverageWarnings() {
    final out = <String>[];
    final known = requirements.map((q) => _normId(q.id)).toSet();
    final referenced = <String>{};
    final contractKeys = contracts.keys.toList()..sort();

    for (final k in contractKeys) {
      for (final id in contracts[k]!.requirementIds) {
        referenced.add(_normId(id));
      }
    }

    for (final q in requirements) {
      if (!q.isMust) continue;
      if (!referenced.contains(_normId(q.id))) {
        out.add('Must-requirement ${q.id} is referenced by no contract: ${q.text}');
      }
    }

    for (final k in contractKeys) {
      for (final id in contracts[k]!.requirementIds) {
        if (!known.contains(_normId(id))) {
          out.add('WP $k references unknown requirement id ${_normId(id)}');
        }
      }
    }

    return out;
  }

  /// Requirement × WP cells: `none` when the WP does not touch the
  /// requirement, `planned` before any verify, then the latest verify's
  /// verdict (`satisfied` / `missing`), `inProgress` while it is being worked
  /// on or the verifier did not rule on it.
  List<LedgerRow> ledgerMatrix() {
    final wps = <int>{...contracts.keys};
    for (final q in requirements) {
      wps.addAll(q.wpIndexes);
    }
    final sortedWps = wps.toList()..sort();

    return requirements.map((q) {
      final id = _normId(q.id);
      final cells = <int, LedgerCell>{};
      for (final w in sortedWps) {
        final contract = contracts[w];
        final referenced = (contract != null && contract.requirementIds.any((x) => _normId(x) == id)) ||
            q.wpIndexes.contains(w);
        if (!referenced) {
          cells[w] = LedgerCell.none;
          continue;
        }
        final v = latestVerify(w);
        if (v == null) {
          cells[w] = q.status == RequirementStatus.inProgress && q.wpIndexes.contains(w)
              ? LedgerCell.inProgress
              : LedgerCell.planned;
          continue;
        }
        if (v.satisfiedRequirementIds.any((x) => _normId(x) == id)) {
          cells[w] = LedgerCell.satisfied;
        } else if (v.missingRequirementIds.any((x) => _normId(x) == id)) {
          cells[w] = LedgerCell.missing;
        } else {
          cells[w] = LedgerCell.inProgress;
        }
      }
      return LedgerRow(requirement: q, cells: cells);
    }).toList(growable: false);
  }

  // ---------------------------------------------------------------------
  // Mutations (return new instances)
  // ---------------------------------------------------------------------

  MicroPlan copyWith({
    DateTime? updatedAt,
    MicroCheckpoint? checkpoint,
    String? systemSpec,
    List<Requirement>? requirements,
    List<SpecAmendment>? specAmendments,
    Map<int, WpContract>? contracts,
    Map<int, List<WpVerifyResult>>? verifyResults,
    Map<int, List<GateResult>>? gateResults,
    Map<int, List<String>>? writtenPaths,
    List<StageLogEntry>? stageLog,
    Map<String, dynamic>? routingSnapshot,
    String? valueMoment,
    String? moneyMoment,
  }) {
    return MicroPlan(
      workPlanId: workPlanId,
      projectRoot: projectRoot,
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
      checkpoint: checkpoint ?? this.checkpoint,
      systemSpec: systemSpec ?? this.systemSpec,
      requirements: requirements == null ? this.requirements : List.unmodifiable(requirements),
      specAmendments: specAmendments == null ? this.specAmendments : List.unmodifiable(specAmendments),
      contracts: contracts == null ? this.contracts : Map.unmodifiable(contracts),
      verifyResults: verifyResults == null ? this.verifyResults : Map.unmodifiable(verifyResults),
      gateResults: gateResults == null ? this.gateResults : Map.unmodifiable(gateResults),
      writtenPaths: writtenPaths == null ? this.writtenPaths : Map.unmodifiable(writtenPaths),
      stageLog: stageLog == null ? this.stageLog : List.unmodifiable(stageLog),
      routingSnapshot: routingSnapshot == null ? this.routingSnapshot : Map.unmodifiable(routingSnapshot),
      valueMoment: valueMoment ?? this.valueMoment,
      moneyMoment: moneyMoment ?? this.moneyMoment,
    );
  }

  /// The human checkpoint after spec craft: spec and ledger are frozen as the
  /// truth every later stage works against.
  MicroPlan acceptSpec() => copyWith(checkpoint: MicroCheckpoint.specAccepted);

  /// Spec-craft output (or the human's edit at the checkpoint). Ids are
  /// normalised, duplicates made unique, statuses of unchanged ids kept.
  MicroPlan withSpecAndRequirements(String spec, List<Requirement> reqs) {
    final existing = <String, Requirement>{for (final q in requirements) _normId(q.id): q};
    final out = <Requirement>[];
    final seen = <String>{};

    for (var i = 0; i < reqs.length; i++) {
      final q = reqs[i];
      var id = _normId(q.id);
      if (id.isEmpty) id = 'R${i + 1}';
      while (!seen.add(id)) {
        id = '${id}_';
      }
      final prev = existing[id];
      out.add(Requirement(
        id: id,
        text: q.text,
        priority: q.priority,
        source: q.source,
        status: prev == null ? q.status : (q.status == RequirementStatus.open ? prev.status : q.status),
        citations: prev == null ? q.citations : (q.citations.isEmpty ? prev.citations : q.citations),
        wpIndexes: prev == null ? q.wpIndexes : (q.wpIndexes.isEmpty ? prev.wpIndexes : q.wpIndexes),
      ));
    }

    return copyWith(systemSpec: spec, requirements: out);
  }

  /// Contracts from plan craft; keys are re-aligned to each contract's index.
  MicroPlan withContracts(Map<int, WpContract> map) {
    final out = <int, WpContract>{};
    map.forEach((k, c) {
      out[k] = c.wpIndex == k ? c : c.copyWith(wpIndex: k);
    });
    return copyWith(contracts: out);
  }

  MicroPlan recordGate(int wpIndex, GateResult r) {
    final map = _copyLists<GateResult>(gateResults);
    map.putIfAbsent(wpIndex, () => <GateResult>[]).add(r);
    return copyWith(gateResults: map);
  }

  MicroPlan recordVerify(int wpIndex, WpVerifyResult r) {
    final map = _copyLists<WpVerifyResult>(verifyResults);
    map.putIfAbsent(wpIndex, () => <WpVerifyResult>[]).add(r);
    return copyWith(verifyResults: map);
  }

  /// Records paths a WP actually wrote (apply report). Cumulative, deduped,
  /// sorted — call it right after every apply, before anything that can fail.
  MicroPlan recordWritten(int wpIndex, Iterable<String> relPaths) {
    final clean = relPaths.map(v2NormRel).where((p) => p.isNotEmpty).toList();
    if (clean.isEmpty) return this;
    final map = <int, List<String>>{for (final e in writtenPaths.entries) e.key: List<String>.from(e.value)};
    final list = map.putIfAbsent(wpIndex, () => <String>[]);
    for (final p in clean) {
      if (!list.contains(p)) list.add(p);
    }
    list.sort();
    return copyWith(writtenPaths: map);
  }

  /// Ledger update from a verify result: satisfied ids → `satisfied` (+ merged
  /// citations); missing ids → `missing` unless already satisfied elsewhere.
  /// A requirement never regresses from satisfied.
  MicroPlan applyVerifyToLedger(int wpIndex, WpVerifyResult r) {
    final satisfied = r.satisfiedRequirementIds.map(_normId).toSet();
    final missing = r.missingRequirementIds.map(_normId).toSet();

    final reqs = requirements.map((q) {
      final id = _normId(q.id);
      if (satisfied.contains(id)) {
        final cites = <String>[...q.citations];
        for (final c in r.citationsFor(id)) {
          if (!cites.contains(c)) cites.add(c);
        }
        return q.copyWith(
          status: RequirementStatus.satisfied,
          citations: cites,
          wpIndexes: _addIndex(q.wpIndexes, wpIndex),
        );
      }
      if (missing.contains(id)) {
        if (q.isSatisfied) return q.copyWith(wpIndexes: _addIndex(q.wpIndexes, wpIndex));
        return q.copyWith(status: RequirementStatus.missing, wpIndexes: _addIndex(q.wpIndexes, wpIndex));
      }
      return q;
    }).toList(growable: false);

    return copyWith(requirements: reqs);
  }

  /// Open requirements of the WP's contract → `inProgress`.
  MicroPlan markInProgress(int wpIndex) {
    final contract = contracts[wpIndex];
    if (contract == null || contract.requirementIds.isEmpty) return this;
    final ids = contract.requirementIds.map(_normId).toSet();

    final reqs = requirements.map((q) {
      if (!ids.contains(_normId(q.id))) return q;
      if (q.status != RequirementStatus.open) return q.copyWith(wpIndexes: _addIndex(q.wpIndexes, wpIndex));
      return q.copyWith(status: RequirementStatus.inProgress, wpIndexes: _addIndex(q.wpIndexes, wpIndex));
    }).toList(growable: false);

    return copyWith(requirements: reqs);
  }

  MicroPlan addAmendments(int wpIndex, List<String> texts) {
    final clean = texts.map((t) => t.trim()).where((t) => t.isNotEmpty).toList(growable: false);
    if (clean.isEmpty) return this;
    final now = DateTime.now();
    return copyWith(
      specAmendments: [
        ...specAmendments,
        for (final t in clean) SpecAmendment(wpIndex: wpIndex, at: now, text: t),
      ],
    );
  }

  MicroPlan logStage(StageLogEntry entry) => copyWith(stageLog: [...stageLog, entry]);

  MicroPlan withRoutingSnapshot(Map<String, dynamic> snapshot) => copyWith(routingSnapshot: snapshot);

  static Map<int, List<T>> _copyLists<T>(Map<int, List<T>> src) =>
      <int, List<T>>{for (final e in src.entries) e.key: List<T>.from(e.value)};

  // ---------------------------------------------------------------------
  // Prompt context
  // ---------------------------------------------------------------------

  /// The big-picture block every v2 stage after spec craft receives.
  String toContextMarkdown({bool includeAmendments = true}) {
    final sb = StringBuffer()..writeln('### SYSTEM SPEC ###');

    final vm = valueMoment.trim();
    final mm = moneyMoment.trim();
    if (vm.isNotEmpty) sb.writeln('Value moment: $vm');
    if (mm.isNotEmpty) sb.writeln('Money moment: $mm');
    if (vm.isNotEmpty || mm.isNotEmpty) sb.writeln();

    sb
      ..writeln(systemSpec.trim().isEmpty ? '(no system spec yet)' : systemSpec.trim())
      ..writeln('### END SYSTEM SPEC ###')
      ..writeln()
      ..writeln(
          '### REQUIREMENTS LEDGER (ids are the contract — reference them exactly; statuses are maintained by the tool, not by you) ###');

    if (requirements.isEmpty) {
      sb.writeln('(no requirements yet)');
    } else {
      for (final q in requirements) {
        sb.writeln(q.toLedgerLine());
      }
    }
    sb.writeln('### END REQUIREMENTS LEDGER ###');

    if (includeAmendments && specAmendments.isNotEmpty) {
      sb
        ..writeln()
        ..writeln('### SPEC AMENDMENTS (appended by executors, newest last) ###');
      for (final a in specAmendments) {
        sb.writeln('- WP ${a.wpIndex} (${a.at.toIso8601String()}): ${a.text.replaceAll('\n', ' ').trim()}');
      }
      sb.writeln('### END SPEC AMENDMENTS ###');
    }

    return sb.toString();
  }
}
