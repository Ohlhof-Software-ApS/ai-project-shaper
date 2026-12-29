import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/work_plan_store.dart';

/// Result of the plan_review stage. Meta-only persistence (verdict markdown +
/// output JSON under the plan's meta folder). Follow-ups are appended to the
/// plan by the service/UI, not by this result.
class PlanReviewResult extends PersistableResult {
  final String planId;
  final String planName;
  final String focus;
  final PlanReviewOutput output;
  final String _ts;

  /// Set by the service/UI once follow-ups were appended to the plan.
  bool followUpsAppended = false;

  PlanReviewResult({
    required this.planId,
    required this.planName,
    required this.focus,
    required this.output,
    required super.commitMessage,
    super.rawJson,
  }) : _ts = PersistantFileHelper.timestampYYYYMMddHHmmsss(DateTime.now());

  String get timestamp => _ts;

  bool get passed => output.passed;

  bool get hasFollowUps => output.followUpWorkPackages.isNotEmpty;

  String get _metaDir => '$kPlanningMetaDir/${WorkPlanStore.workPlanDirRel(planId)}';

  @override
  Map<String, String> filesToPersist() {
    return {
      '$kPlanningMetaDir/${WorkPlanStore.reviewFileRel(planId, _ts, ext: 'md')}': verdictMarkdown(),
      '$kPlanningMetaDir/${WorkPlanStore.reviewFileRel(planId, _ts)}': output.toPrettyJson(),
    };
  }

  @override
  Map<String, String> filesToPersistWithRaw() {
    final map = Map<String, String>.from(filesToPersist());
    if (rawJson != null && rawJson!.trim().isNotEmpty) {
      map['$_metaDir/review_${_ts}_raw.json'] = rawJson!;
    }
    return map;
  }

  String verdictMarkdown() {
    final sb = StringBuffer()
      ..writeln('# Review — $planName')
      ..writeln()
      ..writeln('- Result: ${output.passed ? 'PASSED' : 'NOT PASSED'}')
      ..writeln('- Focus: ${focus.trim().isEmpty ? '(default)' : focus.trim().replaceAll('\n', ' ')}')
      ..writeln()
      ..writeln('## Verdict')
      ..writeln(output.verdict.trim().isEmpty ? '(empty verdict)' : output.verdict.trim());

    if (output.followUpWorkPackages.isNotEmpty) {
      sb
        ..writeln()
        ..writeln('## Proposed follow-up work packages (${output.followUpWorkPackages.length})');
      for (final w in output.followUpWorkPackages) {
        sb.writeln(w.toPromptBlock(includeDetails: true, includeStatus: false));
      }
    }

    if (output.manualTasksToVerify.isNotEmpty) {
      sb
        ..writeln()
        ..writeln('## Manual tasks to verify');
      for (final t in output.manualTasksToVerify) {
        sb.writeln('- [ ] $t');
      }
    }

    return sb.toString();
  }
}
