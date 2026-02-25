import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/semantics.dart' as ui;
import 'package:flutter_test/flutter_test.dart';

class AiSemanticNode {
  final String id;
  final String type;
  final String text;
  final bool enabled;
  final bool tappable;
  final bool textInput;
  final Map<String, double> bounds;

  const AiSemanticNode({
    required this.id,
    required this.type,
    required this.text,
    required this.enabled,
    required this.tappable,
    required this.textInput,
    required this.bounds,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'text': text,
        'enabled': enabled,
        'tappable': tappable,
        'textInput': textInput,
        'bounds': bounds,
      };
}

class AiSemanticDumpResult {
  final List<AiSemanticNode> nodes;
  final String stateHash;

  const AiSemanticDumpResult({required this.nodes, required this.stateHash});
}

class AiSemanticDump {
  AiSemanticDump._();

  static Future<AiSemanticDumpResult> capture(WidgetTester tester) async {
    final semanticsHandle = tester.ensureSemantics();
    try {
      final root = tester.binding.pipelineOwner.semanticsOwner?.rootSemanticsNode;
      final out = <AiSemanticNode>[];
      if (root != null) {
        _visit(root, out);
      }

      // Deterministic ordering across frames/runs.
      out.sort((a, b) => a.id.compareTo(b.id));
      final stateHash = _stableHash(
        jsonEncode(out.map((e) => e.toJson()).toList(growable: false)),
      );
      return AiSemanticDumpResult(nodes: out, stateHash: stateHash);
    } finally {
      semanticsHandle.dispose();
    }
  }

  static Rect? boundsForNodeId(WidgetTester tester, String nodeId) {
    final parsedId = _parseNodeId(nodeId);
    if (parsedId == null) return null;

    final semanticsHandle = tester.ensureSemantics();
    try {
      final root = tester.binding.pipelineOwner.semanticsOwner?.rootSemanticsNode;
      if (root == null) return null;

      SemanticsNode? found;
      void search(SemanticsNode node) {
        if (found != null) return;
        if (node.id == parsedId) {
          found = node;
          return;
        }
        node.visitChildren((child) {
          search(child);
          return true;
        });
      }

      search(root);
      return found?.rect;
    } finally {
      semanticsHandle.dispose();
    }
  }

  static void _visit(SemanticsNode node, List<AiSemanticNode> out) {
    final data = _tryGetSemanticsData(node);

    if (data != null) {
      final hidden = _hasFlag(data, ui.SemanticsFlag.isHidden);
      final hasEnabledState = _hasFlag(data, ui.SemanticsFlag.hasEnabledState);
      final enabled = !hidden && (!hasEnabledState || _hasFlag(data, ui.SemanticsFlag.isEnabled));

      final tappable =
          _hasAction(data, ui.SemanticsAction.tap) || _hasAction(data, ui.SemanticsAction.longPress);
      final textInput =
          _hasAction(data, ui.SemanticsAction.setText) || _hasAction(data, ui.SemanticsAction.setSelection);

      final text = _composeText(data.label, data.value, data.hint);

      final actionable = enabled && (tappable || textInput || text.isNotEmpty);
      if (actionable) {
        final rect = node.rect;
        out.add(AiSemanticNode(
          id: 'node_${node.id}',
          type: textInput
              ? 'text_input'
              : tappable
                  ? 'tappable'
                  : 'semantic_node',
          text: text,
          enabled: enabled,
          tappable: tappable,
          textInput: textInput,
          bounds: {
            'left': _round(rect.left),
            'top': _round(rect.top),
            'right': _round(rect.right),
            'bottom': _round(rect.bottom),
            'width': _round(rect.width),
            'height': _round(rect.height),
          },
        ));
      }
    }

    node.visitChildren((child) {
      _visit(child, out);
      return true;
    });
  }

  static ui.SemanticsData? _tryGetSemanticsData(SemanticsNode node) {
    try {
      return node.getSemanticsData();
    } catch (_) {
      return null;
    }
  }

  static bool _hasAction(ui.SemanticsData data, ui.SemanticsAction action) {
    return (data.actions & action.index) != 0;
  }

  static bool _hasFlag(ui.SemanticsData data, ui.SemanticsFlag flag) {
    return (data.flags & flag.index) != 0;
  }

  static String _composeText(String label, String value, String hint) {
    final parts = <String>[label, value, hint]
        .map((e) => e.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((e) => e.isNotEmpty)
        .toList(growable: false);
    return parts.join(' | ');
  }

  static int? _parseNodeId(String raw) {
    final m = RegExp(r'(\d+)$').firstMatch(raw.trim());
    if (m == null) return null;
    return int.tryParse(m.group(1)!);
  }

  static double _round(double v) {
    if (v.isNaN || v.isInfinite) return 0;
    return double.parse(v.toStringAsFixed(2));
  }

  static String _stableHash(String input) {
    const int offset = 0xcbf29ce484222325;
    const int prime = 0x100000001b3;
    const int mask = 0xFFFFFFFFFFFFFFFF;
    int hash = offset;
    for (final b in utf8.encode(input)) {
      hash ^= b;
      hash = (hash * prime) & mask;
    }
    return hash.toRadixString(16).padLeft(16, '0');
  }
}
