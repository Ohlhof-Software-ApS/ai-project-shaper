import 'package:ai_project_shaper/modules/code_assistant_page/models/project_file.dart';
import 'package:ai_project_shaper/v2/context/surface_extractor.dart';
import 'package:ai_project_shaper/v2/models/surface_map.dart';
import 'package:flutter_test/flutter_test.dart';

const String _dartSample = r'''
import 'dart:convert';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_file.dart';

part 'greeter_part.dart';

/// Greets people.
/// Politely.
class Greeter {
  /// The greeting prefix.
  final String prefix;

  const Greeter(this.prefix);

  /// Says hello.
  String hello(String name) => '$prefix $name';

  String _secret() => 'x';

  int get length => prefix.length;
}

enum Mood { happy, sad }

/// Top-level helper.
String shout(String s) {
  return s.toUpperCase();
}

String _hidden() => '';
''';

const String _tsSample = r'''
import React from 'react';
import { api } from '@/lib/api';
import './styles.css';

/** A visitor. */
export interface Visitor {
  name: string;
}

/** Renders a card. */
export const VisitorCard = ({ visitor }: { visitor: Visitor }) => {
  return <div>{visitor.name}</div>;
};

const helper = (x: number) => x * 2;

export default function App() {
  return <VisitorCard visitor={{ name: 'a' }} />;
}
''';

SurfaceMember _member(SurfaceEntry e, String needle) =>
    e.members.firstWhere((m) => m.signature.contains(needle));

bool _has(SurfaceEntry e, String needle) => e.members.any((m) => m.signature.contains(needle));

void main() {
  group('Dart extraction', () {
    final entry = SurfaceExtractor.extract(
      const ProjectFile(filePath: 'lib/greeter.dart', content: _dartSample),
    );

    test('language, imports (incl. package: and part) and line count', () {
      expect(entry.language, 'dart');
      expect(entry.imports, [
        'dart:convert',
        'package:ai_project_shaper/modules/code_assistant_page/models/project_file.dart',
        'greeter_part.dart',
      ]);
      expect(entry.lineCount, _dartSample.split('\n').length);
      expect(entry.contentHash, SurfaceExtractor.contentHash(_dartSample));
    });

    test('class with doc block, public members, private members skipped', () {
      final klass = _member(entry, 'class Greeter');
      expect(klass.kind, SurfaceMemberKind.klass);
      expect(klass.signature, 'class Greeter');
      expect(klass.doc, 'Greets people. Politely.');

      final hello = _member(entry, 'hello(');
      expect(hello.kind, SurfaceMemberKind.method);
      expect(hello.signature, 'String hello(String name)');
      expect(hello.doc, 'Says hello.');

      final field = _member(entry, 'final String prefix');
      expect(field.doc, 'The greeting prefix.');

      expect(_member(entry, 'const Greeter(this.prefix)').kind, SurfaceMemberKind.method);

      expect(_has(entry, '_secret'), isFalse);
      expect(_has(entry, '_hidden'), isFalse);
    });

    test('getter, enum values and top-level function', () {
      final length = _member(entry, 'get length');
      expect(length.kind, SurfaceMemberKind.getter);
      expect(length.signature, 'int get length');

      final mood = _member(entry, 'enum Mood');
      expect(mood.kind, SurfaceMemberKind.enumeration);
      expect(mood.signature, 'enum Mood { happy, sad }');

      final shout = _member(entry, 'shout(');
      expect(shout.kind, SurfaceMemberKind.function);
      expect(shout.signature, 'String shout(String s)');
      expect(shout.doc, 'Top-level helper.');
      expect(shout.isExported, isTrue);
    });
  });

  group('TS/TSX extraction', () {
    final entry = SurfaceExtractor.extract(
      const ProjectFile(filePath: 'web/src/App.tsx', content: _tsSample),
    );

    test('imports incl. alias and side-effect import', () {
      expect(entry.language, 'ts');
      expect(entry.imports, ['react', '@/lib/api', './styles.css']);
    });

    test('interface, arrow component, private helper, default export component', () {
      final iface = _member(entry, 'interface Visitor');
      expect(iface.kind, SurfaceMemberKind.interface);
      expect(iface.doc, 'A visitor.');
      expect(iface.isExported, isTrue);

      final card = _member(entry, 'VisitorCard');
      expect(card.kind, SurfaceMemberKind.component);
      expect(card.isExported, isTrue);
      expect(card.signature, contains('({ visitor }: { visitor: Visitor })'));
      expect(card.doc, 'Renders a card.');

      final helper = _member(entry, 'helper');
      expect(helper.kind, SurfaceMemberKind.function);
      expect(helper.isExported, isFalse);

      final app = _member(entry, 'function App');
      expect(app.kind, SurfaceMemberKind.component);
      expect(app.isExported, isTrue);
    });
  });

  group('other files and cache', () {
    test('yaml has no members and a three-line preview', () {
      const yaml = 'name: app\n\ndescription: something\nversion: 1.0.0\nextra: yes\n';
      final e = SurfaceExtractor.extract(const ProjectFile(filePath: 'pubspec.yaml', content: yaml));
      expect(e.language, 'yaml');
      expect(e.members, isEmpty);
      expect(e.doc, 'name: app | description: something | version: 1.0.0');
    });

    test('buildMap reuses cache hits by content hash and refreshes on change', () {
      const f = ProjectFile(filePath: 'lib/x.dart', content: 'class X {}\n');
      final cache = <String, SurfaceEntry>{};

      final m1 = SurfaceExtractor.buildMap([f], cache: cache);
      expect(m1.entries.single.members.single.signature, 'class X');
      expect(cache.containsKey('lib/x.dart'), isTrue);

      cache['lib/x.dart'] = cache['lib/x.dart']!.copyWith(doc: 'CACHED');
      final m2 = SurfaceExtractor.buildMap([f], cache: cache);
      expect(m2.entries.single.doc, 'CACHED');

      const changed = ProjectFile(filePath: 'lib/x.dart', content: 'class Y {}\n', isReadOnly: true);
      final m3 = SurfaceExtractor.buildMap([changed], cache: cache);
      expect(m3.entries.single.doc, '');
      expect(m3.entries.single.members.single.signature, 'class Y');
      expect(m3.entries.single.isReadOnly, isTrue);
    });

    test('render excludes attached files and marks read-only ones', () {
      final map = SurfaceExtractor.buildMap(const [
        ProjectFile(filePath: 'lib/a.dart', content: '/// Doc A.\nclass A {}\n'),
        ProjectFile(filePath: 'lib/b.dart', content: 'class B {}\n', isReadOnly: true),
      ]);
      final text = map.render(excludePaths: {'lib/a.dart'});
      expect(text, startsWith(SurfaceMap.header));
      // 'class B {}\n' is 2 physical lines — the same split('\n') convention as
      // GeneratedFile.lineCount and WpVerifyPart.lineCountOf.
      expect(text, contains('## lib/b.dart (2 lines, RO)'));
      expect(text, isNot(contains('## lib/a.dart')));
      expect(text, contains('- class B'));
      expect(map.render(excludePaths: {'lib/a.dart', 'lib/b.dart'}), '');
      expect(map.render(), contains('- Doc A. — class A'));
    });
  });
}
