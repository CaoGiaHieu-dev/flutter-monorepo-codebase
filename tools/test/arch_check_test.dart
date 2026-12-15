import 'dart:io';

import 'package:test/test.dart';

import '../arch_check/dart_source.dart';
import '../arch_check/native_imports.dart';
import '../arch_check/platform_forks.dart';
import 'support/tool_harness.dart';

/// `tools/arch_check/check.dart` — CI Gate 1.
///
/// One clean and one violating fixture per rule. Each fixture is a complete,
/// minimal workspace, so a rule is proven to fire on its own trigger and to
/// stay quiet on the pattern it is meant to allow — not merely on a tree that
/// happens to contain neither.
void main() {
  late CompiledTool tool;

  setUpAll(() async {
    tool = await CompiledTool.compile('tools/arch_check/check.dart');
  });
  tearDownAll(() => tool.dispose());

  Future<ToolRun> check(Map<String, String> files) {
    final ws = TempWorkspace.create({'pubspec.yaml': 'name: ws\n', ...files});
    return tool.run(const [], workingDirectory: ws.root);
  }

  /// Asserts [run] passed and that [rule]'s section is absent.
  void expectClean(ToolRun run, String rule) {
    expect(run, exitsWith(0));
    expect(run.output, isNot(contains('$rule — ')));
    expect(run.output, contains('All architecture rules hold'));
  }

  /// Asserts [run] failed on [rule] and pointed at [location].
  void expectViolation(ToolRun run, String rule, String location) {
    expect(run, exitsWith(1));
    expect(run.output, contains('$rule — '));
    expect(run.output, contains(location));
  }

  test('an empty workspace is a failure, never a clean pass', () async {
    final run = await check(const {});
    expect(run, exitsWith(1));
    expect(run.output, contains('No workspace packages found'));
  });

  test('an unknown argument exits 64', () async {
    final ws = TempWorkspace.create({'pubspec.yaml': 'name: ws\n'});
    final run = await tool.run(const ['--fix'], workingDirectory: ws.root);
    expect(run, exitsWith(64));
  });

  /// A workspace of the real shape: two platform groups and two modules.
  /// [extra] adds or replaces files.
  Map<String, String> layout([Map<String, String> extra = const {}]) => {
    'platform/core/pubspec.yaml': pubspec('platform_core'),
    'platform/core/lib/domain.dart': "export 'src/domain/result.dart';\n",
    'platform/core/lib/src/domain/result.dart': 'class Result {}\n',
    'platform/ui/pubspec.yaml': pubspec('platform_ui', deps: ['platform_core']),
    'modules/a/pubspec.yaml': pubspec('a', deps: ['platform_core', 'b']),
    'modules/a/lib/a.dart': "export 'src/api/a_navigator.dart';\n",
    'modules/a/lib/src/api/a_navigator.dart': 'abstract class ANavigator {}\n',
    'modules/a/lib/src/domain/entity.dart':
        "import 'package:platform_core/domain.dart';\n"
        "import 'package:a/src/domain/other.dart';\n"
        "import 'other.dart';\n",
    'modules/a/lib/src/domain/other.dart': 'class Other {}\n',
    'modules/a/lib/src/data/repo.dart': "import '../domain/entity.dart';\n",
    'modules/a/lib/src/feature/page.dart':
        "import '../domain/entity.dart';\n"
        "import 'package:b/b.dart';\n",
    'modules/b/pubspec.yaml': pubspec('b'),
    'modules/b/lib/b.dart': '',
    'modules/b/lib/src/feature/x.dart': '',
    'apps/demo/pubspec.yaml': pubspec('demo_app', deps: ['a']),
    'apps/demo/lib/di/injection.dart': "import 'package:a/a.dart';\n",
    ...extra,
  };

  group('layering (R1, R2, R3, R10, R11)', () {
    test('the real shape passes', () async {
      final run = await check(layout());
      expect(run, exitsWith(0), reason: run.output);
    });

    test(
      'R1: platform importing, declaring or testing a module fails',
      () async {
        final run = await check(
          layout({
            'platform/ui/pubspec.yaml': pubspec(
              'platform_ui',
              deps: ['platform_core'],
              devDeps: ['b'],
            ),
            'platform/ui/lib/x.dart': "import 'package:a/a.dart';\n",
            'platform/ui/test/x_test.dart': "import 'package:b/b.dart';\n",
          }),
        );
        expectViolation(run, 'R1', 'platform/ui/lib/x.dart:1');
        expect(run.output, contains('platform/ui/test/x_test.dart:1'));
        expect(run.output, contains('depends on module `b`'));
      },
    );

    test('R2: a domain file reaching Flutter, the UI layer, another '
        'workspace package or dart:ui fails', () async {
      final run = await check(
        layout({
          'modules/a/lib/src/domain/bad.dart':
              "import 'package:flutter/material.dart';\n"
              "import '../feature/page.dart';\n"
              "import 'package:platform_core/platform_core.dart';\n"
              "import 'dart:ui';\n",
        }),
      );
      expectViolation(run, 'R2', 'modules/a/lib/src/domain/bad.dart:1');
      for (final line in [2, 3, 4]) {
        expect(run.output, contains('modules/a/lib/src/domain/bad.dart:$line'));
      }
    });

    test(
      'R2: a hosted Flutter plugin in the domain fails, pure Dart passes',
      () async {
        final run = await check(
          layout({
            ...hostedPackages({
              'plugin_x':
                  'name: plugin_x\nflutter:\n  plugin:\n    platforms: {}\n',
              'pure_x': 'name: pure_x\n',
            }),
            'modules/a/pubspec.yaml': pubspec(
              'a',
              deps: ['platform_core', 'b', 'plugin_x', 'pure_x'],
            ),
            'modules/a/lib/src/domain/p.dart':
                "import 'package:pure_x/pure_x.dart';\n"
                "import 'package:plugin_x/plugin_x.dart';\n",
          }),
        );
        expectViolation(run, 'R2', 'modules/a/lib/src/domain/p.dart:2');
        expect(
          run.output,
          isNot(contains('modules/a/lib/src/domain/p.dart:1')),
        );
      },
    );

    test(
      'R3: feature -> data, data -> feature and api -> domain fail',
      () async {
        final run = await check(
          layout({
            'modules/a/lib/src/feature/f.dart': "import '../data/repo.dart';\n",
            'modules/a/lib/src/data/d.dart':
                "import 'package:a/src/feature/page.dart';\n",
            'modules/a/lib/src/api/x.dart': "import '../domain/entity.dart';\n",
          }),
        );
        expectViolation(run, 'R3', 'modules/a/lib/src/feature/f.dart:1');
        expect(run.output, contains('modules/a/lib/src/data/d.dart:1'));
        expect(run.output, contains('modules/a/lib/src/api/x.dart:1'));
      },
    );

    test('R3: another module is reached through its public API, from the '
        'feature only', () async {
      final run = await check(
        layout({
          'modules/a/lib/src/feature/f.dart':
              "import 'package:b/src/feature/x.dart';\n",
          'modules/a/lib/src/data/d.dart': "import 'package:b/b.dart';\n",
        }),
      );
      expectViolation(run, 'R3', 'modules/a/lib/src/feature/f.dart:1');
      expect(run.output, contains('past its public API'));
      expect(run.output, contains('modules/a/lib/src/data/d.dart:1'));
    });

    test('R10: an app file other than lib/di/injection.dart importing a '
        'module fails', () async {
      final run = await check(
        layout({
          'apps/demo/lib/main.dart': "import 'package:a/a.dart';\n",
          'apps/demo/test/t_test.dart': "import 'package:a/a.dart';\n",
          'apps/demo/test/di/injection.dart': "import 'package:a/a.dart';\n",
        }),
      );
      expectViolation(run, 'R10', 'apps/demo/lib/main.dart:1');
      expect(run.output, contains('apps/demo/test/t_test.dart:1'));
      expect(run.output, contains('apps/demo/test/di/injection.dart:1'));
    });

    test(
      'R11: a group reaching a later group, or an unknown group, fails',
      () async {
        final run = await check(
          layout({
            'platform/core/pubspec.yaml': pubspec(
              'platform_core',
              deps: ['platform_ui'],
            ),
            'platform/state/pubspec.yaml': pubspec('platform_state'),
          }),
        );
        expectViolation(run, 'R11', 'platform/core/pubspec.yaml');
        expect(run.output, contains('core may depend on no other platform'));
        expect(run.output, contains('platform/state, which is not a platform'));
      },
    );
  });

  group('R4 constants live in utils/', () {
    test('public constants in utils/ and private ones anywhere pass', () async {
      final run = await check({
        'platform/infra/foo/pubspec.yaml': pubspec('core_foo'),
        'platform/infra/foo/lib/src/utils/foo_keys.dart':
            "class FooKeys {\n  static const String KEY = 'k';\n}\n",
        'platform/infra/foo/lib/src/foo.dart':
            'class Foo {\n  static const _limit = 3;\n'
            '  int get limit => _limit;\n}\n',
      });
      expectClean(run, 'R4');
    });

    test('a public constant outside utils/ fails', () async {
      final run = await check({
        'platform/infra/foo/pubspec.yaml': pubspec('core_foo'),
        'platform/infra/foo/lib/src/foo.dart':
            "class Foo {\n  static const String KEY = 'k';\n}\n",
      });
      expectViolation(run, 'R4', 'platform/infra/foo/lib/src/foo.dart:2');
    });
  });

  group('R5 every import is declared', () {
    test('an import declared under dependencies passes', () async {
      final run = await check({
        'platform/infra/foo/pubspec.yaml': pubspec('core_foo', deps: ['yaml']),
        'platform/infra/foo/lib/foo.dart': "import 'package:yaml/yaml.dart';\n",
      });
      expectClean(run, 'R5');
    });

    test('an import declared only under dev_dependencies fails', () async {
      final run = await check({
        'platform/infra/foo/pubspec.yaml': pubspec(
          'core_foo',
          devDeps: ['yaml'],
        ),
        // A multi-line directive: the `show` clause wraps.
        'platform/infra/foo/lib/foo.dart':
            "import 'package:yaml/yaml.dart'\n    show loadYaml;\n",
      });
      expectViolation(run, 'R5', 'platform/infra/foo/lib/foo.dart:1');
    });
  });

  group('R6 a file named like generated output carries the header', () {
    test('a generated file with its header raises nothing', () async {
      final run = await check({
        'platform/infra/foo/pubspec.yaml': pubspec('core_foo'),
        'platform/infra/foo/lib/foo.g.dart':
            '// GENERATED CODE - DO NOT MODIFY BY HAND\n',
      });
      expectClean(run, 'R6');
      expect(run.output, isNot(contains('generator header')));
    });

    test('a headerless file named like generated output fails', () async {
      final run = await check({
        'platform/infra/foo/pubspec.yaml': pubspec('core_foo'),
        'platform/infra/foo/lib/foo.g.dart': 'class Edited {}\n',
      });
      expectViolation(run, 'R6', 'platform/infra/foo/lib/foo.g.dart');
      expect(run.output, contains('generator header'));
    });

    test(
      'every conventional suffix needs the header, not just .g.dart',
      () async {
        final run = await check({
          'platform/infra/foo/pubspec.yaml': pubspec('core_foo'),
          'platform/infra/foo/lib/a.freezed.dart': 'class A {}\n',
          'platform/infra/foo/lib/b.config.dart': 'class B {}\n',
          'platform/infra/foo/lib/c.module.dart': 'class C {}\n',
        });
        expectViolation(run, 'R6', 'platform/infra/foo/lib/a.freezed.dart');
        expect(run.output, contains('platform/infra/foo/lib/b.config.dart'));
        expect(run.output, contains('platform/infra/foo/lib/c.module.dart'));
      },
    );

    test('a headerless lookalike is read by the other rules as hand-written '
        'code, so it cannot smuggle a violation past them', () async {
      final run = await check({
        'platform/infra/foo/pubspec.yaml': pubspec('core_foo'),
        'platform/infra/foo/lib/size_ext.g.dart': 'final gap = 16.w;\n',
        'platform/infra/foo/lib/size_ext.config.dart': 'final gap = 16.h;\n',
        'platform/infra/foo/lib/zz.freezed.dart':
            'void f() { debugPrint("x"); }\n',
      });
      expect(run, exitsWith(1));
      expect(run.output, contains('R7 — '));
      expect(run.output, contains('platform/infra/foo/lib/size_ext.g.dart:1'));
      expect(run.output, contains('size_ext.config.dart:1'));
      expect(run.output, contains('R19 — '));
      expect(run.output, contains('platform/infra/foo/lib/zz.freezed.dart:1'));
    });

    test(
      'a fake header must be the leading comment, not text further down',
      () async {
        final run = await check({
          'platform/infra/foo/pubspec.yaml': pubspec('core_foo'),
          'platform/infra/foo/lib/foo.g.dart':
              'class Edited {}\n// GENERATED CODE - DO NOT MODIFY BY HAND\n',
        });
        expectViolation(run, 'R6', 'platform/infra/foo/lib/foo.g.dart');
      },
    );

    test(
      'a hand-written file in gen/ or generated/ is not generated',
      () async {
        final run = await check({
          'platform/ui/pubspec.yaml': pubspec('platform_ui'),
          'platform/ui/lib/src/gen/zz_gen.dart':
              'import \'package:x/x.dart\';\nfinal a = 16.w;\n',
          'platform/ui/lib/src/generated/hand.dart':
              'import \'package:flutter/material.dart\';\n'
              'Widget w() { debugPrint("x"); return const SizedBox(width: 16); }\n',
          'modules/x/pubspec.yaml': pubspec('x'),
        });
        expect(run, exitsWith(1));
        expect(
          run.output,
          contains('platform/ui/lib/src/gen/zz_gen.dart:1'),
        );
        expect(run.output, contains('R7 — '));
        expect(run.output, contains('R19 — '));
        expect(run.output, contains('R20 — '));
        expect(run.output, contains('R1 — '));
      },
    );

    test('real generator output in gen/ is skipped: flutter_gen by its header, '
        'gen-l10n by the l10n.yaml output-dir', () async {
      final run = await check({
        'platform/ui/pubspec.yaml': pubspec('platform_ui'),
        'platform/ui/l10n.yaml':
            'arb-dir: assets/language\noutput-dir: lib/src/gen/language\n',
        'platform/ui/lib/src/gen/assets.gen.dart':
            '// dart format width=80\n/// GENERATED CODE - DO NOT MODIFY BY HAND\n'
            'final a = 16.w;\n',
        'platform/ui/lib/src/gen/language/app_localizations.dart':
            "import 'package:x/x.dart';\nfinal a = 16.w;\n",
      });
      expectClean(run, 'R7');
      expect(run.output, isNot(contains('R1 — ')));
    });
  });

  group('R7 responsive sizing goes through BuildContext', () {
    const header = "import 'package:core_responsive/core_responsive.dart';\n";

    test('context.w(...) and a commented 16.w pass', () async {
      final run = await check({
        'platform/infra/foo/pubspec.yaml': pubspec(
          'core_foo',
          deps: ['core_responsive'],
        ),
        'platform/infra/foo/lib/foo.dart':
            '$header'
            'double pad(dynamic context) => context.w(16); // not 16.w\n',
      });
      expectClean(run, 'R7');
    });

    test('a bare 16.h fails', () async {
      final run = await check({
        'platform/infra/foo/pubspec.yaml': pubspec(
          'core_foo',
          deps: ['core_responsive'],
        ),
        'platform/infra/foo/lib/foo.dart': '${header}final gap = 16.h;\n',
      });
      expectViolation(run, 'R7', 'platform/infra/foo/lib/foo.dart:2');
    });

    test(
      'a bare .w in a file that never imports core_responsive fails',
      () async {
        final run = await check({
          'platform/infra/foo/pubspec.yaml': pubspec('core_foo'),
          'platform/infra/foo/lib/foo.dart': 'final gap = 16.w;\n',
        });
        expectViolation(run, 'R7', 'platform/infra/foo/lib/foo.dart:1');
      },
    );

    test('a module widget with a bare .sp fails; a string and a generated '
        'file do not', () async {
      final run = await check({
        'modules/foo/pubspec.yaml': pubspec('foo'),
        'modules/foo/lib/src/feature/a.dart': "const label = 'size 16.sp';\n",
        'modules/foo/lib/src/feature/a.g.dart':
            '// GENERATED CODE - DO NOT MODIFY BY HAND\nfinal gap = 16.w;\n',
      });
      expectClean(run, 'R7');
      final bad = await check({
        'modules/foo/pubspec.yaml': pubspec('foo'),
        'modules/foo/lib/src/feature/a.dart': 'final f = (2 + 1).sp;\n',
      });
      expectViolation(bad, 'R7', 'modules/foo/lib/src/feature/a.dart:1');
    });
  });

  group('R7 receivers and declarations', () {
    Future<ToolRun> lib(String source) => check({
      'platform/infra/foo/pubspec.yaml': pubspec('core_foo'),
      'platform/infra/foo/lib/foo.dart': source,
    });

    for (final bad in const {
      'a receiver and its dot on different lines': 'final a = 16\n    .w;\n',
      'a parenthesised sum split from its dot': 'final a = (4 + 4)\n    .h;\n',
      'a decimal receiver': 'final a = 1.5.sp;\n',
      'a leading-dot decimal': 'final a = .5.w;\n',
      'a sum with a variable': 'final a = (gap * 2).w;\n',
      'a sum after return': 'double f() {\n  return (4 + 4).r;\n}\n',
      'a nested group': 'final a = ((1 + 2) * 3).h;\n',
      'a spaced dot': 'final a = 16 . w;\n',
    }.entries) {
      test('${bad.key} fails', () async {
        final run = await lib(bad.value);
        expect(run, exitsWith(1));
        expect(run.output, contains('R7 — '));
        expect(run.output, contains('platform/infra/foo/lib/foo.dart:'));
      });
    }

    for (final ok in const {
      'Color.fromARGB(...).r': 'final a = Color.fromARGB(255, 0, 0, 0).r;\n',
      'a color after withValues': 'final a = c.withValues(alpha: .5).r;\n',
      'Size(a, b).h': 'final a = Size(a, b).h;\n',
      'a cast group': 'final a = (c as Color).r;\n',
      'a null-coalescing group': 'final a = (c ?? other).r;\n',
      'a ternary group': 'final a = (x ? one : two).h;\n',
      'an identifier ending in a digit': 'final a = pad2.w;\n',
      'a version-looking chain': 'final a = v1.2.r;\n',
      'a call of the extension (skipped on purpose)': 'final a = 16.w(c);\n',
      'a member that merely starts with the letter': 'final a = 4.hashCode;\n',
      'the real API': 'final a = context.w(16) + context.h(8);\n',
    }.entries) {
      test('${ok.key} passes', () async {
        final run = await lib(ok.value);
        expectClean(run, 'R7');
      });
    }

    test('a num extension named like a sizing extension is reported at its '
        'declaration', () async {
      final run = await lib(
        'extension SizeX on num {\n'
        '  double get w => this * 2;\n'
        '  double h(Object c) => this * 3;\n'
        '  String get label => "x";\n'
        '}\n',
      );
      expectViolation(run, 'R7', 'platform/infra/foo/lib/foo.dart:2');
      expect(run.output, contains('platform/infra/foo/lib/foo.dart:3'));
      expect(run.output, contains('an extension on `num` declares `w`'));
    });

    test('other extensions, and other members of a num one, pass', () async {
      final run = await lib(
        'extension Money on num {\n  String get label => "x";\n'
        '  double get half => this / 2;\n}\n'
        'extension Words on String {\n  int get w => 1;\n  int get r => 2;\n}\n'
        'extension Ints on int {\n  bool get isHuge => this > 9;\n}\n',
      );
      expectClean(run, 'R7');
    });
  });

  group('R8 removable contracts resolve optionally', () {
    /// `IFooContract` is declared in core_di and implemented only in
    /// `modules/foo`, so it disappears when that module is removed.
    Map<String, String> contractFixture(String shellLookup) => {
      'platform/core/pubspec.yaml': pubspec('platform_core'),
      'platform/core/lib/src/contracts/i_foo_contract.dart':
          'abstract class IFooContract {}\n',
      'modules/foo/pubspec.yaml': pubspec(
        'foo',
        deps: ['platform_core'],
      ),
      'modules/foo/lib/src/feature/foo.dart':
          "import 'package:platform_core/platform_core.dart';\n"
          'class FooImpl implements IFooContract {}\n'
          // The owning module may resolve its own contract eagerly.
          'final own = getIt<IFooContract>();\n',
      'platform/shell/pubspec.yaml': pubspec(
        'platform_shell',
        deps: ['platform_core'],
      ),
      'platform/shell/lib/shell.dart':
          "import 'package:platform_core/platform_core.dart';\n$shellLookup\n",
    };

    test('getItOrNull outside the module, getIt inside it, pass', () async {
      final run = await check(
        contractFixture('final foo = getItOrNull<IFooContract>();'),
      );
      expectClean(run, 'R8');
    });

    test('a throwing getIt outside the owning module fails', () async {
      final run = await check(
        contractFixture('final foo = getIt<IFooContract>();'),
      );
      expectViolation(run, 'R8', 'platform/shell/lib/shell.dart:2');
      expect(run.output, contains('modules/foo'));
    });

    group('every spelling of a throwing lookup', () {
      for (final spelling in const {
        'getIt.get<T>()': 'final foo = getIt.get<IFooContract>();',
        'getIt.getAll<T>()': 'final foo = getIt.getAll<IFooContract>();',
        'getIt.getAsync<T>()': 'final foo = getIt.getAsync<IFooContract>();',
        'GetIt.I<T>()': 'final foo = GetIt.I<IFooContract>();',
        'GetIt.instance<T>()': 'final foo = GetIt.instance<IFooContract>();',
        'GetIt.instance.get<T>()':
            'final foo = GetIt.instance.get<IFooContract>();',
        'a type argument on the next line':
            'final foo = getIt<\n  IFooContract\n>();',
        'a spaced type argument': 'final foo = getIt < IFooContract > ();',
        'an untyped getIt() assigned to a declared type':
            'final IFooContract foo = getIt();',
        'an untyped getIt.get() assigned to a declared type':
            'IFooContract foo = getIt.get();',
      }.entries) {
        test('${spelling.key} fails', () async {
          final run = await check(contractFixture(spelling.value));
          expect(run, exitsWith(1));
          expect(run.output, contains('R8 — '));
          expect(
            run.output,
            contains('platform/shell/lib/shell.dart:2'),
          );
        });
      }

      for (final spelling in const {
        'a private GetIt field':
            'final GetIt _getIt;\nShell(this._getIt);\n'
            'void f() { _getIt.get<IFooContract>(); }',
        'a private GetIt field called directly':
            'final GetIt _getIt = GetIt.I;\n'
            'void f() { _getIt<IFooContract>(); }',
        'this._field.get<T>()':
            'class S {\n  S(this._locator);\n  final GetIt _locator;\n'
            '  void f() { this._locator.get<IFooContract>(); }\n}',
        'an injected GetIt parameter':
            'void wire(GetIt locator) {\n'
            '  final foo = locator.get<IFooContract>();\n}',
        'a nullable GetIt parameter':
            'void wire(GetIt? sl) {\n  sl!.get<IFooContract>();\n}',
        'a local alias of GetIt.instance':
            'void f() {\n  final sl = GetIt.instance;\n'
            '  sl<IFooContract>();\n}',
        'a late alias of getIt':
            'late final loc = getIt;\nvoid f() { loc.getAll<IFooContract>(); }',
        'an untyped lookup through an alias':
            'final GetIt locator = GetIt.I;\n'
            'final IFooContract foo = locator();',
        'a prefixed type argument': 'final foo = getIt<c.IFooContract>();',
        'a lookup behind another object':
            'final foo = ctx.getIt<IFooContract>();',
      }.entries) {
        test('${spelling.key} fails', () async {
          final run = await check(contractFixture(spelling.value));
          expect(run, exitsWith(1));
          expect(run.output, contains('R8 — '));
          expect(
            run.output,
            contains('platform/shell/lib/shell.dart:'),
          );
        });
      }

      test('names that merely look like a locator pass', () async {
        final run = await check(
          contractFixture(
            'final a = getItOrNull<IFooContract>();\n'
            'final b = getItem<IFooContract>();\n'
            'final c = forgetIt<IFooContract>();\n'
            'final GetIt locator = GetIt.I;\n'
            'final d = locator.getItOrNull<IFooContract>();\n'
            'bool e(int sl, int other) => sl < IFooContract.limit;\n'
            'class GetItem { GetIt get registry => GetIt.I; }',
          ),
        );
        expectClean(run, 'R8');
      });

      test('the optional spellings and a lookup in a comment pass', () async {
        final run = await check(
          contractFixture(
            '// final a = getIt<IFooContract>();\n'
            '/* getIt.get<IFooContract>() */\n'
            "const s = 'getIt<IFooContract>()';\n"
            'final b = getItOrNull<IFooContract>();\n'
            'final c = getAllOrEmpty<IFooContract>();\n'
            'final IFooContract? d = getItOrNull();',
          ),
        );
        expectClean(run, 'R8');
      });

      test('a lookup of a contract nobody removes passes', () async {
        final run = await check(
          contractFixture('final foo = getIt.get<SomethingElse>();'),
        );
        expectClean(run, 'R8');
      });
    });

    group('who implements a contract is read from code, not prose', () {
      Map<String, String> theme(String implementers) => {
        'platform/core/pubspec.yaml': pubspec('platform_core'),
        'platform/core/lib/src/contracts/i_theme_storage.dart':
            'abstract class IThemeStorage {}\n',
        'platform/ui/pubspec.yaml': pubspec(
          'platform_ui',
          deps: ['platform_core'],
        ),
        'platform/ui/lib/theme.dart':
            "import 'package:platform_core/platform_core.dart';\n"
            'final s = getIt<IThemeStorage>();\n',
        'modules/settings/pubspec.yaml': pubspec('settings'),
        'modules/settings/lib/src/feature/s.dart': implementers,
      };

      test('a doc comment, a commented-out class and a string are not '
          'implementers', () async {
        final run = await check(
          theme(
            '/// Mirrors ThemeStorageImpl: implements IThemeStorage\n'
            '// class Old implements IThemeStorage {}\n'
            '/* class Older implements IThemeStorage {} */\n'
            "const s = 'works with IThemeStorage';\n"
            '// @LazySingleton(as: IThemeStorage)\n',
          ),
        );
        expectClean(run, 'R8');
      });

      test('a real implementer makes the contract removable', () async {
        final run = await check(
          theme('class T implements IThemeStorage {}\n'),
        );
        expectViolation(
          run,
          'R8',
          'platform/ui/lib/theme.dart:2',
        );
      });

      test('an import-prefixed implements counts like the plain one', () async {
        final run = await check(
          theme(
            "import 'package:platform_core/platform_core.dart' as c;\n"
            'class T implements c.IThemeStorage {}\n',
          ),
        );
        expectViolation(
          run,
          'R8',
          'platform/ui/lib/theme.dart:2',
        );
      });

      test('a prefixed as: binding and a generic supertype count', () async {
        final run = await check(
          theme(
            '@LazySingleton(as: c.IThemeStorage)\nclass T {}\n',
          ),
        );
        expectViolation(
          run,
          'R8',
          'platform/ui/lib/theme.dart:2',
        );
        final generic = await check(
          theme('class T implements IOther<int>, IThemeStorage {}\n'),
        );
        expectViolation(
          generic,
          'R8',
          'platform/ui/lib/theme.dart:2',
        );
      });
    });

    group('a non-module injectable that requires a module-owned contract', () {
      Map<String, String> injected(String cls) => {
        ...contractFixture('final foo = getItOrNull<IFooContract>();'),
        'platform/shell/pubspec.yaml': pubspec(
          'platform_shell',
          deps: ['platform_core', 'injectable'],
        ),
        'platform/shell/lib/needy.dart':
            "import 'package:platform_core/platform_core.dart';\n"
            "import 'package:injectable/injectable.dart';\n"
            '$cls\n',
      };

      test('a required field-formal parameter fails', () async {
        final run = await check(
          injected(
            '@lazySingleton\n'
            'class Needy {\n'
            '  Needy(this._foo);\n'
            '  final IFooContract _foo;\n'
            '}',
          ),
        );
        expectViolation(
          run,
          'R8',
          'platform/shell/lib/needy.dart:5',
        );
        expect(run.output, contains('required constructor parameter'));
      });

      test('a required typed parameter on an @injectable fails', () async {
        final run = await check(
          injected(
            '@injectable\n'
            'class Needy {\n'
            '  Needy(IFooContract foo, {required int other});\n'
            '}',
          ),
        );
        expect(run, exitsWith(1));
        expect(run.output, contains('R8 — '));
      });

      test('a nullable, a factoryParam and a plain class pass', () async {
        final run = await check(
          injected(
            '@injectable\n'
            'class A {\n'
            '  A(this._foo);\n'
            '  final IFooContract? _foo;\n'
            '}\n'
            '@injectable\n'
            'class B {\n'
            '  B(@factoryParam IFooContract? foo);\n'
            '}\n'
            '@injectable\n'
            'class C {\n'
            '  C(@factoryParam IFooContract foo);\n'
            '}\n'
            'class D {\n'
            '  D(IFooContract foo);\n'
            '}\n'
            '@injectable\n'
            'class E {\n'
            '  E(String name) : _gate = IFooContract.of(name);\n'
            '  final Object _gate;\n'
            '}',
          ),
        );
        expectClean(run, 'R8');
      });

      test('the owning module may inject its own contract', () async {
        final run = await check({
          ...contractFixture('final foo = getItOrNull<IFooContract>();'),
          'modules/foo/lib/src/feature/needy.dart':
              "import 'package:platform_core/platform_core.dart';\n"
              'class Needy {\n'
              '  Needy(this._foo);\n'
              '  final IFooContract _foo;\n'
              '}\n',
        });
        expectClean(run, 'R8');
      });
    });
  });

  group('R12 no PowerShell scripts', () {
    test('.sh, .bat and Dart scripts pass', () async {
      final run = await check({
        'platform/infra/foo/pubspec.yaml': pubspec('core_foo'),
        'tools/x/run.sh': 'echo ok\n',
        'tools/x/run.bat': '@echo ok\n',
        'tools/x/run.dart': 'void main() {}\n',
      });
      expectClean(run, 'R12');
    });

    test('a .ps1 anywhere fails', () async {
      final run = await check({
        'platform/infra/foo/pubspec.yaml': pubspec('core_foo'),
        'tools/x/Setup.PS1': 'Write-Host ok\n',
      });
      expectViolation(run, 'R12', 'tools/x/Setup.PS1');
    });

    test('a .ps1 git ignores is skipped, an untracked one is not', () async {
      final ws = TempWorkspace.create({
        'pubspec.yaml': 'name: ws\n',
        'platform/infra/foo/pubspec.yaml': pubspec('core_foo'),
        '.gitignore': 'local/\n',
        'local/mine.ps1': 'Write-Host ok\n',
        'tools/shared.ps1': 'Write-Host ok\n',
      });
      final init = await Process.run('git', [
        'init',
        '-q',
      ], workingDirectory: ws.root);
      expect(init.exitCode, 0, reason: '${init.stderr}');
      final run = await tool.run(const [], workingDirectory: ws.root);
      // Untracked but not ignored: about to be committed, so reported.
      expectViolation(run, 'R12', 'tools/shared.ps1');
      expect(run.output, isNot(contains('local/mine.ps1')));
    });
  });

  group('R13 no analyzer suppressions', () {
    test(
      'the words in a string, a doc comment or generated code pass',
      () async {
        final run = await check({
          'platform/infra/foo/pubspec.yaml': pubspec('core_foo'),
          'platform/infra/foo/lib/foo.dart':
              '/// Never write `// ignore: x`.\n'
              '/// Mentioning ignore_for_file: or ignore: mid-sentence is fine.\n'
              '// why // ignore: x is prose, not a suppression\n'
              '/* ignore: unused_import */\n'
              '// IGNORE: unused_import\n'
              '/// ignore_for_file: not honoured in a doc comment\n'
              "const tip = '// ignore: not a comment';\n"
              "const t2 = '''\n// ignore_for_file: template text\n''';\n",
          'platform/infra/foo/lib/foo.g.dart':
              '// GENERATED CODE - DO NOT MODIFY BY HAND\n'
              '// ignore_for_file: type=lint\n',
          'platform/infra/foo/lib/src/gen/assets.dart':
              '// GENERATED CODE - DO NOT MODIFY BY HAND\n'
              '// ignore_for_file: type=lint\n',
        });
        expectClean(run, 'R13');
      },
    );

    test('ignore and ignore_for_file comments fail, in tools/ too', () async {
      final run = await check({
        'platform/infra/foo/pubspec.yaml': pubspec('core_foo'),
        'platform/infra/foo/test/foo_test.dart':
            '// ignore_for_file: avoid_print\nvoid main() {}\n',
        'tools/x/run.dart':
            'void main() {\n'
            "  final s = '\${1}'; // ignore: unused_local_variable\n"
            '}\n',
      });
      expectViolation(run, 'R13', 'platform/infra/foo/test/foo_test.dart:1');
      expect(run.output, contains('tools/x/run.dart:2'));
    });

    test(
      'the analyzer honours /// ignore: and //// ignore: too, so they fail',
      () async {
        final run = await check({
          'platform/infra/foo/pubspec.yaml': pubspec('core_foo'),
          'platform/infra/foo/lib/a.dart':
              '/// ignore: unused_import\nimport \'dart:async\';\n',
          'platform/infra/foo/lib/b.dart':
              '//// ignore: unused_import\nimport \'dart:async\';\n',
          'platform/infra/foo/lib/c.dart':
              '//ignore: unused_import\nimport \'dart:async\';\n',
          'platform/infra/foo/lib/d.dart':
              'import \'dart:async\'; // ignore: unused_import\n',
          'platform/infra/foo/lib/e.dart': '// ignore_for_file: type=lint\n',
        });
        expectViolation(run, 'R13', 'platform/infra/foo/lib/a.dart:1');
        for (final f in ['b', 'c', 'd', 'e']) {
          expect(run.output, contains('platform/infra/foo/lib/$f.dart:1'));
        }
      },
    );

    test(
      'a generated file under gen/ without a header is not exempt',
      () async {
        final run = await check({
          'platform/infra/foo/pubspec.yaml': pubspec('core_foo'),
          'platform/infra/foo/lib/src/gen/hand.dart':
              '// ignore_for_file: type=lint\n',
        });
        expectViolation(
          run,
          'R13',
          'platform/infra/foo/lib/src/gen/hand.dart:1',
        );
      },
    );

    test('the root analysis_options.yaml passes', () async {
      final run = await check({
        'analysis_options.yaml':
            'include: package:flutter_lints/flutter.yaml\n',
        'platform/infra/foo/pubspec.yaml': pubspec('core_foo'),
      });
      expectClean(run, 'R13');
    });

    test('a package-local analysis_options.yaml fails', () async {
      final run = await check({
        'analysis_options.yaml':
            'include: package:flutter_lints/flutter.yaml\n',
        'platform/infra/foo/pubspec.yaml': pubspec('core_foo'),
        'platform/infra/foo/analysis_options.yaml':
            'linter:\n  rules:\n    avoid_print: false\n',
        'apps/demo/analysis_options.yaml':
            'include: ../../analysis_options.yaml\n',
      });
      expectViolation(run, 'R13', 'platform/infra/foo/analysis_options.yaml');
      expect(run.output, contains('apps/demo/analysis_options.yaml'));
      expect(run.output, contains('package-local analysis_options.yaml'));
    });
  });

  group('R14 data_sources/, never datasources/', () {
    test('data_sources/ passes', () async {
      final run = await check({
        'modules/a/pubspec.yaml': pubspec('a'),
        'modules/a/lib/src/data/src/data_sources/remote/a_remote.dart': '',
      });
      expectClean(run, 'R14');
    });

    test('a datasources/ folder fails, empty or not', () async {
      final ws = TempWorkspace.create({
        'pubspec.yaml': 'name: ws\n',
        'modules/a/pubspec.yaml': pubspec('a'),
        'modules/a/lib/src/data/src/datasources/a_remote.dart': '',
      });
      ws.mkdir('platform/infra/foo/lib/dataSources');
      final run = await tool.run(const [], workingDirectory: ws.root);
      expectViolation(run, 'R14', 'modules/a/lib/src/data/src/datasources');
      expect(run.output, contains('platform/infra/foo/lib/dataSources'));
    });

    test('a datasources/ folder under apps/ fails', () async {
      final run = await check({
        'apps/demo/app_manifest.yaml': 'app:\n  id: demo\n',
        'apps/demo/pubspec.yaml': pubspec('demo_app'),
        'apps/demo/lib/datasources/x.dart': '',
      });
      expectViolation(run, 'R14', 'apps/demo/lib/datasources');
    });
  });

  group('R21 translations agree', () {
    String arb(List<String> keys, {String locale = 'en'}) =>
        '{\n  "@@locale": "$locale",\n'
        '${[for (final k in keys) '  "$k": "text",\n  "@$k": {"description": "d"}'].join(',\n')}\n}\n';

    Map<String, String> package({
      required String en,
      String? vi,
      Map<String, String> more = const {},
    }) => {
      'platform/ui/foo/pubspec.yaml': pubspec('core_foo'),
      'platform/ui/foo/assets/language/en.arb': en,
      'platform/ui/foo/assets/language/vi.arb': ?vi,
      for (final entry in more.entries)
        'platform/ui/foo/assets/language/${entry.key}.arb': entry.value,
    };

    test('the same lowerCamelCase keys in en and vi pass', () async {
      final run = await check(
        package(
          en: arb(['title', 'signInButton', 'v2Label']),
          vi: arb(['title', 'signInButton', 'v2Label'], locale: 'vi'),
        ),
      );
      expectClean(run, 'R21');
    });

    test('key order and @metadata do not matter', () async {
      final run = await check(
        package(
          en: arb(['b', 'a']),
          vi: '{"a": "x", "b": "y", "@a": {}}',
        ),
      );
      expectClean(run, 'R21');
    });

    test('a package without an assets/language folder is not asked', () async {
      final run = await check({
        'platform/ui/foo/pubspec.yaml': pubspec('core_foo'),
      });
      expectClean(run, 'R21');
    });

    test(
      'a key missing from vi.arb fails, naming the key and the file',
      () async {
        final run = await check(
          package(
            en: arb(['title', 'subtitle']),
            vi: arb(['title'], locale: 'vi'),
          ),
        );
        expectViolation(run, 'R21', 'platform/ui/foo/assets/language/vi.arb');
        expect(
          run.output,
          contains('missing 1 key(s) that en.arb has: subtitle'),
        );
      },
    );

    test('a key only vi.arb has fails too', () async {
      final run = await check(
        package(
          en: arb(['title']),
          vi: arb(['title', 'orphan'], locale: 'vi'),
        ),
      );
      expectViolation(run, 'R21', 'platform/ui/foo/assets/language/vi.arb');
      expect(run.output, contains('1 key(s) en.arb does not have: orphan'));
    });

    test('a third locale is compared with en.arb as well', () async {
      final run = await check(
        package(
          en: arb(['title']),
          vi: arb(['title'], locale: 'vi'),
          more: {'ja': arb([], locale: 'ja')},
        ),
      );
      expectViolation(run, 'R21', 'platform/ui/foo/assets/language/ja.arb');
    });

    for (final (label, key) in [
      ('snake_case', 'sign_in'),
      ('UpperCamelCase', 'SignIn'),
      ('a leading digit', '1st'),
      ('kebab-case', 'sign-in'),
    ]) {
      test('$label key `$key` fails (RULE-35)', () async {
        final run = await check(
          package(
            en: arb([key]),
            vi: arb([key], locale: 'vi'),
          ),
        );
        expectViolation(run, 'R21', 'platform/ui/foo/assets/language/en.arb');
        expect(run.output, contains('key `$key` is not lowerCamelCase'));
      });
    }

    test('vi.arb without en.arb fails: the template is missing', () async {
      final run = await check({
        'platform/ui/foo/pubspec.yaml': pubspec('core_foo'),
        'platform/ui/foo/assets/language/vi.arb': arb(['title'], locale: 'vi'),
      });
      expectViolation(run, 'R21', 'platform/ui/foo/assets/language/en.arb');
      expect(run.output, contains('but no en.arb'));
    });

    test('a file that is not a JSON object fails', () async {
      final run = await check(
        package(en: arb(['title']), vi: '{"title": '),
      );
      expectViolation(run, 'R21', 'platform/ui/foo/assets/language/vi.arb');
      expect(run.output, contains('not a valid ARB file'));
    });
  });

  group('R15 the I prefix is reserved for interfaces', () {
    test('abstract, interface and sealed I-types pass', () async {
      final run = await check({
        'platform/infra/foo/pubspec.yaml': pubspec('core_foo'),
        'platform/infra/foo/lib/foo.dart':
            'abstract class IFoo {}\n'
            'abstract interface class IBar {}\n'
            'interface class IBaz {}\n'
            'sealed class IQux {}\n'
            'abstract mixin class IMix {}\n'
            'mixin IPlainMixin {}\n'
            'class Icon {}\n'
            'class FooImpl implements IFoo {}\n'
            '// class INotCode {}\n'
            "const template = 'class ITemplate {}';\n",
        // Outside modules/, platform/ and apps/*/lib: not checked.
        'tools/x/fake.dart': 'class IToolFake {}\n',
        'apps/demo/test/fake.dart': 'class ITestFake {}\n',
      });
      expectClean(run, 'R15');
    });

    test('a concrete I-named class fails, modifiers or not', () async {
      final run = await check({
        'platform/infra/foo/pubspec.yaml': pubspec('core_foo'),
        'modules/a/pubspec.yaml': pubspec('a'),
        'modules/a/lib/src/feature/a.dart':
            '@immutable\n'
            'class IAuthProvider {}\n'
            'final class IFinal {}\n',
        'apps/demo/lib/main.dart': '@immutable class IAppThing {}\n',
      });
      expectViolation(run, 'R15', 'modules/a/lib/src/feature/a.dart:2');
      expect(run.output, contains('modules/a/lib/src/feature/a.dart:3'));
      expect(run.output, contains('apps/demo/lib/main.dart:1'));
      expect(run.output, contains('`AuthProviderImpl`'));
    });
  });

  group('R17 platform forks are an app decision', () {
    const resolver =
        'platform/core/lib/src/common/config/platform_resolver.dart';

    Map<String, String> forkFixture(Map<String, String> files) => {
      'platform/core/pubspec.yaml': pubspec('platform_core'),
      'modules/a/pubspec.yaml': pubspec('a'),
      'apps/demo/pubspec.yaml': pubspec('demo_app'),
      ...files,
    };

    test('the resolver may fork, and a fork named in a comment or string is '
        'not one', () async {
      final run = await check(
        forkFixture({
          resolver:
              "import 'package:flutter/foundation.dart';\n"
              'final web = kIsWeb;\n'
              'final target = defaultTargetPlatform;\n',
          'modules/a/lib/src/feature/a.dart':
              '/// Not `kIsWeb`, not Platform.isIOS.\n'
              "const s = 'Platform.isAndroid';\n",
        }),
      );
      expectClean(run, 'R17');
    });

    test('a fork in a test, or outside lib/, is not read', () async {
      final run = await check(
        forkFixture({
          'modules/a/test/a_test.dart': 'final w = kIsWeb;\n',
          'modules/a/tool/x.dart': 'final w = kIsWeb;\n',
        }),
      );
      expectClean(run, 'R17');
    });

    for (final fork in [
      'Platform.isAndroid',
      'Platform.isIOS',
      'Platform.operatingSystem',
      'kIsWeb',
      'defaultTargetPlatform',
      'TargetPlatform.iOS',
    ]) {
      test('$fork in a feature fails, naming the file and the line', () async {
        final run = await check(
          forkFixture({
            'modules/a/lib/src/feature/a.dart':
                "import 'dart:io';\nfinal here = $fork;\n",
          }),
        );
        expectViolation(run, 'R17', 'modules/a/lib/src/feature/a.dart:2');
        expect(run.output, contains('`${fork.replaceAll(' ', '')}`'));
        expect(run.output, contains('PlatformFacts'));
      });
    }

    test('an app fork fails too', () async {
      final run = await check(
        forkFixture({'apps/demo/lib/main.dart': 'final w = kIsWeb;\n'}),
      );
      expectViolation(run, 'R17', 'apps/demo/lib/main.dart:1');
    });

    test('an allow-listed file that no longer forks fails', () async {
      final run = await check(
        forkFixture({resolver: 'AppPlatform resolveAppPlatform() => web;\n'}),
      );
      expectViolation(run, 'R17', resolver);
      expect(run.output, contains('no longer forks'));
    });

    test('an allow-listed file that is gone fails in the tree that owns '
        'the list, and is not asked for elsewhere', () async {
      // A fixture has none of the shipped files and is not asked for them.
      expectClean(await check(forkFixture({})), 'R17');

      // The tree that carries the list is: every entry must exist.
      final run = await check(
        forkFixture({
          'tools/arch_check/platform_forks.dart': '// the list lives here\n',
        }),
      );
      expectViolation(run, 'R17', resolver);
      expect(run.output, contains('does not exist'));
    });

    test('every shipped allow-list entry says why', () {
      expect(kPlatformForkAllowList, isNotEmpty);
      expect(allowListProblems(kPlatformForkAllowList), isEmpty);
    });

    test('an allow-list entry without a reason is itself a failure', () {
      expect(
        allowListProblems({'platform/a/lib/a.dart': '', 'b.dart': '  '}),
        hasLength(2),
      );
      expect(
        allowListProblems({'platform/a/lib/a.dart': 'TODO'}),
        hasLength(1),
      );
      expect(
        allowListProblems({
          'platform/a/lib/a.dart': 'dart:io Platform throws on the web',
        }),
        isEmpty,
      );
    });
    test(
      'a configurable import is a fork: outside the list it fails',
      () async {
        final run = await check(
          forkFixture({
            'platform/ui/pubspec.yaml': pubspec('platform_ui'),
            'platform/ui/lib/a.dart':
                "import 'n.dart' if (dart.library.io) 'w.dart';\n",
            'platform/ui/lib/n.dart': 'int n = 1;\n',
            'platform/ui/lib/w.dart': 'int n = 2;\n',
          }),
        );
        expectViolation(run, 'R17', 'platform/ui/lib/a.dart:1');
        expect(run.output, contains('`if(dart.library.io`'));
      },
    );

    test('a configurable import in an allow-listed file is clean', () async {
      const factory =
          'platform/infra/lib/src/database/database_connection_factory.dart';
      final run = await check(
        forkFixture({
          'platform/infra/pubspec.yaml': pubspec('platform_infra'),
          factory:
              "import 'connection/native_connection.dart'\n"
              "    if (dart.library.js_interop) 'connection/web_connection.dart';\n",
          'platform/infra/lib/src/database/connection/native_connection.dart':
              'int n = 1;\n',
          'platform/infra/lib/src/database/connection/web_connection.dart':
              'int n = 2;\n',
        }),
      );
      expect(
        run.output,
        isNot(contains('$factory:')),
        reason: 'the allow-listed configurable import is not reported',
      );
      expect(run.output, isNot(contains('$factory: allow-listed')));
    });
  });

  group('R22 native-only libraries stay behind a configurable import', () {
    const factory =
        'platform/infra/lib/src/database/database_connection_factory.dart';
    const native =
        'platform/infra/lib/src/database/connection/native_connection.dart';

    Map<String, String> database({String nativeBody = ''}) => {
      'platform/infra/pubspec.yaml': pubspec(
        'platform_infra',
        deps: _nativeDeps,
      ),
      factory:
          "import 'connection/native_connection.dart'\n"
          "    if (dart.library.js_interop) 'connection/web_connection.dart';\n",
      native:
          "import 'dart:io';\n"
          "import 'package:drift/native.dart';\n"
          "import 'package:path_provider/path_provider.dart';\n"
          "import 'package:sqlite3/sqlite3.dart';\n"
          'final t = defaultTargetPlatform;\n'
          '$nativeBody',
      'platform/infra/lib/src/database/connection/web_connection.dart':
          "import 'package:drift/wasm.dart';\n",
    };

    test('an ordinary lib/ file of a web-linkable package fails, naming the '
        'file, the line and the way out', () async {
      final run = await check({
        'modules/x/pubspec.yaml': pubspec('x', deps: _nativeDeps),
        'modules/x/lib/src/data/a.dart':
            "import 'package:drift/drift.dart';\n"
            "import 'package:drift/native.dart';\n",
      });
      expectViolation(run, 'R22', 'modules/x/lib/src/data/a.dart:2');
      expect(run.output, contains('imports package:drift/native.dart'));
      expect(run.output, contains('kPlatformForkAllowList'));
    });

    for (final lib in kNativeOnlyLibraries.keys) {
      test('$lib is one of them', () async {
        final run = await check({
          'platform/ui/pubspec.yaml': pubspec('platform_ui', deps: _nativeDeps),
          'platform/ui/lib/a.dart': "import '$lib';\n",
        });
        expectViolation(run, 'R22', 'platform/ui/lib/a.dart:1');
      });
    }

    test('an export counts as well as an import', () async {
      final run = await check({
        'platform/ui/pubspec.yaml': pubspec('platform_ui', deps: _nativeDeps),
        'platform/ui/lib/a.dart': "export 'package:sqlite3/sqlite3.dart';\n",
      });
      expectViolation(run, 'R22', 'platform/ui/lib/a.dart:1');
    });

    test('the default target of an allow-listed configurable import is '
        'clean', () async {
      final run = await check(database());
      expectClean(run, 'R22');
    });

    test('the same file, when no allow-listed file imports it that way, '
        'fails', () async {
      final files = database()
        ..[factory] = "import 'connection/native_connection.dart';\n";
      final run = await check(files);
      expectViolation(run, 'R22', '$native:2');
    });

    test('a configurable import outside the allow-list does not make its '
        'target clean', () async {
      final run = await check({
        'platform/ui/pubspec.yaml': pubspec('platform_ui', deps: _nativeDeps),
        'platform/ui/lib/a.dart':
            "import 'n.dart' if (dart.library.js_interop) 'w.dart';\n",
        'platform/ui/lib/n.dart': "import 'dart:ffi';\n",
        'platform/ui/lib/w.dart': 'int w = 1;\n',
      });
      expectViolation(run, 'R22', 'platform/ui/lib/n.dart:1');
    });

    test(
      "a configuration's URI that no web build loads is not judged",
      () async {
        final run = await check({
          'platform/ui/pubspec.yaml': pubspec('platform_ui', deps: _nativeDeps),
          'platform/ui/lib/a.dart': "import 'stub.dart' if (dart.library.io) 'package:path_provider/path_provider.dart';\n",
          'platform/ui/lib/stub.dart': 'int s = 1;\n',
        });
        // The configurable import itself is R17's business, not R22's.
        expect(run.output, isNot(contains('R22 — ')));
        expect(run.output, contains('R17 — '));
      },
    );

    test("a configuration's URI that the web loads is judged, even in an "
        'allow-listed file', () async {
      final files = database()
        ..[factory] =
            "import 'connection/web_connection.dart'\n"
            "    if (dart.library.js_interop) 'package:drift/native.dart';\n";
      final run = await check(files);
      expectViolation(run, 'R22', '$factory:1');
      expect(run.output, contains('imports package:drift/native.dart'));
    });

    group('the native side is read from the condition, not the position', () {
      const probe = 'platform/infra/lib/src/database/ffi_probe.dart';
      const stub = 'platform/infra/lib/src/database/ffi_probe_stub.dart';

      Map<String, String> withProbe(String directive, {required String ffi}) =>
          database()
            ..[factory] =
                "import 'connection/native_connection.dart'\n"
                "    if (dart.library.js_interop) 'connection/web_connection.dart';\n"
                '$directive\n'
            ..[ffi] = "import 'dart:ffi';\n"
            ..[ffi == probe ? stub : probe] = 'int s = 1;\n';

      test('`if (dart.library.io)`: the default target is what the web '
          'compiles, so dart:ffi there fails', () async {
        final run = await check(
          withProbe(
            "import 'ffi_probe.dart' if (dart.library.io) 'ffi_probe_stub.dart' as probe;",
            ffi: probe,
          ),
        );
        expectViolation(run, 'R22', '$probe:1');
      });

      test('`if (dart.library.io)`: the conditional target is the native '
          'side, so dart:ffi there is clean', () async {
        final run = await check(
          withProbe(
            "import 'ffi_probe_stub.dart' if (dart.library.io) 'ffi_probe.dart' as probe;",
            ffi: probe,
          ),
        );
        expectClean(run, 'R22');
      });

      test('a condition not known to fail on the web (`dart.library.ui`) '
          'leaves its target judged', () async {
        final run = await check(
          withProbe(
            "import 'ffi_probe_stub.dart' if (dart.library.ui) 'ffi_probe.dart' as probe;",
            ffi: probe,
          ),
        );
        expectViolation(run, 'R22', '$probe:1');
      });
    });

    test('webMayLoad follows the first configuration that holds', () {
      List<bool> loads(String directive) =>
          webMayLoad(DartSource.scan(directive).directives.single);

      expect(loads("import 'a.dart';"), [true]);
      expect(
        loads("import 'n.dart' if (dart.library.js_interop) 'w.dart';"),
        [false, true],
      );
      expect(
        loads("import 'w.dart' if (dart.library.io) 'n.dart';"),
        [true, false],
      );
      expect(
        loads(
          "import 'd.dart' if (dart.library.ffi) 'f.dart' "
          "if (dart.library.html) 'h.dart' if (dart.library.io) 'i.dart';",
        ),
        [false, false, true, false],
      );
      // Not known on the web: its target may load, and the rest stay
      // reachable.
      expect(
        loads("import 'd.dart' if (dart.library.ui) 'u.dart';"),
        [true, true],
      );
      expect(
        loads("import 'd.dart' if (dart.library.io == 'true') 'i.dart';"),
        [true, true],
      );
    });

    test('a package whose platforms: leave out web is clean', () async {
      for (final platforms in [
        'platforms:\n  android:\n  ios:\n',
        'platforms: [android, ios, linux]\n',
      ]) {
        final run = await check({
          'modules/x/pubspec.yaml':
              '${pubspec('x', deps: _nativeDeps)}$platforms',
          'modules/x/lib/src/data/a.dart':
              "import 'package:drift/native.dart';\n",
        });
        expectClean(run, 'R22');
      }
    });

    test('a package whose platforms: list web is held to it', () async {
      final run = await check({
        'modules/x/pubspec.yaml':
            '${pubspec('x', deps: _nativeDeps)}platforms:\n  android:\n  web:\n',
        'modules/x/lib/src/data/a.dart':
            "import 'package:drift/native.dart';\n",
      });
      expectViolation(run, 'R22', 'modules/x/lib/src/data/a.dart:1');
    });

    test('a test file, or a file outside lib/, is not read', () async {
      final run = await check({
        'modules/x/pubspec.yaml': pubspec('x', deps: _nativeDeps),
        'modules/x/test/a_test.dart': "import 'package:drift/native.dart';\n",
        'modules/x/tool/x.dart': "import 'dart:ffi';\n",
        'platform/infra/database/pubspec.yaml': pubspec(
          'core_database',
          deps: _nativeDeps,
        ),
        'platform/infra/database/web/drift_worker.dart':
            "import 'package:sqlite3/sqlite3.dart';\n",
      });
      expectClean(run, 'R22');
    });

    test('an app is not judged: its platforms are its manifest\'s', () async {
      final run = await check({
        'apps/demo/pubspec.yaml': pubspec('demo_app', deps: _nativeDeps),
        'apps/demo/lib/main.dart':
            "import 'package:path_provider/path_provider.dart';\n",
      });
      expectClean(run, 'R22');
    });
  });

  group('R18 Bloc event handlers are async', () {
    Map<String, String> bloc(String body) => {
      'modules/foo/pubspec.yaml': pubspec(
        'foo',
        deps: ['bloc_state_management'],
      ),
      'modules/foo/lib/src/feature/foo_bloc.dart':
          "import 'package:bloc_state_management/bloc_state_management.dart';\n"
          'class FooBloc extends BaseBloc<Object, int> {\n'
          '$body\n'
          '}\n',
    };

    test('async tear-offs and async closures pass', () async {
      final run = await check(
        bloc(
          '  FooBloc() : super(0) {\n'
          '    on<A>(_onA);\n'
          '    on<B>(this._onB, transformer: sequential());\n'
          '    on<C>((event, emit) async {\n'
          '      emit(1);\n'
          '    });\n'
          '    on<D>((event, emit) async => emit(2));\n'
          '    on<List<int>>(\n'
          '      (event, emit) async {},\n'
          '    );\n'
          '    on<E>(_inherited);\n'
          '  }\n'
          '  Future<void> _onA(A event, Emitter<int> emit) async {}\n'
          '  @override\n'
          '  Future<void> _onB(B event, Emitter<int> emit) async {\n'
          '    emit(3);\n'
          '  }\n',
        ),
      );
      expectClean(run, 'R18');
    });

    test('a sync block closure fails', () async {
      final run = await check(
        bloc(
          '  FooBloc() : super(0) {\n'
          '    on<A>((event, emit) {\n'
          '      _load(emit);\n'
          '    });\n'
          '  }\n',
        ),
      );
      expectViolation(
        run,
        'R18',
        'modules/foo/lib/src/feature/foo_bloc.dart:4',
      );
      expect(run.output, contains('not `async`'));
    });

    test('a sync arrow closure fails', () async {
      final run = await check(
        bloc(
          '  FooBloc() : super(0) {\n'
          '    on<A>((event, emit) => _load(emit));\n'
          '  }\n',
        ),
      );
      expectViolation(
        run,
        'R18',
        'modules/foo/lib/src/feature/foo_bloc.dart:4',
      );
    });

    test('a tear-off of a method that is not async fails', () async {
      final run = await check(
        bloc(
          '  FooBloc() : super(0) {\n'
          '    on<A>(_onA);\n'
          '  }\n'
          '  Future<void> _onA(A event, Emitter<int> emit) => _load(emit);\n',
        ),
      );
      expectViolation(
        run,
        'R18',
        'modules/foo/lib/src/feature/foo_bloc.dart:4',
      );
      expect(run.output, contains('`_onA` is not declared `async`'));
    });

    test('a tear-off of a void method fails', () async {
      final run = await check(
        bloc(
          '  FooBloc() : super(0) {\n'
          '    on<A>(_onA);\n'
          '  }\n'
          '  void _onA(A event, Emitter<int> emit) {}\n',
        ),
      );
      expect(run, exitsWith(1));
      expect(run.output, contains('R18 — '));
    });

    test('an async method that does not return Future<void> fails', () async {
      final run = await check(
        bloc(
          '  FooBloc() : super(0) {\n'
          '    on<A>(_onA);\n'
          '  }\n'
          '  Future<int> _onA(A event, Emitter<int> emit) async => 1;\n',
        ),
      );
      expect(run, exitsWith(1));
      expect(run.output, contains('not `Future<void>`'));
    });

    test('the module generator\'s bloc template is compliant', () async {
      final template = File(
        '$repoRoot/tools/module_generator/templates/feature/bloc/'
        'bloc.dart.mustache',
      ).readAsStringSync();
      final rendered = template
          .replaceAll('{{pascalNameInput}}', 'Notes')
          .replaceAll('{{snakeNameInput}}', 'notes');
      final run = await check({
        'modules/notes/pubspec.yaml': pubspec(
          'notes',
          deps: [
            'bloc_state_management',
            'domain_core',
            'freezed_annotation',
            'injectable',
          ],
        ),
        'modules/notes/lib/src/feature/notes_bloc.dart': rendered,
      });
      expectClean(run, 'R18');
      // The same template with its handler stripped of `async` is caught: the
      // check is reading the template's real handler, not passing vacuously.
      final broken = await check({
        'modules/notes/pubspec.yaml': pubspec(
          'notes',
          deps: [
            'bloc_state_management',
            'domain_core',
            'freezed_annotation',
            'injectable',
          ],
        ),
        'modules/notes/lib/src/feature/notes_bloc.dart': rendered.replaceFirst(
          ') async => emitResult(',
          ') => emitResult(',
        ),
      });
      expectViolation(
        broken,
        'R18',
        'modules/notes/lib/src/feature/notes_bloc.dart:21',
      );
    });

    test('an on<> in a comment or another object is not a handler', () async {
      final run = await check(
        bloc(
          '  // on<A>((event, emit) {});\n'
          '  void other(Stream<int> s) => s.on<int>((e) {});\n'
          '  T pick<T>(Object o) => o.extension<T>();\n',
        ),
      );
      expectClean(run, 'R18');
    });
  });

  group('R19 runtime diagnostics go through DynamicLogger', () {
    test('DynamicLogger, a doc-comment example and a string pass', () async {
      final run = await check({
        'platform/infra/foo/pubspec.yaml': pubspec('core_foo'),
        'platform/infra/foo/lib/foo.dart':
            '/// Example: `print(x)`.\n'
            "const hint = 'call print(x) to see it';\n"
            'void log(Object m) => DynamicLogger.log(m);\n'
            'void debugPrintThrottled(String m) {}\n'
            'class Sink { void print(Object o) {} }\n',
      });
      expectClean(run, 'R19');
    });

    for (final call in const [
      'debugPrint("x");',
      'debugPrintStack(stackTrace: s);',
      'print("x");',
    ]) {
      test('$call in a platform lib fails', () async {
        final run = await check({
          'platform/infra/foo/pubspec.yaml': pubspec('core_foo'),
          'platform/infra/foo/lib/foo.dart': 'void f(s) {\n  $call\n}\n',
        });
        expectViolation(run, 'R19', 'platform/infra/foo/lib/foo.dart:2');
      });
    }

    test('print in a module lib fails; in test/ it passes', () async {
      final run = await check({
        'modules/foo/pubspec.yaml': pubspec('foo'),
        'modules/foo/lib/src/feature/foo.dart': 'void f() => print(1);\n',
        'modules/foo/test/foo_test.dart': 'void main() => print(1);\n',
      });
      expectViolation(run, 'R19', 'modules/foo/lib/src/feature/foo.dart:1');
      expect(run.output, isNot(contains('foo_test.dart')));
    });

    test('a tool under tools/ may print', () async {
      final run = await check({
        'tools/pubspec.yaml': pubspec('tools'),
        'tools/lib/t.dart': 'void f() => print(1);\n',
      });
      expectClean(run, 'R19');
    });
  });

  group('R20 no raw numeric literals for layout and paint', () {
    Future<ToolRun> widget(String body, {String file = 'widgets/box.dart'}) {
      return check({
        'platform/ui/foo/pubspec.yaml': pubspec('core_foo'),
        'platform/ui/foo/lib/$file': 'final w = $body;\n',
      });
    }

    test('context-scaled values, tokens and zero pass', () async {
      final run = await check({
        'platform/ui/foo/pubspec.yaml': pubspec('core_foo'),
        'platform/ui/foo/lib/box.dart':
            'final a = SizedBox(width: context.w(8), height: AppSpacing.md);\n'
            'final b = EdgeInsets.symmetric(horizontal: context.w(16));\n'
            'final c = const EdgeInsets.all(0);\n'
            'final d = BorderRadius.circular(context.r(8));\n'
            'final e = TextStyle(fontSize: context.sp(14));\n'
            'final f = Offset(0, context.h(4));\n'
            'final g = SizedBox(child: x, width: double.infinity);\n'
            'final h = Radius.circular(AppRadius.md);\n'
            'final i = SizedBox.shrink();\n'
            "final j = 'SizedBox(width: 8)';\n"
            '// final k = EdgeInsets.all(8);\n',
      });
      expectClean(run, 'R20');
    });

    for (final bad in const {
      'SizedBox(width: 8)': 'SizedBox(width: 8)',
      'SizedBox(child: c, height: 12.5)': 'SizedBox(child: c, height: 12.5)',
      'SizedBox.square(dimension: 24)': 'SizedBox.square(dimension: 24)',
      'EdgeInsets.all(16)': 'EdgeInsets.all(16)',
      'EdgeInsets.symmetric(horizontal: 4)':
          'EdgeInsets.symmetric(horizontal: 4)',
      'EdgeInsets.only(left: context.w(1), top: 8)':
          'EdgeInsets.only(left: context.w(1), top: 8)',
      'EdgeInsets.fromLTRB(1, 2, 3, 4)': 'EdgeInsets.fromLTRB(1, 2, 3, 4)',
      'EdgeInsetsDirectional.only(start: 8)':
          'EdgeInsetsDirectional.only(start: 8)',
      'TextStyle(fontSize: 14)': 'TextStyle(fontSize: 14)',
      'BorderRadius.circular(8)': 'BorderRadius.circular(8)',
      'Radius.circular(8)': 'Radius.circular(8)',
      'BoxShadow(blurRadius: 4)': 'BoxShadow(blurRadius: 4)',
      'CircularProgressIndicator(strokeWidth: 2)':
          'CircularProgressIndicator(strokeWidth: 2)',
      'Offset(4, 0)': 'Offset(4, 0)',
    }.entries) {
      test('${bad.key} fails', () async {
        final run = await widget(bad.value);
        expectViolation(run, 'R20', 'platform/ui/foo/lib/widgets/box.dart:1');
      });
    }

    test('a multi-line call is found at the offending argument', () async {
      final run = await check({
        'platform/ui/foo/pubspec.yaml': pubspec('core_foo'),
        'platform/ui/foo/lib/box.dart':
            'final a = EdgeInsets.symmetric(\n'
            '  horizontal: context.w(8),\n'
            '  vertical: 8,\n'
            ');\n',
      });
      expectViolation(run, 'R20', 'platform/ui/foo/lib/box.dart:3');
    });

    test('the same literals under styles/ and utils/ pass', () async {
      final run = await check({
        'platform/ui/foo/pubspec.yaml': pubspec('core_foo'),
        'platform/ui/foo/lib/src/styles/shadows.dart':
            'final a = BoxShadow(blurRadius: 4, offset: Offset(0, 2));\n',
        'platform/ui/foo/lib/src/utils/consts.dart':
            'final a = EdgeInsets.all(16);\n',
      });
      expectClean(run, 'R20');
    });

    test('a generated file and a test pass; a module widget fails', () async {
      final run = await check({
        'modules/foo/pubspec.yaml': pubspec('foo'),
        'modules/foo/lib/src/feature/a.freezed.dart':
            '// GENERATED CODE - DO NOT MODIFY BY HAND\n'
            'final a = EdgeInsets.all(16);\n',
        'modules/foo/test/a_test.dart': 'final a = EdgeInsets.all(16);\n',
      });
      expectClean(run, 'R20');
      final bad = await check({
        'modules/foo/pubspec.yaml': pubspec('foo'),
        'modules/foo/lib/src/feature/page.dart':
            'final a = EdgeInsets.all(16);\n',
      });
      expectViolation(bad, 'R20', 'modules/foo/lib/src/feature/page.dart:1');
    });
  });

  group('R19 and R20 read apps too', () {
    test(
      'print, debugPrint and raw layout numbers in apps/*/lib fail',
      () async {
        final run = await check({
          'apps/demo/app_manifest.yaml': 'app:\n  id: demo\n',
          'apps/demo/pubspec.yaml': pubspec('demo_app'),
          'apps/demo/lib/zz.dart':
              "void f() { print('x'); debugPrint('y'); }\n"
              'final a = const SizedBox(width: 16);\n',
        });
        expectViolation(run, 'R19', 'apps/demo/lib/zz.dart:1');
        expect(run.output, contains('R20 — '));
        expect(run.output, contains('apps/demo/lib/zz.dart:2'));
      },
    );

    test('an app test, tool and integration_test may print', () async {
      final run = await check({
        'apps/demo/app_manifest.yaml': 'app:\n  id: demo\n',
        'apps/demo/pubspec.yaml': pubspec('demo_app'),
        'apps/demo/test/t_test.dart': "void main() => print('x');\n",
        'apps/demo/integration_test/i_test.dart':
            'final a = EdgeInsets.all(16);\n',
        'apps/demo/tool/t.dart': "void main() => print('x');\n",
      });
      expectClean(run, 'R19');
      expectClean(run, 'R20');
    });
  });

  group('R20 magnitude arguments of known widgets', () {
    Future<ToolRun> widget(String body) => check({
      'platform/ui/foo/pubspec.yaml': pubspec('core_foo'),
      'platform/ui/foo/lib/box.dart': 'final w = $body;\n',
    });

    for (final bad in const [
      'Container(width: 100, height: 50)',
      'Container(child: c, height: 50)',
      'AnimatedContainer(duration: d, width: 10)',
      'BoxConstraints(maxWidth: 300, minHeight: 48)',
      'BoxConstraints.tightFor(width: 40)',
      'Icon(Icons.add, size: 24)',
      'IconButton(onPressed: f, iconSize: 20)',
      'Positioned(top: 8, left: 8)',
      'Positioned.fill(top: 8)',
      'PositionedDirectional(start: 8)',
      'BorderSide(width: 1)',
      'Border.all(width: 2)',
      'Divider(height: 1, thickness: 1)',
      'VerticalDivider(width: 4)',
      'CircleAvatar(radius: 20)',
      'Image.asset("a", width: 20)',
      'SvgPicture.asset("a", height: 20)',
      'LinearProgressIndicator(minHeight: 4)',
      'Radius.elliptical(8, 4)',
      'Size(100, 50)',
      'Size.square(24)',
      'Rect.fromLTWH(0, 0, 100, 50)',
      'BoxShadow(spreadRadius: 2)',
      'Offset(0, 4)',
      'Offset(-2, 0)',
    ]) {
      test('$bad fails', () async {
        final run = await widget(bad);
        expectViolation(run, 'R20', 'platform/ui/foo/lib/box.dart:1');
      });
    }

    test('assigning a raw stroke width fails, zero and a token pass', () async {
      final bad = await check({
        'platform/ui/foo/pubspec.yaml': pubspec('core_foo'),
        'platform/ui/foo/lib/p.dart':
            'void f(p) {\n  p.strokeWidth = 2;\n  p.strokeWidth = 0;\n'
            '  p.strokeWidth = context.w(2);\n  if (p.strokeWidth == 2) {}\n}\n',
      });
      expectViolation(bad, 'R20', 'platform/ui/foo/lib/p.dart:2');
      expect(bad.output, isNot(contains('p.dart:3')));
      expect(bad.output, isNot(contains('p.dart:4')));
      expect(bad.output, isNot(contains('p.dart:5')));
    });

    test('scaled values, tokens, fractions and ratios pass', () async {
      final run = await check({
        'platform/ui/foo/pubspec.yaml': pubspec('core_foo'),
        'platform/ui/foo/lib/box.dart':
            'final a = Container(width: context.w(100), height: AppSpacing.xl);\n'
            'final b = BoxConstraints(maxWidth: double.infinity, minHeight: 0);\n'
            'final c = Icon(Icons.add, size: context.w(24));\n'
            'final d = Positioned(top: context.h(8), left: 0);\n'
            'final e = BorderSide(width: AppSpacing.hairline);\n'
            'final f = Tween<Offset>(begin: Offset(0, 1), end: Offset.zero);\n'
            'final g = Offset(0.5, 0.5);\n'
            'final h = Offset(-1, 0);\n'
            'final i = TextStyle(height: 1.2, letterSpacing: 0.5);\n'
            'final j = Photo(width: 4000, height: 3000);\n'
            'final k = Divider(height: context.h(1));\n'
            'final l = Size.zero;\n',
      });
      expectClean(run, 'R20');
    });
  });
}

/// Pretends `pub get` resolved [pubspecs] (package name -> its pubspec text)
/// as hosted packages: a `.dart_tool/package_config.json` pointing at folders
/// the workspace walk never enters (hidden directories).
Map<String, String> hostedPackages(Map<String, String> pubspecs) => {
  '.dart_tool/package_config.json':
      '{"configVersion": 2, "packages": [${[
        for (final name in pubspecs.keys) '{"name": "$name", "rootUri": "../.hosted/$name", '
              '"packageUri": "lib/"}',
      ].join(', ')}]}',
  for (final entry in pubspecs.entries)
    '.hosted/${entry.key}/pubspec.yaml': entry.value,
};

/// A minimal pubspec. `flutter` is written as an SDK dependency.
String pubspec(
  String name, {
  List<String> deps = const [],
  List<String> devDeps = const [],
}) {
  String section(String title, List<String> names) {
    if (names.isEmpty) return '';
    final lines = [
      for (final n in names)
        n == 'flutter' ? '  flutter:\n    sdk: flutter' : '  $n: any',
    ];
    return '$title:\n${lines.join('\n')}\n';
  }

  return 'name: $name\n'
      '${section('dependencies', deps)}'
      '${section('dev_dependencies', devDeps)}';
}

/// What the R22 fixtures import, declared so R5 stays quiet.
const _nativeDeps = ['drift', 'path_provider', 'sqlite3'];
