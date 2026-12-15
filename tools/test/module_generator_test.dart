import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../module_generator/src/module_generator.dart';
import 'support/tool_harness.dart';

/// `tools/module_generator/generate.dart`: one package per module.
///
/// The rendering and the wiring are checked here, in a throwaway workspace
/// carrying the real templates. That a generated module analyzes, builds and
/// passes its own tests needs a resolved workspace and is checked by hand:
/// `generate.dart <name>` in a checkout, then `flutter analyze` and
/// `cd modules/<name> && flutter test`.
void main() {
  /// Two apps, one module and the real templates.
  TempWorkspace workspace() {
    const injection = '''
import 'package:injectable/injectable.dart';
import 'package:platform_core/platform_core.dart';
import 'package:platform_ui/di/module.module.dart';

const _modulesAfter = [
  ExternalModule(PlatformUiPackageModule),
];
''';
    final files = <String, String>{
      'pubspec.yaml':
          'name: ws\n'
          'environment:\n'
          '  sdk: ">=3.14.3 <4.0.0"\n'
          '  flutter: ">=3.50.3"\n'
          'workspace:\n'
          '  - apps/admin\n'
          '  - apps/mobile\n'
          '  - modules/auth\n'
          '  - modules/settings\n'
          '  - platform/core\n',
      'pubspec_dependencies.yaml':
          'dependencies:\n'
          '  injectable: "^3.0.0"\n'
          '  go_router: "^18.0.0"\n'
          '  provider: "^6.0.0"\n',
      for (final app in ['admin', 'mobile']) ...{
        'apps/$app/pubspec.yaml':
            'name: ${app}_app\n'
            'dependencies:\n'
            '  platform_ui:\n'
            '    path: ../../platform/ui\n'
            '  auth:\n'
            '    path: ../../modules/auth\n'
            '  injectable: ^3.0.0\n',
        'apps/$app/lib/app/app_profile.dart': '',
        'apps/$app/lib/di/injection.dart': injection,
      },
      'modules/auth/pubspec.yaml': 'name: auth\n',
      'modules/home/lib/src/feature/routing/home_nav_destination.dart':
          'class H extends INavDestinationModule {\n'
          '  @override\n  int get order => 30;\n}\n',
    };
    final templates = Directory(p.join(repoRoot, kTemplateDir));
    for (final f in templates.listSync(recursive: true).whereType<File>()) {
      files[p.join(kTemplateDir, p.relative(f.path, from: templates.path))] = f
          .readAsStringSync();
    }
    return TempWorkspace.create(files);
  }

  group('parseModuleArgs', () {
    test('defaults: provider, a stack route, UI, every app, a build', () {
      final r = parseModuleArgs(['notes']);
      expect(r.name, 'notes');
      expect(r.sm, StateManagement.provider);
      expect(r.route, RouteKind.stack);
      expect(r.hasUi, isTrue);
      expect(r.apps, isNull);
      expect(r.build, isTrue);
    });

    test('--no-ui drops the screen logic and the route', () {
      final r = parseModuleArgs(['sync', '--no-ui', '--sm', 'bloc']);
      expect(r.sm, StateManagement.none);
      expect(r.route, RouteKind.none);
    });

    test('a bad value, flag or second name is a usage error', () {
      for (final args in [
        ['x', '--sm', 'redux'],
        ['x', '--route'],
        ['x', '--bogus'],
        ['x', 'y'],
        <String>[],
      ]) {
        expect(
          () => parseModuleArgs(args),
          throwsFormatException,
          reason: args.join(' '),
        );
      }
    });
  });

  test('checkModuleRequest refuses what would clash', () {
    final ws = workspace();
    expect(checkModuleRequest(ws.root, parseModuleArgs(['notes'])), isEmpty);
    for (final args in [
      ['Notes'],
      ['auth_x', '--apps', 'kiosk'],
      ['app'],
      ['platform_x'],
      ['provider'],
    ]) {
      expect(
        checkModuleRequest(ws.root, parseModuleArgs(args)),
        isNotEmpty,
        reason: args.join(' '),
      );
    }
    ws.mkdir('modules/notes');
    ws.write({'modules/notes/pubspec.yaml': 'name: notes\n'});
    expect(
      checkModuleRequest(ws.root, parseModuleArgs(['notes'])),
      contains('modules/notes exists already.'),
    );
  });

  group('renderModule', () {
    test('a provider module with a stack route', () {
      final ws = workspace();
      final files = renderModule(ws.root, parseModuleArgs(['notes']));
      expect(
        files.keys,
        containsAll([
          'pubspec.yaml',
          'l10n.yaml',
          'lib/notes.dart',
          'lib/di/module.dart',
          'lib/src/api/navigators/notes_navigator.dart',
          'lib/src/domain/repositories/i_notes_repository.dart',
          'lib/src/data/repositories_impl/notes_repository_impl.dart',
          'lib/src/feature/provider/notes_provider.dart',
          'lib/src/feature/routing/notes_feature_route_module.dart',
          'lib/src/feature/routing/notes_navigator_impl.dart',
          'test/feature/notes_page_test.dart',
        ]),
      );
      expect(files['lib/notes.dart'], contains("export 'src/api/navigators/"));
      expect(files['pubspec.yaml'], contains('name: notes'));
      expect(files['pubspec.yaml'], contains('injectable: "^3.0.0"'));
      expect(
        files['lib/src/domain/repositories/i_notes_repository.dart'],
        startsWith("import 'package:platform_core/domain.dart';"),
      );
      expect(
        files['lib/src/feature/routing/notes_navigator_impl.dart'],
        contains("import '../../api/navigators/notes_navigator.dart';"),
      );
      expect(files['l10n.yaml'], contains('output-dir: lib/src/feature/gen'));
      // No template is left with a placeholder or an old package name.
      for (final entry in files.entries) {
        expect(entry.value, isNot(contains('{{')), reason: entry.key);
        expect(
          entry.value,
          isNot(contains(RegExp(r'package:(core|domain|data)_'))),
          reason: entry.key,
        );
      }
    });

    test('a bloc tab takes the next nav order, 10 above the highest', () {
      final ws = workspace();
      final files = renderModule(
        ws.root,
        parseModuleArgs(['news', '--sm', 'bloc', '--route', 'tab']),
      );
      expect(files.keys, contains('lib/src/feature/bloc/news_bloc.dart'));
      expect(
        files['lib/src/feature/routing/news_nav_destination.dart'],
        contains('int get order => 40;'),
      );
      expect(files['pubspec.yaml'], contains('freezed_annotation'));
    });

    test('--no-ui writes the domain and data only', () {
      final ws = workspace();
      final files = renderModule(ws.root, parseModuleArgs(['sync', '--no-ui']));
      expect(files.keys.where((k) => k.contains('feature')), isEmpty);
      expect(files['pubspec.yaml'], isNot(contains('platform_ui')));
      expect(files['lib/sync.dart'], isNot(contains('export')));
    });

    test('leading imports come out sorted and unique', () {
      expect(
        sortLeadingImports(
          "import 'package:b/b.dart';\nimport 'package:a/a.dart';\n"
          "import 'package:b/b.dart';\n\nimport 'x.dart';\n",
        ),
        "import 'package:a/a.dart';\nimport 'package:b/b.dart';\n\n"
        "import 'x.dart';\n",
      );
    });
  });

  test('writeModule and wireModule add it to the workspace and the apps', () {
    final ws = workspace();
    final request = parseModuleArgs(['notes', '--apps', 'mobile']);
    writeModule(ws.root, request);
    expect(wireModule(ws.root, request), ['mobile']);

    expect(ws.exists('modules/notes/lib/notes.dart'), isTrue);
    expect(
      ws.read('pubspec.yaml'),
      contains('  - modules/auth\n  - modules/notes\n  - modules/settings\n'),
    );
    expect(
      ws.read('apps/mobile/pubspec.yaml'),
      contains(
        '  auth:\n    path: ../../modules/auth\n'
        '  notes:\n    path: ../../modules/notes\n',
      ),
    );
    final injection = ws.read('apps/mobile/lib/di/injection.dart');
    expect(
      injection,
      contains("import 'package:notes/di/module.module.dart';"),
    );
    expect(
      injection,
      contains(
        '  ExternalModule(PlatformUiPackageModule),\n'
        '  ExternalModule(NotesPackageModule),\n];',
      ),
    );
    expect(ws.read('apps/admin/pubspec.yaml'), isNot(contains('notes')));
  });
}
