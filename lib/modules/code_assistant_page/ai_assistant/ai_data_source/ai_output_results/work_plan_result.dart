import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/work_plan_store.dart';

enum WorkPlanResultKind { craft, revise }

/// Result of the plan_craft / plan_revise stages.
///
/// Meta-only persistence: the plan JSON itself is written by WorkPlanStore
/// (single truth); this result only leaves a readable report + raw response
/// next to it. Nothing here ever targets code scopes.
class WorkPlanResult extends PersistableResult {
  final WorkPlan plan;
  final WorkPlanResultKind kind;
  final String changeSummary;
  final String _ts;

  WorkPlanResult({
    required this.plan,
    required this.kind,
    this.changeSummary = '',
    required super.commitMessage,
    super.rawJson,
  }) : _ts = PersistantFileHelper.timestampYYYYMMddHHmmsss(DateTime.now());

  String get _metaDir => '$kPlanningMetaDir/${WorkPlanStore.workPlanDirRel(plan.id)}';

  @override
  Map<String, String> filesToPersist() {
    return {
      '$_metaDir/${kind.name}_$_ts.md': _report(),
    };
  }

  @override
  Map<String, String> filesToPersistWithRaw() {
    final map = Map<String, String>.from(filesToPersist());
    if (rawJson != null && rawJson!.trim().isNotEmpty) {
      map['$_metaDir/${kind.name}_${_ts}_raw.json'] = rawJson!;
    }
    return map;
  }

  String _report() {
    final sb = StringBuffer();

    if (changeSummary.trim().isNotEmpty) {
      sb
        ..writeln('# Change summary (${kind.name})')
        ..writeln()
        ..writeln(changeSummary.trim())
        ..writeln()
        ..writeln('---')
        ..writeln();
    }

    sb.write(plan.toContextMarkdown(includeDetails: true, includeHistory: true));
    return sb.toString();
  }
}
