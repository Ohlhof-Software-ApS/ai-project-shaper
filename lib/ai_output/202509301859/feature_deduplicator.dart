// feature_deduplicator.dart

import 'planning_models.dart';

class FeatureDeduplicator {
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

  List<FeatureItem> ensureBalancedSplit(List<FeatureItem> items) {
    final hasCore = items.any((e) => e.isCore);
    final hasSecondary = items.any((e) => !e.isCore);
    if (!hasCore && items.isNotEmpty) {
      items[0] = items[0].copyWith(isCore: true);
    }
    if (!hasSecondary && items.length > 1) {
      items[items.length - 1] = items[items.length - 1].copyWith(isCore: false);
    }
    return items;
  }
}
