import 'dart:convert';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/structured_call.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/claude_data_source/claude_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/v2/context/context_selector.dart';
import 'package:ai_project_shaper/v2/gate/verify_command_runner.dart';
import 'package:ai_project_shaper/v2/log/micro_call_log.dart';
import 'package:ai_project_shaper/v2/models/micro_plan.dart';
import 'package:ai_project_shaper/v2/providers/openai_compatible_data_source.dart';
import 'package:ai_project_shaper/v2/routing/stage_router.dart';
import 'package:ai_project_shaper/v2/routing/v2_config.dart';
import 'package:ai_project_shaper/v2/stages/v2_stages.dart';
import 'package:flutter_test/flutter_test.dart';

ProjectConfigFolderPolicy _policy(String rel, String owner, {bool readOnly = false}) {
  return ProjectConfigFolderPolicy(
    configName: 'fullstack',
    configFilePath: '/ws/web/.ai_shaper.json',
    projectRootPath: '/ws/web',
    ownerProjectRootPath: owner,
    folderRelPath: rel,
    folderAbsPath: '/ws/$rel',
    isReadOnly: readOnly,
    effectiveAllowedFileExtensions: const {'.ts', '.tsx', '.dart'},
    effectiveAdditionalAiInstructions: '',
    additionalAiInstructionsSourcePath: '',
    allowedFileExtensionsSourcePath: '',
  );
}

ProjectConfigSnapshot _workspaceSnapshot() => ProjectConfigSnapshot(
      configName: 'fullstack',
      configFilePath: '/ws/web/.ai_shaper.json',
      projectRootPath: '/ws/web',
      effectiveRootPath: '/ws',
      folderPolicies: [
        _policy('web/src', '/ws/web'),
        _policy('api/lib', '/ws/api'),
        _policy('ref/src', '/ws/ref', readOnly: true),
      ],
    );

void main() {
  group('RoutingTable defaults and presets', () {
    test('allFlash: every stage gemini flash with the default context modes', () {
      final t = RoutingTable.allFlash();
      expect(t.presetName, RoutingTable.presetAllFlash);
      for (final s in V2Stage.values) {
        expect(t.targetFor(s).provider, V2Provider.gemini, reason: s.key);
        expect(t.targetFor(s).model, kV2FlashModel, reason: s.key);
      }
      expect(t.targetFor(V2Stage.specCraft).contextMode, ContextMode.surface);
      expect(t.targetFor(V2Stage.planCraft).contextMode, ContextMode.surface);
      expect(t.targetFor(V2Stage.wpExecute).contextMode, ContextMode.selected);
      expect(t.targetFor(V2Stage.wpVerify).contextMode, ContextMode.selected);
      expect(t.targetFor(V2Stage.reviewMap).contextMode, ContextMode.full);
      expect(t.targetFor(V2Stage.reviewReduce).contextMode, ContextMode.none);
      expect(t.hasCompatEndpoint, isFalse);
      expect(t.usedProviders, {V2Provider.gemini});
    });

    test('allClaude: claude everywhere, same context modes', () {
      final t = RoutingTable.allClaude();
      final flash = RoutingTable.allFlash();
      for (final s in V2Stage.values) {
        expect(t.targetFor(s).provider, V2Provider.claude);
        expect(t.targetFor(s).model, kV2ClaudeModel);
        expect(t.targetFor(s).contextMode, flash.targetFor(s).contextMode);
      }
      expect(t.presetName, RoutingTable.presetAllClaude);
    });

    test('claudePlansFlashExecutes: spec/plan/reduce claude, rest flash', () {
      final t = RoutingTable.claudePlansFlashExecutes();
      expect(t.targetFor(V2Stage.specCraft).provider, V2Provider.claude);
      expect(t.targetFor(V2Stage.planCraft).provider, V2Provider.claude);
      expect(t.targetFor(V2Stage.reviewReduce).provider, V2Provider.claude);
      expect(t.targetFor(V2Stage.wpExecute).provider, V2Provider.gemini);
      expect(t.targetFor(V2Stage.wpVerify).provider, V2Provider.gemini);
      expect(t.targetFor(V2Stage.reviewMap).provider, V2Provider.gemini);
      expect(t.targetFor(V2Stage.wpExecute).model, kV2FlashModel);
      expect(t.targetFor(V2Stage.specCraft).model, kV2ClaudeModel);
      expect(t.usedProviders, {V2Provider.gemini, V2Provider.claude});
    });

    test('claudeFullContext: all claude, execute/verify see the full snapshot', () {
      final t = RoutingTable.claudeFullContext();
      for (final s in V2Stage.values) {
        expect(t.targetFor(s).provider, V2Provider.claude);
      }
      expect(t.targetFor(V2Stage.wpExecute).contextMode, ContextMode.full);
      expect(t.targetFor(V2Stage.wpVerify).contextMode, ContextMode.full);
      expect(t.targetFor(V2Stage.specCraft).contextMode, ContextMode.surface);
      expect(t.targetFor(V2Stage.reviewReduce).contextMode, ContextMode.none);
    });

    test('preset by name, unknown falls back to allFlash', () {
      expect(RoutingTable.preset('all-claude').presetName, RoutingTable.presetAllClaude);
      expect(RoutingTable.preset('CLAUDE-PLANS-FLASH-EXECUTES').presetName,
          RoutingTable.presetClaudePlansFlashExecutes);
      expect(RoutingTable.preset('claude-full-context').presetName, RoutingTable.presetClaudeFullContext);
      expect(RoutingTable.preset('nope').presetName, RoutingTable.presetAllFlash);
      expect(RoutingTable.presetNames.length, 5);
    });

    test('withTarget reroutes one stage and marks the table custom', () {
      final t = RoutingTable.allFlash().withTarget(
        V2Stage.wpVerify,
        const RouteTarget(provider: V2Provider.claude, model: 'claude-x', contextMode: ContextMode.full),
      );
      expect(t.presetName, RoutingTable.presetCustom);
      expect(t.targetFor(V2Stage.wpVerify).provider, V2Provider.claude);
      expect(t.targetFor(V2Stage.wpVerify).model, 'claude-x');
      expect(t.targetFor(V2Stage.wpExecute).provider, V2Provider.gemini);
    });
  });

  group('RoutingTable json', () {
    test('roundtrip incl. compat base url, key, max tokens and preset', () {
      final t = RoutingTable.claudePlansFlashExecutes()
          .withTarget(
            V2Stage.wpExecute,
            const RouteTarget(
              provider: V2Provider.openaiCompatible,
              model: 'eu-open-weight-70b',
              contextMode: ContextMode.selected,
              maxOutputTokens: 16000,
            ),
          )
          .copyWith(
              openaiCompatBaseUrl: 'https://eu.example/v1', openaiCompatApiKey: 'k1', presetName: 'my-mix');

      final json = jsonDecode(t.toPrettyJson()) as Map<String, dynamic>;
      expect(json['preset'], 'my-mix');
      expect((json['stages'] as Map)['wp_execute']['provider'], 'openai_compatible');
      expect((json['openaiCompatible'] as Map)['baseUrl'], 'https://eu.example/v1');

      final back = RoutingTable.fromJson(json);
      expect(back.presetName, 'my-mix');
      expect(back.openaiCompatBaseUrl, 'https://eu.example/v1');
      expect(back.openaiCompatApiKey, 'k1');
      expect(back.effectiveCompatApiKey, 'k1');
      expect(back.hasCompatEndpoint, isTrue);
      final exec = back.targetFor(V2Stage.wpExecute);
      expect(exec.provider, V2Provider.openaiCompatible);
      expect(exec.model, 'eu-open-weight-70b');
      expect(exec.maxOutputTokens, 16000);
      expect(exec.contextMode, ContextMode.selected);
      for (final s in V2Stage.values) {
        if (s == V2Stage.wpExecute) continue;
        expect(back.targetFor(s).provider, t.targetFor(s).provider, reason: s.key);
        expect(back.targetFor(s).model, t.targetFor(s).model, reason: s.key);
        expect(back.targetFor(s).contextMode, t.targetFor(s).contextMode, reason: s.key);
        expect(back.targetFor(s).maxOutputTokens, isNull, reason: s.key);
      }
    });

    test('fromJson tolerates missing stages, garbage values and empty compat block', () {
      final back = RoutingTable.fromJson({
        'stages': {
          'wp_verify': {'provider': 'CLAUDE', 'model': '', 'contextMode': 'weird', 'maxOutputTokens': '0'},
          'unknown_stage': {'provider': 'claude'},
          'review_map': 'not a map',
        },
        'openaiCompatible': {'baseUrl': '', 'apiKey': ''},
      });
      expect(back.presetName, RoutingTable.presetCustom);
      final verify = back.targetFor(V2Stage.wpVerify);
      expect(verify.provider, V2Provider.claude);
      expect(verify.model, kV2FlashModel);
      expect(verify.contextMode, ContextMode.selected);
      expect(verify.maxOutputTokens, isNull);
      expect(back.targetFor(V2Stage.reviewMap).provider, V2Provider.gemini);
      expect(back.targetFor(V2Stage.specCraft).contextMode, ContextMode.surface);
      expect(back.openaiCompatBaseUrl, isNull);
      expect(back.hasCompatEndpoint, isFalse);
      expect(RoutingTable.fromJson({}).targetFor(V2Stage.reviewReduce).contextMode, ContextMode.none);
    });

    test('toSnapshot renders provider/model · contextMode per stage key', () {
      final snap = RoutingTable.allFlash().toSnapshot();
      expect(snap['preset'], 'all-flash');
      expect(snap['wp_execute'], 'gemini/gemini-3.8-flash · selected');
      expect(snap['review_reduce'], 'gemini/gemini-3.8-flash · none');
    });

    test('provider lookup is tolerant', () {
      expect(v2ProviderOf('openai-compatible'), V2Provider.openaiCompatible);
      expect(v2ProviderOf('openaiCompatible'), V2Provider.openaiCompatible);
      expect(v2ProviderOf('compat'), V2Provider.openaiCompatible);
      expect(v2ProviderOf('Gemini'), V2Provider.gemini);
      expect(v2ProviderOf('x'), isNull);
      expect(V2Provider.openaiCompatible.label, 'OpenAI-compatible');
    });
  });

  group('StageRouter', () {
    tearDown(() {
      StageRouter.instance.tableNotifier.value = RoutingTable.allFlash();
    });

    test('compat availability needs base url and key', () {
      final router = StageRouter.instance;
      expect(router.isAvailable(V2Provider.openaiCompatible, table: RoutingTable.allFlash()), isFalse);
      expect(
        router.isAvailable(
          V2Provider.openaiCompatible,
          table: RoutingTable.allFlash()
              .copyWith(openaiCompatBaseUrl: 'https://eu.example/v1', openaiCompatApiKey: 'k'),
        ),
        isTrue,
      );
    });

    test('dataSourceFor builds the routed provider with the routed model', () {
      final router = StageRouter.instance;

      router.tableNotifier.value = RoutingTable.allFlash();
      expect(
        router.dataSourceFor(V2Stage.wpExecute, projectRoot: '/p', additionalInstructions: ''),
        isA<GeminiDataSource>(),
      );

      router.tableNotifier.value = RoutingTable.allClaude();
      expect(
        router.dataSourceFor(V2Stage.specCraft, projectRoot: '/p', additionalInstructions: ''),
        isA<ClaudeDataSource>(),
      );

      router.tableNotifier.value = RoutingTable.allFlash()
          .withTarget(
            V2Stage.wpVerify,
            const RouteTarget(
                provider: V2Provider.openaiCompatible,
                model: 'my-model',
                contextMode: ContextMode.selected,
                maxOutputTokens: 8000),
          )
          .copyWith(openaiCompatBaseUrl: 'https://eu.example/v1/', openaiCompatApiKey: 'k');
      final ds = router.dataSourceFor(V2Stage.wpVerify, projectRoot: '/p', additionalInstructions: 'x');
      expect(ds, isA<OpenAiCompatibleDataSource>());
      final compat = ds as OpenAiCompatibleDataSource;
      expect(compat.model, 'my-model');
      expect(compat.baseUrl, 'https://eu.example/v1');
      expect(compat.maxOutputTokens, 8000);
      expect(compat.chatCompletionsUri.toString(), 'https://eu.example/v1/chat/completions');
      expect(compat.additionalInstructions, 'x');

      router.tableNotifier.value = RoutingTable.allFlash().withTarget(
        V2Stage.wpVerify,
        const RouteTarget(
            provider: V2Provider.openaiCompatible, model: 'm', contextMode: ContextMode.selected),
      );
      expect(
        () => router.dataSourceFor(V2Stage.wpVerify, projectRoot: '/p', additionalInstructions: ''),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('OpenAiCompatibleDataSource helpers', () {
    test('normalizeBaseUrl strips slashes and a pasted chat/completions suffix', () {
      expect(OpenAiCompatibleDataSource.normalizeBaseUrl(' https://x/v1/ '), 'https://x/v1');
      expect(OpenAiCompatibleDataSource.normalizeBaseUrl('https://x/v1/chat/completions/'), 'https://x/v1');
    });

    test('extractJsonObject tolerates fences and prose around the object', () {
      expect(OpenAiCompatibleDataSource.extractJsonObject('```json\n{"a": 1}\n```'), {'a': 1});
      expect(OpenAiCompatibleDataSource.extractJsonObject('Sure: {"a": {"b": 2}} done'), {
        'a': {'b': 2}
      });
      expect(OpenAiCompatibleDataSource.extractJsonObject('no json here'), isNull);
      expect(OpenAiCompatibleDataSource.extractJsonObject('{broken'), isNull);
    });

    test('extractContentText handles string and part-list content', () {
      expect(
        OpenAiCompatibleDataSource.extractContentText({
          'choices': [
            {
              'message': {'content': 'hello'}
            }
          ]
        }),
        'hello',
      );
      expect(
        OpenAiCompatibleDataSource.extractContentText({
          'choices': [
            {
              'message': {
                'content': [
                  {'type': 'text', 'text': 'a'},
                  {'type': 'text', 'text': 'b'}
                ]
              }
            }
          ]
        }),
        'ab',
      );
      expect(OpenAiCompatibleDataSource.extractContentText({'choices': []}), isNull);
    });

    test('normalizeRawResponse makes StructuredCallUsage.fromRawResponse work', () {
      final raw = OpenAiCompatibleDataSource.normalizeRawResponse({
        'usage': {'prompt_tokens': 1200, 'completion_tokens': 300, 'total_tokens': 1500},
        'choices': [],
      }, fallbackModel: 'eu-model');
      final usage = StructuredCallUsage.fromRawResponse(jsonEncode(raw));
      expect(usage.inputTokens, 1200);
      expect(usage.outputTokens, 300);
      expect(usage.model, 'eu-model');

      final keep = OpenAiCompatibleDataSource.normalizeRawResponse({
        'model': 'reported',
        'usage': {'input_tokens': 5, 'prompt_tokens': 9},
      }, fallbackModel: 'fallback');
      expect((keep['usage'] as Map)['input_tokens'], 5);
      expect(keep['model'], 'reported');
    });

    test('historyMessages alternates roles and merges consecutive same roles', () {
      final msgs = OpenAiCompatibleDataSource.historyMessages([
        {'role': 'user', 'content': 'q1'},
        {'role': 'user', 'content': 'q1b'},
        {
          'role': 'assistant',
          'content': [
            {'type': 'input_text', 'text': 'a1'}
          ]
        },
      ]);
      expect(msgs.length, 2);
      expect(msgs[0]['role'], 'user');
      expect(msgs[0]['content'], contains('q1'));
      expect(msgs[0]['content'], contains('q1b'));
      expect(msgs[1]['role'], 'assistant');
      expect(msgs[1]['content'], contains('a1'));
      expect(OpenAiCompatibleDataSource.historyMessages(null), isEmpty);
    });
  });

  group('V2Config', () {
    test('defaults, json roundtrip and basename lookup', () {
      const cfg = V2Config(verifyCommands: {'homepage_v2': 'npm run build', 'skadedyr_api': 'dart analyze'});
      expect(cfg.fixLoopCap, 2);
      expect(cfg.contextBudgetTokens, 150000);
      expect(cfg.checkpointAfterSpec, isTrue);
      expect(cfg.gateTimeout, const Duration(seconds: 600));

      expect(cfg.commandForProjectRoot('/ws/homepage_v2'), 'npm run build');
      expect(cfg.commandForProjectRoot('/ws/homepage_v2/'), 'npm run build');
      expect(cfg.commandForProjectRoot('C:\\ws\\Skadedyr_API'), 'dart analyze');
      expect(cfg.commandForProjectRoot('/ws/other'), isNull);
      expect(cfg.commandForProjectName(''), isNull);

      final json = jsonDecode(cfg.toPrettyJson()) as Map<String, dynamic>;
      expect((json['projects'] as Map)['homepage_v2'], {'verifyCommand': 'npm run build'});
      final back = V2Config.fromJson(json);
      expect(back.verifyCommands, cfg.verifyCommands);
      expect(back.fixLoopCap, 2);
      expect(back.gateTimeoutSeconds, 600);
    });

    test('fromJson accepts flat verifyCommands, string projects, budgetTokens alias and clamps', () {
      final cfg = V2Config.fromJson({
        'projects': {
          'a': 'cmd a',
          'b': {'command': 'cmd b'},
          'empty': {'verifyCommand': ''}
        },
        'verifyCommands': {'c': 'cmd c'},
        'fixLoopCap': -1,
        'budgetTokens': 90000,
        'checkpointAfterSpec': 'false',
        'gateTimeoutSeconds': '120',
      });
      expect(cfg.verifyCommands, {'a': 'cmd a', 'b': 'cmd b', 'c': 'cmd c'});
      expect(cfg.fixLoopCap, 0);
      expect(cfg.contextBudgetTokens, 90000);
      expect(cfg.checkpointAfterSpec, isFalse);
      expect(cfg.gateTimeoutSeconds, 120);
    });

    test('withCommand sets and removes', () {
      final cfg = V2Config.defaults.withCommand('x', 'go').withCommand('y', 'run');
      expect(cfg.verifyCommands, {'x': 'go', 'y': 'run'});
      expect(cfg.withCommand('x', '').verifyCommands, {'y': 'run'});
    });
  });

  group('VerifyCommandRunner', () {
    test('echo ok → exit 0, tail contains ok', () async {
      final r = await VerifyCommandRunner.run(command: 'echo ok', workingDirectory: '.');
      expect(r.exitCode, 0);
      expect(r.ok, isTrue);
      expect(r.tail, contains('ok'));
      expect(r.command, 'echo ok');
      expect(r.attempt, 1);
    });

    test('exit 3 → exit 3, stderr in tail', () async {
      final r =
          await VerifyCommandRunner.run(command: 'echo boom 1>&2; exit 3', workingDirectory: '.', attempt: 2);
      expect(r.exitCode, 3);
      expect(r.ok, isFalse);
      expect(r.tail, contains('boom'));
      expect(r.attempt, 2);
    });

    test('timeout → exit -1 with a note', () async {
      final r = await VerifyCommandRunner.run(
        command: 'sleep 2',
        workingDirectory: '.',
        timeout: const Duration(milliseconds: 300),
      );
      expect(r.exitCode, -1);
      expect(r.tail, contains('timed out'));
    });

    test('missing working directory → exit -1, never throws', () async {
      final r =
          await VerifyCommandRunner.run(command: 'echo x', workingDirectory: '/definitely/not/here/xyz');
      expect(r.exitCode, -1);
      expect(r.tail, contains('failed to start'));
    });

    test('tailOf strips ANSI and caps lines', () {
      final many = List.generate(200, (i) => 'line $i').join('\n');
      final tail = VerifyCommandRunner.tailOf('\x1B[31m$many\x1B[0m');
      expect(tail, isNot(contains('\x1B')));
      expect(tail.split('\n').length, 120);
      expect(tail, startsWith('line 80'));
      expect(tail, endsWith('line 199'));
    });

    test('gatesFor: distinct owner projects with a configured command only', () {
      const cfg = V2Config(verifyCommands: {'web': 'npm run build', 'ref': 'never'});
      final targets = VerifyCommandRunner.gatesFor(
        writtenRelPaths: ['web/src/a.ts', './web/src/b.tsx', 'api/lib/x.dart', 'other/z.ts', 'ref/src/r.ts'],
        snapshot: _workspaceSnapshot(),
        config: cfg,
      );
      expect(targets.length, 2);
      expect(targets[0].projectRoot, '/ws/ref');
      expect(targets[1].projectRoot, '/ws/web');
      expect(targets[1].command, 'npm run build');
      expect(targets[1].projectName, 'web');

      final none = VerifyCommandRunner.gatesFor(
        writtenRelPaths: ['api/lib/x.dart'],
        snapshot: _workspaceSnapshot(),
        config: cfg,
      );
      expect(none, isEmpty);
    });
  });

  group('MicroCallLog', () {
    test('entry builder and stats breakdown', () {
      final target = RoutingTable.allFlash().targetFor(V2Stage.wpExecute);
      final e1 = MicroCallLog.entry(
        stage: V2Stage.wpExecute,
        target: target,
        wpIndex: 2,
        usage: const StructuredCallUsage(inputTokens: 1000, outputTokens: 200, model: 'gemini-3.8-flash-001'),
        fullFiles: 4,
        surfaceFiles: 30,
        duration: const Duration(seconds: 12),
        retries: 1,
      );
      expect(e1.stage, 'wp_execute');
      expect(e1.provider, 'gemini');
      expect(e1.model, 'gemini-3.8-flash-001');
      expect(e1.contextMode, 'selected');
      expect(e1.wpIndex, 2);

      final e2 = MicroCallLog.entry(stage: V2Stage.wpVerify, target: target);
      expect(e2.model, kV2FlashModel);

      final e3 = StageLogEntry(
        at: DateTime(2026, 9, 20),
        stage: 'wp_verify',
        provider: 'openai_compatible',
        model: 'mystery-model',
        inputTokens: 500,
        outputTokens: 50,
        durationMs: 3000,
      );

      final stats = MicroCallStats.from([e1, e2, e3]);
      expect(stats.calls, 3);
      expect(stats.inputTokens, 1500);
      expect(stats.outputTokens, 250);
      expect(stats.totalDuration, const Duration(seconds: 15));
      expect(stats.knownCostUsd, greaterThan(0));
      expect(stats.callsWithUnknownCost, 1);
      expect(stats.byStage.keys.toList(), ['wp_execute', 'wp_verify']);
      expect(stats.byStage['wp_verify']!.calls, 2);
      expect(stats.byProvider.keys.toList(), ['gemini', 'openai_compatible']);
      expect(stats.byProvider['openai_compatible']!.callsWithUnknownCost, 1);
      expect(stats.costLabel, contains('unknown price'));
      expect(MicroCallStats.empty.costLabel, 'no calls yet');
      expect(stats.toMarkdown(), contains('| wp_execute |'));
    });
  });
}
