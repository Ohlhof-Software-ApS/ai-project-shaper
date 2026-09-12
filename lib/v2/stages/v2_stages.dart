/// Micro Shaper v2: barrel of the six stage parts plus the [V2Stage] enum the
/// router, the call log and the UI share.
library;

export 'micro_plan_craft_part.dart';
export 'micro_wp_execute_part.dart';
export 'review_map_reduce_parts.dart';
export 'spec_craft_part.dart';
export 'v2_preamble.dart';
export 'wp_verify_part.dart';

/// The six v2 stages in flow order.
enum V2Stage { specCraft, planCraft, wpExecute, wpVerify, reviewMap, reviewReduce }

extension V2StageX on V2Stage {
  /// Routing key (`spec_craft`, …) as used in `v2_routing.json` and the stage log.
  String get key {
    switch (this) {
      case V2Stage.specCraft:
        return 'spec_craft';
      case V2Stage.planCraft:
        return 'plan_craft';
      case V2Stage.wpExecute:
        return 'wp_execute';
      case V2Stage.wpVerify:
        return 'wp_verify';
      case V2Stage.reviewMap:
        return 'review_map';
      case V2Stage.reviewReduce:
        return 'review_reduce';
    }
  }

  /// Human label for the UI.
  String get label {
    switch (this) {
      case V2Stage.specCraft:
        return 'Spec craft';
      case V2Stage.planCraft:
        return 'Plan craft';
      case V2Stage.wpExecute:
        return 'WP execute';
      case V2Stage.wpVerify:
        return 'WP verify';
      case V2Stage.reviewMap:
        return 'Review map';
      case V2Stage.reviewReduce:
        return 'Review reduce';
    }
  }
}

/// Stage by routing key or enum name (case-insensitive), null when unknown.
V2Stage? v2StageOf(String raw) {
  final s = raw.trim().toLowerCase();
  if (s.isEmpty) return null;
  for (final v in V2Stage.values) {
    if (v.key == s || v.name.toLowerCase() == s) return v;
  }
  return null;
}
