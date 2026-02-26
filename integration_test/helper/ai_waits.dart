import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class AiWaits {
  AiWaits._();

  static Future<void> pumpWithBudget(
    WidgetTester tester, {
    Duration totalBudget = const Duration(seconds: 3),
    Duration step = const Duration(milliseconds: 100),
  }) async {
    final sw = Stopwatch()..start();
    while (sw.elapsed < totalBudget) {
      await tester.pump(step);
    }
  }

  static Future<bool> waitUntilVisible(
    WidgetTester tester,
    Finder finder, {
    Duration timeout = const Duration(seconds: 6),
    Duration step = const Duration(milliseconds: 120),
  }) async {
    final sw = Stopwatch()..start();
    while (sw.elapsed < timeout) {
      await tester.pump(step);
      if (finder.evaluate().isNotEmpty) {
        return true;
      }
    }
    return false;
  }

  static Future<void> waitForNoTransientBlockers(
    WidgetTester tester, {
    Duration timeout = const Duration(seconds: 3),
    Duration step = const Duration(milliseconds: 120),
  }) async {
    final sw = Stopwatch()..start();
    while (sw.elapsed < timeout) {
      await tester.pump(step);
      if (!_hasTransientBlockers(tester)) return;
    }
  }

  static bool _hasTransientBlockers(WidgetTester tester) {
    final modalBarrier = find.byType(ModalBarrier).evaluate().isNotEmpty;
    final snackBar = find.byType(SnackBar).evaluate().isNotEmpty;
    final dialogs = find.byType(AlertDialog).evaluate().isNotEmpty || find.byType(Dialog).evaluate().isNotEmpty;

    final hasProgressIndicator =
        find.byType(CircularProgressIndicator).evaluate().isNotEmpty ||
            find.byType(LinearProgressIndicator).evaluate().isNotEmpty ||
            find.byType(RefreshProgressIndicator).evaluate().isNotEmpty;

    final hasBlockingPointerLayer = find
        .byWidgetPredicate((w) {
          if (w is AbsorbPointer) return w.absorbing;
          if (w is IgnorePointer) return w.ignoring;
          return false;
        })
        .evaluate()
        .isNotEmpty;

    final hasLoaderOverlay = hasProgressIndicator && (modalBarrier || dialogs || hasBlockingPointerLayer);

    return modalBarrier || snackBar || dialogs || hasLoaderOverlay;
  }
}