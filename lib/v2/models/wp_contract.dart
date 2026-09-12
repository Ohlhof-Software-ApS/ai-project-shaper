import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/v2/models/v2_json.dart';

/// Micro Shaper v2: the contract of one work package.
///
/// Where the v1 mega call relies on one giant context to keep seams coherent,
/// v2 makes them explicit: what a WP [provides] (public members, files,
/// endpoints), what it [consumes] from other WPs, the [acceptanceCriteria]
/// the verifier checks one by one, the [contextFiles] the executor needs in
/// full beyond the files it edits, and the ledger [requirementIds] it claims
/// to satisfy. Immutable; lives in the MicroPlan sidecar keyed by [wpIndex].
class WpContract {
  final int wpIndex;
  final List<String> requirementIds;
  final List<String> provides;
  final List<String> consumes;
  final List<String> acceptanceCriteria;
  final List<String> contextFiles;

  const WpContract({
    required this.wpIndex,
    this.requirementIds = const <String>[],
    this.provides = const <String>[],
    this.consumes = const <String>[],
    this.acceptanceCriteria = const <String>[],
    this.contextFiles = const <String>[],
  });

  factory WpContract.fromJson(Map<String, dynamic> json, {int? fallbackIndex}) {
    return WpContract(
      wpIndex: v2IntOf(json['wpIndex'] ?? json['index'], fallbackIndex ?? 0),
      requirementIds: _ids(json['requirementIds'] ?? json['requirements']),
      provides: v2StringList(json['provides']),
      consumes: v2StringList(json['consumes']),
      acceptanceCriteria: v2StringList(json['acceptanceCriteria'] ?? json['criteria']),
      contextFiles: v2StringList(json['contextFiles'])
          .map(v2NormRel)
          .where((p) => p.isNotEmpty)
          .toList(growable: false),
    );
  }

  /// A verifiable contract for a v1 work package that has none: criteria are
  /// the deliverable plus every bullet / numbered line of the details,
  /// context files are the hub files, provides/consumes stay empty.
  factory WpContract.fromLegacy(WorkPackage wp) {
    final criteria = <String>[];
    final deliverable = wp.deliverable.trim();
    if (deliverable.isNotEmpty) criteria.add(deliverable);
    criteria.addAll(criteriaFromDetails(wp.details));
    return WpContract(
      wpIndex: wp.index,
      acceptanceCriteria: List.unmodifiable(criteria),
      contextFiles: List.unmodifiable(wp.hubFiles.map(v2NormRel).where((p) => p.isNotEmpty)),
    );
  }

  static final RegExp _bulletRe = RegExp(r'^\s*(?:[-*]|\d+[.)])\s+(.+?)\s*$');

  /// Every `- `, `* ` or `1. ` line of a details text, in order.
  static List<String> criteriaFromDetails(String details) {
    final out = <String>[];
    for (final line in details.split('\n')) {
      final m = _bulletRe.firstMatch(line);
      if (m == null) continue;
      final t = (m.group(1) ?? '').trim();
      if (t.isNotEmpty) out.add(t);
    }
    return out;
  }

  static List<String> _ids(dynamic raw) =>
      v2StringList(raw).map((s) => s.toUpperCase()).toList(growable: false);

  Map<String, dynamic> toJson() => {
        'wpIndex': wpIndex,
        'requirementIds': requirementIds,
        'provides': provides,
        'consumes': consumes,
        'acceptanceCriteria': acceptanceCriteria,
        'contextFiles': contextFiles,
      };

  WpContract copyWith({
    int? wpIndex,
    List<String>? requirementIds,
    List<String>? provides,
    List<String>? consumes,
    List<String>? acceptanceCriteria,
    List<String>? contextFiles,
  }) {
    return WpContract(
      wpIndex: wpIndex ?? this.wpIndex,
      requirementIds: requirementIds ?? this.requirementIds,
      provides: provides ?? this.provides,
      consumes: consumes ?? this.consumes,
      acceptanceCriteria: acceptanceCriteria ?? this.acceptanceCriteria,
      contextFiles: contextFiles ?? this.contextFiles,
    );
  }

  bool get isEmpty =>
      requirementIds.isEmpty &&
      provides.isEmpty &&
      consumes.isEmpty &&
      acceptanceCriteria.isEmpty &&
      contextFiles.isEmpty;

  /// The prompt block executors and verifiers see.
  String toPromptBlock() {
    final sb = StringBuffer()
      ..writeln('### CONTRACT OF WP $wpIndex ###')
      ..writeln('Requirement ids: ${requirementIds.isEmpty ? '(none)' : requirementIds.join(', ')}');
    _list(sb, 'Provides (public members, files, endpoints this WP must deliver)', provides);
    _list(sb, 'Consumes (from other WPs — use exactly as provided, never re-implement)', consumes);
    _list(sb, 'Acceptance criteria (each one is verified separately)', acceptanceCriteria);
    sb
      ..writeln('Context files: ${contextFiles.isEmpty ? '(none)' : contextFiles.join(', ')}')
      ..writeln('### END CONTRACT ###');
    return sb.toString();
  }

  static void _list(StringBuffer sb, String title, List<String> items) {
    sb.writeln('$title:');
    if (items.isEmpty) {
      sb.writeln('- (none)');
      return;
    }
    for (final i in items) {
      sb.writeln('- $i');
    }
  }
}
